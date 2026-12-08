"""Chats and projects: the lists in the sidebar and on the Projects page,
the open chat's messages and attached files, search, and saving it all in
the app's data folder (chats.json, and copies of attached files)."""

import difflib
import json
import os
import shutil
import sys
import time
import uuid
from collections import Counter
from pathlib import Path

from PySide6.QtCore import (
    Property,
    QAbstractListModel,
    QByteArray,
    QModelIndex,
    QObject,
    QSettings,
    QStandardPaths,
    Qt,
    QUrl,
    Signal,
    Slot,
)
from rapidfuzz import fuzz, utils

FILE_VERSION = 2
TITLE_LENGTH = 80        # a chat is named after the start of its first message
SEARCH_CUTOFF = 75       # lowest fuzzy score (0-100) for a word to count as found
SEARCH_LIMIT = 20
MAX_FILE_SIZE = 100_000_000  # 100 MB: attached files are copied while the app waits
PROJECT_COLORS = ["blue", "green", "orange", "pink", "purple", "teal", "yellow", "gray"]
IMAGE_SUFFIXES = {".png", ".jpg", ".jpeg", ".gif", ".webp", ".bmp"}
CHAT_ROLES = ["chatId", "title", "pinned", "projectId", "projectColor", "mode"]
# A chat is a plain one or one in Code mode, about writing code. The sidebar
# shows the chats of the mode LEVAx is in.
MODES = ("chat", "code")
MODE_KEY = "chats/mode"  # the mode LEVAx was last in
MESSAGE_ROLES = ["key", "role", "text", "time", "replyModel", "thought", "attachments", "actions"]
PROJECT_ROLES = ["projectId", "name", "description", "colorName", "pinned", "archived",
                 "chatCount"]


def default_data_folder() -> Path:
    """Where LEVAx keeps its data: ~/Library/Application Support/LEVAx/LEVAx
    on macOS."""
    return Path(QStandardPaths.writableLocation(QStandardPaths.StandardLocation.AppDataLocation))


def make_title(text: str) -> str:
    words = " ".join(text.split())
    if len(words) <= TITLE_LENGTH:
        return words
    return words[:TITLE_LENGTH - 1].rstrip() + "…"


def word_score(word: str, text: str) -> float:
    """How well word (0-100) appears somewhere in text, allowing for typos.
    Both must already be lowercased by utils.default_process."""
    if len(text) < len(word):
        # partial_ratio would look for the text inside the word instead, so
        # a message such as "ok" would match every word containing "ok"
        return fuzz.ratio(word, text)
    return fuzz.partial_ratio(word, text)


def local_path(file) -> Path | None:
    """The path of a file given as a QUrl, a file: URL or a path."""
    if isinstance(file, QUrl):
        return Path(file.toLocalFile()) if file.isLocalFile() else None
    file = str(file)
    if file.startswith("file:"):
        return Path(QUrl(file).toLocalFile())
    return Path(file) if file else None


class ListModel(QAbstractListModel):
    """A list of dicts for QML, one role per key. Updates add, remove and
    change rows instead of resetting the list, so views keep their scroll
    position and can animate the change."""

    def __init__(self, roles: list[str], key: str, parent=None):
        super().__init__(parent)
        first = int(Qt.ItemDataRole.UserRole) + 1
        self._roles = {first + i: name for i, name in enumerate(roles)}
        self._key = key
        self._items: list[dict] = []

    def roleNames(self):
        return {role: QByteArray(name.encode()) for role, name in self._roles.items()}

    def rowCount(self, parent=QModelIndex()):
        return 0 if parent.isValid() else len(self._items)

    def data(self, index, role=Qt.ItemDataRole.DisplayRole):
        if not index.isValid() or role not in self._roles:
            return None
        return self._items[index.row()][self._roles[role]]

    @Slot(int, result="QVariantMap")
    def get(self, row):
        """The item at row, as QML's ListModel.get() gives it."""
        return dict(self._items[row]) if 0 <= row < len(self._items) else {}

    def set_items(self, items: list[dict]) -> None:
        old_keys = [item[self._key] for item in self._items]
        new_keys = [item[self._key] for item in items]
        if old_keys != new_keys:
            matcher = difflib.SequenceMatcher(a=old_keys, b=new_keys, autojunk=False)
            # From the end, so the row numbers of the changes still to make stay right
            for tag, i1, i2, j1, j2 in reversed(matcher.get_opcodes()):
                if tag in ("delete", "replace"):
                    self.beginRemoveRows(QModelIndex(), i1, i2 - 1)
                    del self._items[i1:i2]
                    self.endRemoveRows()
                if tag in ("insert", "replace"):
                    self.beginInsertRows(QModelIndex(), i1, i1 + j2 - j1 - 1)
                    self._items[i1:i1] = items[j1:j2]
                    self.endInsertRows()
        changed = [row for row, item in enumerate(items) if item != self._items[row]]
        self._items = list(items)
        if changed:
            self.dataChanged.emit(self.index(changed[0]), self.index(changed[-1]))


class ChatStore(QObject):
    """All chats (latest first) and projects. QML shows them through the
    list models below, and the open chat through the current* properties.
    A chat without a title is shown as "New chat" in the user's language."""

    currentChanged = Signal()        # another chat opened, or it was renamed, pinned or moved
    modeChanged = Signal()           # LEVAx went into Code mode, or back to chats
    messagesChanged = Signal()       # another chat opened, or a message was added
    viewedProjectChanged = Signal()  # another project opened on the Projects page, or it changed

    def __init__(self, folder: Path, parent=None):
        super().__init__(parent)
        self._folder = folder
        self._path = folder / "chats.json"
        self._chats, self._projects = self._load()
        self._current: dict | None = None  # None: a new chat that isn't saved yet
        self._viewed_project_id = ""
        self._mode = QSettings().value(MODE_KEY, "chat", str)
        if self._mode not in MODES:
            self._mode = "chat"
        self._last_open: dict[str, str] = {}  # mode → the chat open when LEVAx left it
        self._pinned = ListModel(CHAT_ROLES, "chatId", self)
        self._recent = ListModel(CHAT_ROLES, "chatId", self)
        self._project_chats = ListModel(CHAT_ROLES, "chatId", self)
        self._active_projects = ListModel(PROJECT_ROLES, "projectId", self)
        self._archived_projects = ListModel(PROJECT_ROLES, "projectId", self)
        self._messages = ListModel(MESSAGE_ROLES, "key", self)
        self._update_lists()

    # --- read by QML ---

    @Property(QObject, constant=True)
    def pinnedChats(self):
        return self._pinned

    @Property(QObject, constant=True)
    def recentChats(self):
        """Chats that aren't pinned, leaving out those of archived projects."""
        return self._recent

    @Property(QObject, constant=True)
    def projects(self):
        """Projects that aren't archived: pinned first, then the latest used."""
        return self._active_projects

    @Property(QObject, constant=True)
    def archivedProjects(self):
        return self._archived_projects

    @Property(QObject, constant=True)
    def projectChats(self):
        """The chats of the project open on the Projects page."""
        return self._project_chats

    @Property(str, notify=modeChanged)
    def mode(self):
        """"chat", or "code" in Code mode."""
        return self._mode

    @Slot(str)
    def setMode(self, mode):
        """Goes into Code mode ("code") or back to chats ("chat"), at the
        chat that was open there, or at a new one."""
        if mode not in MODES or mode == self._mode:
            return
        if self._current is not None:
            self._last_open[self._mode] = self._current["id"]
        self._switch_mode(mode)
        last = self._find(self._last_open.get(mode, ""))
        self._open(last if last is not None and last["mode"] == mode else None)
        self._changed()

    @Slot(str, result=str)
    def chatMode(self, chat_id):
        chat = self._find(chat_id)
        return chat["mode"] if chat else self._mode

    @Property(str, notify=currentChanged)
    def currentChatId(self):
        return self._current["id"] if self._current else ""

    @Property(str, notify=currentChanged)
    def currentTitle(self):
        return self._current["title"] if self._current else ""

    @Property(bool, notify=currentChanged)
    def currentPinned(self):
        return bool(self._current and self._current["pinned"])

    @Property(str, notify=currentChanged)
    def currentProjectId(self):
        return self._current["projectId"] if self._current else ""

    @Property(str, notify=currentChanged)
    def currentProjectName(self):
        project = self._find_project(self.currentProjectId)
        return project["name"] if project else ""

    @Property(QObject, constant=True)
    def messages(self):
        """The open chat's messages. A message added is a row added, so
        the view only makes that one."""
        return self._messages

    def _get_viewed_project_id(self):
        return self._viewed_project_id

    def _set_viewed_project_id(self, project_id):
        if self._find_project(project_id) is None:
            project_id = ""
        if project_id != self._viewed_project_id:
            self._viewed_project_id = project_id
            self._update_lists()
            self.viewedProjectChanged.emit()

    viewedProjectId = Property(str, _get_viewed_project_id, _set_viewed_project_id,
                               notify=viewedProjectChanged)

    @Property("QVariantMap", notify=viewedProjectChanged)
    def viewedProject(self):
        project = self._find_project(self._viewed_project_id)
        return self._project_summary(project, self._chat_counts()) if project else {}

    @Slot("QVariant", result="QVariantMap")
    def fileInfo(self, file):
        """What the composer shows for a file picked or dropped to attach:
        name, size, url, image, and problem: "" if it can be attached,
        else "not-a-file" or "too-big"."""
        path = local_path(file)
        if path is None or not path.is_file():
            return {"name": path.name if path else str(file), "size": 0, "url": "",
                    "image": False, "problem": "not-a-file"}
        size = path.stat().st_size
        return {"name": path.name, "size": size, "url": QUrl.fromLocalFile(str(path)).toString(),
                "image": path.suffix.lower() in IMAGE_SUFFIXES,
                "problem": "too-big" if size > MAX_FILE_SIZE else ""}

    # --- chats, called from QML ---

    @Slot(str, result=str)
    def newChat(self, project_id):
        """Start a chat (in a project, or none with "") and open it. An
        empty chat is reused rather than another one added."""
        if self._find_project(project_id) is None:
            project_id = ""
        blank = next((chat for chat in self._chats if self._is_blank(chat)
                      and chat["projectId"] == project_id and chat["mode"] == self._mode), None)
        # Only one empty chat at a time
        self._chats = [chat for chat in self._chats if chat is blank or not self._is_blank(chat)]
        now = time.time()
        if blank is None:
            blank = self._new_record(uuid.uuid4().hex, project_id, now, self._mode)
        else:
            self._chats.remove(blank)
            blank["updated"] = now
        self._chats.insert(0, blank)
        if blank is not self._current:
            self._open(blank)
        self._changed()
        return blank["id"]

    @Slot(str)
    def openChat(self, chat_id):
        """Opens a chat; one of the other mode switches LEVAx to that mode."""
        chat = self._find(chat_id)
        if chat is None:
            return
        if chat["mode"] != self._mode:
            if self._current is not None:
                self._last_open[self._mode] = self._current["id"]
            self._switch_mode(chat["mode"])
            self._open(chat)
            self._changed()
        elif chat is not self._current:
            self._open(chat)

    @Slot(str, "QVariantList")
    def sendMessage(self, text, files):
        """Add a message to the open chat, starting one if none is open.
        files: QUrls, file: URLs or paths, each copied into the data folder."""
        text = text.strip()
        files = [file for file in (files or []) if file]
        if not text and not files:
            return
        chat = self._current
        chat_id = chat["id"] if chat else uuid.uuid4().hex
        attachments = self._store_files(chat_id, files)
        if not text and not attachments:
            return
        now = time.time()
        if chat is None:
            chat = self._current = self._new_record(chat_id, "", now, self._mode)
        else:
            self._chats.remove(chat)
        self._chats.insert(0, chat)  # the latest chat goes to the top
        chat["messages"].append({"role": "user", "text": text, "time": now, "attachments": attachments})
        if not chat["named"] and not chat["title"]:
            chat["title"] = self._auto_title(chat)
        chat["updated"] = now
        self._touch_project(chat["projectId"], now)
        self._changed()
        self._show_messages()

    def addReply(self, chat_id: str, text: str, model: str, actions: list | None = None,
                 thought: float = 0.0) -> float:
        """Adds LEVAx's reply to a chat, the open one or not, with what it
        did on the Mac ({kind, detail}), if anything, and how many seconds
        the model thought before its first words. Returns its time, which
        names it; 0 if it wasn't added."""
        chat = self._find(chat_id)
        actions = [{"kind": str(action.get("kind", "")), "detail": str(action.get("detail", ""))}
                   for action in actions or [] if isinstance(action, dict)]
        if chat is None or not (text or actions):
            return 0.0
        now = time.time()
        chat["messages"].append({"role": "assistant", "text": text, "time": now, "attachments": [],
                                 "model": model, **({"actions": actions} if actions else {}),
                                 **({"thought": round(thought, 1)} if thought > 0 else {})})
        chat["updated"] = now
        self._save()
        if chat is self._current:
            self._show_messages()
        return now

    def removeReply(self, chat_id: str, when: float) -> bool:
        """Takes back the reply added at that time, if it is still the
        chat's last message: what a reply that failed had written, before
        writing it afresh."""
        chat = self._find(chat_id)
        if chat is None or not chat["messages"]:
            return False
        last = chat["messages"][-1]
        if last["role"] != "assistant" or last["time"] != when:
            return False
        chat["messages"].pop()
        self._save()
        if chat is self._current:
            self._show_messages()
        return True

    @Slot(str, str)
    def addNote(self, chat_id: str, text: str) -> None:
        """Adds a message from LEVAx that no model wrote, such as that a
        timer is up."""
        self.addReply(chat_id, text, "")

    def history(self, chat_id: str) -> list[dict]:
        """The chat so far, for a model to read: each message's role, text
        and attached files, as {name, path, image}."""
        chat = self._find(chat_id)
        if chat is None:
            return []
        return [{"role": message["role"], "text": message["text"], "files": [{
            "name": file["name"],
            "path": str(self._folder / file["file"]),
            "image": Path(file["name"]).suffix.lower() in IMAGE_SUFFIXES,
        } for file in message["attachments"]]} for message in chat["messages"]]

    @Slot(str, str)
    def renameChat(self, chat_id, title):
        """Give a chat a name; an empty one names it after its first message
        again."""
        chat = self._find(chat_id)
        if chat is None:
            return
        title = " ".join(title.split())[:200]
        chat["named"] = bool(title)
        chat["title"] = title or self._auto_title(chat)
        self._changed()

    @Slot(str, bool)
    def setPinned(self, chat_id, pinned):
        chat = self._find(chat_id)
        if chat is not None and chat["pinned"] != pinned:
            chat["pinned"] = pinned
            self._changed()

    @Slot(str, str)
    def moveChatToProject(self, chat_id, project_id):
        """Put a chat in a project, or take it out of one with project_id ""."""
        chat = self._find(chat_id)
        if chat is None or (project_id and self._find_project(project_id) is None):
            return
        if chat["projectId"] != project_id:
            now = time.time()
            self._touch_project(chat["projectId"], now)
            self._touch_project(project_id, now)
            chat["projectId"] = project_id
            self._changed()

    @Slot(str)
    def deleteChat(self, chat_id):
        chat = self._find(chat_id)
        if chat is None:
            return
        self._chats.remove(chat)
        shutil.rmtree(self._folder / "attachments" / chat["id"], ignore_errors=True)
        if chat is self._current:
            self._open(None)
        self._changed()

    @Slot(str, result="QVariantList")
    def search(self, query):
        """Chats that contain every word of query, in any order and allowing
        for typos, in the title, a message or an attached file's name; best
        match first. With no query, the latest chats."""
        words = utils.default_process(query).split()
        if not words:
            return [self._summary(chat) for chat in self._chats[:SEARCH_LIMIT]]
        matches = []
        for chat in self._chats:
            texts = [chat["title"]]
            for message in chat["messages"]:
                texts.append(message["text"])
                texts.extend(file["name"] for file in message["attachments"])
            texts = [utils.default_process(text) for text in texts]
            scores = [max(word_score(word, text) for text in texts) for word in words]
            if min(scores) >= SEARCH_CUTOFF:
                matches.append((sum(scores) / len(scores), chat["updated"], chat))
        matches.sort(key=lambda match: match[:2], reverse=True)
        return [self._summary(chat) for _, _, chat in matches[:SEARCH_LIMIT]]

    # --- projects, called from QML ---

    @Slot(str, str, result=str)
    def createProject(self, name, description):
        name = " ".join(name.split())[:120]
        if not name:
            return ""
        now = time.time()
        project = {"id": uuid.uuid4().hex, "name": name, "description": description.strip(),
                   "color": PROJECT_COLORS[len(self._projects) % len(PROJECT_COLORS)],
                   "pinned": False, "archived": False, "created": now, "updated": now}
        self._projects.append(project)
        self._changed()
        return project["id"]

    @Slot(str, str)
    def renameProject(self, project_id, name):
        name = " ".join(name.split())[:120]
        if name:
            self._edit_project(project_id, "name", name)

    @Slot(str, str)
    def setProjectDescription(self, project_id, description):
        self._edit_project(project_id, "description", description.strip())

    @Slot(str, str)
    def setProjectColor(self, project_id, color):
        if color in PROJECT_COLORS:
            self._edit_project(project_id, "color", color)

    @Slot(str, bool)
    def setProjectPinned(self, project_id, pinned):
        self._edit_project(project_id, "pinned", pinned)

    @Slot(str, bool)
    def setProjectArchived(self, project_id, archived):
        self._edit_project(project_id, "archived", archived)

    @Slot(str)
    def deleteProject(self, project_id):
        """Delete a project. Its chats are kept, outside any project."""
        project = self._find_project(project_id)
        if project is None:
            return
        self._projects.remove(project)
        for chat in self._chats:
            if chat["projectId"] == project_id:
                chat["projectId"] = ""
        if self._viewed_project_id == project_id:
            self._viewed_project_id = ""
        self._changed()

    # --- inside ---

    @staticmethod
    def _new_record(chat_id, project_id, now, mode="chat"):
        return {"id": chat_id, "title": "", "named": False, "pinned": False, "mode": mode,
                "projectId": project_id, "created": now, "updated": now, "messages": []}

    def _switch_mode(self, mode):
        self._mode = mode
        QSettings().setValue(MODE_KEY, mode)
        self.modeChanged.emit()

    @staticmethod
    def _is_blank(chat):
        """A chat nothing was done with yet: no messages, name or pin."""
        return not chat["messages"] and not chat["named"] and not chat["pinned"]

    @staticmethod
    def _auto_title(chat):
        """The start of the first message, or its first file's name."""
        for message in chat["messages"]:
            if message["text"]:
                return make_title(message["text"])
            if message["attachments"]:
                return message["attachments"][0]["name"]
        return ""

    @staticmethod
    def _project_summary(project, counts):
        return {"projectId": project["id"], "name": project["name"],
                "description": project["description"], "colorName": project["color"],
                "pinned": project["pinned"], "archived": project["archived"],
                "chatCount": counts.get(project["id"], 0)}

    def _summary(self, chat):
        project = self._find_project(chat["projectId"])
        return {"chatId": chat["id"], "title": chat["title"], "pinned": chat["pinned"],
                "projectId": chat["projectId"], "projectColor": project["color"] if project else "",
                "mode": chat["mode"]}

    def _message_for_qml(self, chat_id, index, message):
        return {"key": f"{chat_id}/{index}", "role": message["role"], "text": message["text"],
                "time": message["time"], "replyModel": message.get("model", ""),
                "thought": message.get("thought", 0.0),
                "actions": message.get("actions", []), "attachments": [{
            "name": file["name"],
            "size": file["size"],
            "url": QUrl.fromLocalFile(str(self._folder / file["file"])).toString(),
            "image": Path(file["name"]).suffix.lower() in IMAGE_SUFFIXES,
        } for file in message["attachments"]]}

    def _store_files(self, chat_id, files):
        """Copy the files into the data folder; returns those copied."""
        stored = []
        for file in files:
            path = local_path(file)
            if path is None or not path.is_file():
                print(f"LEVAx: not attached, not a file: {file}", file=sys.stderr)
                continue
            if path.stat().st_size > MAX_FILE_SIZE:
                print(f"LEVAx: not attached, too big: {path}", file=sys.stderr)
                continue
            # A folder per file keeps its name, even when two have the same one
            target = self._folder / "attachments" / chat_id / uuid.uuid4().hex[:12] / path.name
            try:
                target.parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(path, target)
            except OSError as error:
                print(f"LEVAx: could not attach {path}: {error}", file=sys.stderr)
                continue
            stored.append({"name": path.name, "size": target.stat().st_size,
                           "file": target.relative_to(self._folder).as_posix()})
        return stored

    def _open(self, chat):
        self._current = chat
        self.currentChanged.emit()
        self._show_messages()

    def _show_messages(self):
        chat = self._current
        self._messages.set_items([self._message_for_qml(chat["id"], index, message)
                                  for index, message in enumerate(chat["messages"])] if chat else [])
        self.messagesChanged.emit()

    def _find(self, chat_id):
        return next((chat for chat in self._chats if chat["id"] == chat_id), None)

    def _find_project(self, project_id):
        if not project_id:
            return None
        return next((project for project in self._projects if project["id"] == project_id), None)

    def _edit_project(self, project_id, key, value):
        project = self._find_project(project_id)
        if project is not None and project[key] != value:
            project[key] = value
            self._changed()

    def _touch_project(self, project_id, now):
        project = self._find_project(project_id)
        if project is not None:
            project["updated"] = now

    def _chat_counts(self):
        return Counter(chat["projectId"] for chat in self._chats if chat["projectId"])

    def _changed(self):
        self._save()
        self._update_lists()
        self.currentChanged.emit()
        self.viewedProjectChanged.emit()

    def _update_lists(self):
        archived = {project["id"] for project in self._projects if project["archived"]}
        # The sidebar shows the chats of the mode LEVAx is in
        shown = [chat for chat in self._chats if chat["projectId"] not in archived and chat["mode"] == self._mode]
        self._pinned.set_items([self._summary(chat) for chat in shown if chat["pinned"]])
        self._recent.set_items([self._summary(chat) for chat in shown if not chat["pinned"]])
        viewed = self._viewed_project_id
        self._project_chats.set_items([self._summary(chat) for chat in self._chats
                                       if viewed and chat["projectId"] == viewed])
        counts = self._chat_counts()
        ordered = sorted(self._projects, key=lambda p: (p["pinned"], p["updated"]), reverse=True)
        self._active_projects.set_items([self._project_summary(project, counts)
                                         for project in ordered if not project["archived"]])
        self._archived_projects.set_items([self._project_summary(project, counts)
                                           for project in ordered if project["archived"]])

    def _load(self) -> tuple[list[dict], list[dict]]:
        """The saved chats and projects. Reads both file versions: version 1
        had no projects, names or attached files."""
        try:
            saved = json.loads(self._path.read_text(encoding="utf-8"))
            projects = [{
                "id": str(project["id"]),
                "name": str(project["name"]),
                "description": str(project.get("description", "")),
                "color": project.get("color") if project.get("color") in PROJECT_COLORS else "blue",
                "pinned": bool(project.get("pinned", False)),
                "archived": bool(project.get("archived", False)),
                "created": float(project.get("created", 0)),
                "updated": float(project.get("updated", 0)),
            } for project in saved.get("projects", [])]
            project_ids = {project["id"] for project in projects}
            chats = [{
                "id": str(chat["id"]),
                "title": str(chat.get("title", "")),
                "named": bool(chat.get("named", False)),
                "pinned": bool(chat.get("pinned", False)),
                "mode": chat.get("mode") if chat.get("mode") in MODES else "chat",
                "projectId": chat.get("projectId") if chat.get("projectId") in project_ids else "",
                "created": float(chat.get("created", 0)),
                "updated": float(chat.get("updated", 0)),
                "messages": [{
                    "role": "assistant" if message.get("role") == "assistant" else "user",
                    **({"model": str(message["model"])} if message.get("model") else {}),
                    **({"thought": float(message["thought"])}
                       if isinstance(message.get("thought"), (int, float)) and message["thought"] > 0 else {}),
                    "text": str(message.get("text", "")),
                    "time": float(message.get("time", 0)),
                    **({"actions": [{"kind": str(action.get("kind", "")), "detail": str(action.get("detail", ""))}
                                    for action in message["actions"] if isinstance(action, dict)]}
                       if isinstance(message.get("actions"), list) else {}),
                    "attachments": [{"name": str(file["name"]), "size": int(file["size"]),
                                     "file": str(file["file"])}
                                    for file in message.get("attachments", [])],
                } for message in chat.get("messages", [])],
            } for chat in saved["chats"]]
        except FileNotFoundError:
            return [], []
        except (OSError, ValueError, KeyError, TypeError, AttributeError) as error:
            # Keep the unreadable file for the user rather than overwrite it
            backup = self._path.with_name(f"chats-unreadable-{int(time.time())}.json")
            print(f"LEVAx: could not read {self._path} ({error}); moved it to {backup.name}",
                  file=sys.stderr)
            try:
                self._path.rename(backup)
            except OSError:
                pass
            return [], []
        chats = [chat for chat in chats if not self._is_blank(chat)]  # left from last time
        chats.sort(key=lambda chat: chat["updated"], reverse=True)
        return chats, projects

    def _save(self):
        try:
            self._folder.mkdir(parents=True, exist_ok=True)
            temporary = self._path.with_name(self._path.name + ".tmp")
            temporary.write_text(json.dumps(
                {"version": FILE_VERSION, "chats": self._chats, "projects": self._projects},
                ensure_ascii=False, indent=1), encoding="utf-8")
            os.replace(temporary, self._path)  # all or nothing, never a half-written file
        except OSError as error:
            print(f"LEVAx: could not save chats to {self._path}: {error}", file=sys.stderr)
