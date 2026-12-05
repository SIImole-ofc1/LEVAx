"""Chats: the lists in the sidebar, the open chat's messages, search, and
saving everything to a JSON file in the app's data folder."""

import json
import os
import sys
import time
import uuid
from pathlib import Path

from PySide6.QtCore import (
    Property,
    QAbstractListModel,
    QByteArray,
    QModelIndex,
    QObject,
    QStandardPaths,
    Qt,
    Signal,
    Slot,
)
from rapidfuzz import fuzz, utils

NEW_CHAT_TITLE = "New chat"
TITLE_LENGTH = 80       # a chat is named after the start of its first message
SEARCH_CUTOFF = 75      # lowest fuzzy score (0-100) for a word to count as found
SEARCH_LIMIT = 20


def default_chat_file() -> Path:
    """Where chats are saved, e.g. ~/Library/Application Support/LEVAx/LEVAx/
    chats.json on macOS."""
    folder = QStandardPaths.writableLocation(QStandardPaths.StandardLocation.AppDataLocation)
    return Path(folder) / "chats.json"


def word_score(word: str, text: str) -> float:
    """How well word (0-100) appears somewhere in text, allowing for typos.
    Both must already be lowercased by utils.default_process."""
    if len(text) < len(word):
        # partial_ratio would look for the text inside the word instead, so
        # a message such as "ok" would match every word containing "ok"
        return fuzz.ratio(word, text)
    return fuzz.partial_ratio(word, text)


def make_title(text: str) -> str:
    words = " ".join(text.split())
    if len(words) <= TITLE_LENGTH:
        return words
    return words[:TITLE_LENGTH - 1].rstrip() + "…"


class ChatListModel(QAbstractListModel):
    """A list of chats for QML, with the roles chatId, title and pinned."""

    _FIRST_ROLE = int(Qt.ItemDataRole.UserRole) + 1
    ROLES = {  # role: (name in QML, key in the chat)
        _FIRST_ROLE: ("chatId", "id"),
        _FIRST_ROLE + 1: ("title", "title"),
        _FIRST_ROLE + 2: ("pinned", "pinned"),
    }

    def __init__(self, parent=None):
        super().__init__(parent)
        self._chats: list[dict] = []

    def roleNames(self):
        return {role: QByteArray(name.encode()) for role, (name, _) in self.ROLES.items()}

    def rowCount(self, parent=QModelIndex()):
        return 0 if parent.isValid() else len(self._chats)

    def data(self, index, role=Qt.ItemDataRole.DisplayRole):
        if not index.isValid() or role not in self.ROLES:
            return None
        return self._chats[index.row()][self.ROLES[role][1]]

    def set_chats(self, chats: list[dict]) -> None:
        self.beginResetModel()
        self._chats = chats
        self.endResetModel()


class ChatStore(QObject):
    """All chats, newest first. QML lists them through pinnedChats and
    recentChats, and shows the open chat through currentChatId, currentTitle
    and currentMessages. A new chat is only saved once it has a message."""

    currentChanged = Signal()

    def __init__(self, path: Path, parent=None):
        super().__init__(parent)
        self._path = path
        self._chats = self._load()
        self._current: dict | None = None
        self._pinned = ChatListModel(self)
        self._recent = ChatListModel(self)
        self._update_lists()

    # --- read by QML ---

    @Property(QObject, constant=True)
    def pinnedChats(self):
        return self._pinned

    @Property(QObject, constant=True)
    def recentChats(self):
        return self._recent

    @Property(str, notify=currentChanged)
    def currentChatId(self):
        return self._current["id"] if self._current else ""

    @Property(str, notify=currentChanged)
    def currentTitle(self):
        return self._current["title"] if self._current else NEW_CHAT_TITLE

    @Property("QVariantList", notify=currentChanged)
    def currentMessages(self):
        return list(self._current["messages"]) if self._current else []

    # --- called from QML ---

    @Slot()
    def newChat(self):
        self._current = None
        self.currentChanged.emit()

    @Slot(str)
    def openChat(self, chat_id):
        chat = self._find(chat_id)
        if chat is not None and chat is not self._current:
            self._current = chat
            self.currentChanged.emit()

    @Slot(str)
    def sendMessage(self, text):
        text = text.strip()
        if not text:
            return
        now = time.time()
        if self._current is None:
            self._current = {"id": uuid.uuid4().hex, "title": make_title(text), "pinned": False,
                             "created": now, "updated": now, "messages": []}
        else:
            self._chats.remove(self._current)
        self._chats.insert(0, self._current)  # the latest chat goes to the top
        self._current["messages"].append({"text": text, "time": now})
        self._current["updated"] = now
        self._changed()
        self.currentChanged.emit()

    @Slot(str, bool)
    def setPinned(self, chat_id, pinned):
        chat = self._find(chat_id)
        if chat is not None and chat["pinned"] != pinned:
            chat["pinned"] = pinned
            self._changed()

    @Slot(str)
    def deleteChat(self, chat_id):
        chat = self._find(chat_id)
        if chat is None:
            return
        self._chats.remove(chat)
        self._changed()
        if chat is self._current:
            self.newChat()

    @Slot(str, result="QVariantList")
    def search(self, query):
        """Chats that contain every word of query, in any order and allowing
        for typos, in the title or any message; best match first. With no
        query, the latest chats."""
        words = utils.default_process(query).split()
        if not words:
            return [self._summary(chat) for chat in self._chats[:SEARCH_LIMIT]]
        matches = []
        for chat in self._chats:
            texts = [utils.default_process(text) for text in
                     (chat["title"], *(message["text"] for message in chat["messages"]))]
            scores = [max(word_score(word, text) for text in texts) for word in words]
            if min(scores) >= SEARCH_CUTOFF:
                matches.append((sum(scores) / len(scores), chat["updated"], chat))
        matches.sort(key=lambda match: match[:2], reverse=True)
        return [self._summary(chat) for _, _, chat in matches[:SEARCH_LIMIT]]

    # --- inside ---

    @staticmethod
    def _summary(chat):
        return {"chatId": chat["id"], "title": chat["title"], "pinned": chat["pinned"]}

    def _find(self, chat_id):
        return next((chat for chat in self._chats if chat["id"] == chat_id), None)

    def _changed(self):
        self._save()
        self._update_lists()

    def _update_lists(self):
        self._pinned.set_chats([chat for chat in self._chats if chat["pinned"]])
        self._recent.set_chats([chat for chat in self._chats if not chat["pinned"]])

    def _load(self) -> list[dict]:
        try:
            saved = json.loads(self._path.read_text(encoding="utf-8"))
            chats = [{
                "id": str(chat["id"]),
                "title": str(chat["title"]),
                "pinned": bool(chat.get("pinned", False)),
                "created": float(chat.get("created", 0)),
                "updated": float(chat.get("updated", 0)),
                "messages": [{"text": str(m["text"]), "time": float(m.get("time", 0))}
                             for m in chat.get("messages", [])],
            } for chat in saved["chats"]]
        except FileNotFoundError:
            return []
        except (OSError, ValueError, KeyError, TypeError) as error:
            # Keep the unreadable file for the user rather than overwrite it
            backup = self._path.with_name(f"chats-unreadable-{int(time.time())}.json")
            print(f"LEVAx: could not read {self._path} ({error}); moved it to {backup.name}",
                  file=sys.stderr)
            try:
                self._path.rename(backup)
            except OSError:
                pass
            return []
        return sorted(chats, key=lambda chat: chat["updated"], reverse=True)

    def _save(self):
        try:
            self._path.parent.mkdir(parents=True, exist_ok=True)
            temporary = self._path.with_name(self._path.name + ".tmp")
            temporary.write_text(json.dumps({"version": 1, "chats": self._chats},
                                            ensure_ascii=False, indent=1), encoding="utf-8")
            os.replace(temporary, self._path)  # all or nothing, never a half-written file
        except OSError as error:
            print(f"LEVAx: could not save chats to {self._path}: {error}", file=sys.stderr)
