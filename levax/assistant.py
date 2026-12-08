"""LEVAx's replies: the chosen model answers the open chat, through LEVAx's
own Ollama, and the reply shows as it is written. When it is complete (or
stopped) it is saved in the chat.

Files attached to the chat go to the model too: pictures, made smaller, to
a model that sees images; the text of text files (code, notes, tables) to
any model. Only as much of the chat as the model reads at once is sent,
the latest messages first.
"""

import asyncio
import base64
import json
import re
import sys
import time
from pathlib import Path

import httpx
from PySide6.QtCore import QBuffer, QByteArray, QIODevice, QSettings, QSize, Property, QObject, Qt, Signal, Slot
from PySide6.QtGui import QColor, QImage, QImageReader, QPainter

from levax import computer as mac
from levax.chats import ChatStore
from levax.models import ModelError, ModelManager

SYSTEM = ("You are LEVAx, a helpful AI assistant in the LEVAx app. You run on the user's own Mac, without the "
          "internet, so you can't look things up online. Help with every ordinary request, including stories, "
          "games, jokes and casual talk; don't refuse or lecture about harmless things. Make your replies easy "
          "to read: short paragraphs of a few "
          "sentences with a blank line between them, and Markdown headings, lists, bold text and code blocks "
          "where they help. Answer in the language the user writes in.")
# In Code mode, instead of SYSTEM
CODE_SYSTEM = ("You are LEVAx Code, a coding assistant. You run on the user's own Mac, without the internet. "
               "You help with code, mainly Python, HTML, CSS and JavaScript, and also other common languages "
               "such as SQL, shell scripts, Java, C and C++. Write complete, working code the user can copy "
               "and run, each file in a fenced code block marked with its language, such as ```python or "
               "```html. A web page is a single HTML file with its CSS and JavaScript inside, unless the user "
               "asks otherwise. Games are ordinary programming tasks, including ones with fighting or shooting, "
               "such as a space shooter: write them. Keep explanations short: what the code does and how to run "
               "it, in short paragraphs "
               "with a blank line between them. When fixing "
               "code, give the whole corrected code, not only the change. Answer in the language the user "
               "writes in.")
# Small vision models (Granite Vision, Moondream) say they can't see
# pictures, as they were taught to, and the user believes them
SEES_IMAGES = (" You can see pictures: one the user attaches comes to you with their message, and you can "
               "describe it and answer questions about it. If the user asks whether you can see pictures, "
               "say yes.")
NO_IMAGES = (" The model you run on can't see pictures. If the user attaches one, say so briefly and "
             "suggest choosing a model marked \"Sees images\" in the model menu below the message box.")
SPOKEN = (" This is a spoken conversation: your replies are read aloud. Keep them short and natural, "
          "as you would say them, in plain sentences without Markdown, lists, tables or code. They are also "
          "shown in the chat, so put a blank line between paragraphs.")
# For a model whose template has no place for instructions (Moondream's
# is only Question/Answer): a line in front of the chat, kept short, as a
# small model repeats a long one
SHORT_SYSTEM = "You are LEVAx, a friendly AI assistant in the LEVAx app on this Mac."
SHORT_SEES_IMAGES = " You can see the pictures the user attaches."
# For a model made for pictures that has room for instructions (Granite
# Vision), instead of SYSTEM: with SYSTEM's lists and headings it wrote
# numbered lists that went round in circles. With these it describes
# pictures in plain sentences (tested on 7 December 2026).
PICTURE_SYSTEM = SHORT_SYSTEM + SHORT_SEES_IMAGES + " Answer in full sentences, in a short paragraph or two."
# Settings > My LEVAx > Personality, until 0.1.14: removed at the user's
# request, and what it held with it
OLD_PERSONALITY_KEY = "assistant/personality"

MAX_TOOL_ROUNDS = 4        # times a reply can use tools (Mac control) before it must answer
TOOL_TEMPERATURE = 0.3     # with tools: less random, so small models call them more reliably
PICTURE_SIDE = 1024        # pictures are made at most this many pixels across for the model
PICTURE_TOKENS = 1100      # about what a picture that size takes of the model's context
PICTURES_SENT = 3          # the pictures of only the latest few messages that have some
TEXT_FILE_CHARACTERS = 30_000  # of a text file, at most
TEXT_SUFFIXES = {".txt", ".md", ".markdown", ".rst", ".csv", ".tsv", ".json", ".jsonl", ".xml", ".yaml",
                 ".yml", ".toml", ".ini", ".cfg", ".conf", ".log", ".html", ".htm", ".css", ".scss", ".js",
                 ".jsx", ".ts", ".tsx", ".py", ".qml", ".c", ".h", ".cpp", ".hpp", ".cc", ".m", ".mm",
                 ".swift", ".java", ".kt", ".go", ".rs", ".rb", ".php", ".sh", ".zsh", ".bash", ".sql",
                 ".lua", ".pl", ".r", ".tex", ".srt", ".vtt"}
SHOW_EVERY = 0.05  # seconds: the reply on screen is brought up to date at most this often
REPLY_SHARE = 0.75  # of the model's context, the most the chat may take, leaving room for the reply
# Seconds without a word from the engine before LEVAx stops waiting. Loading
# a big model and reading a long chat can take minutes on a Mac short of
# memory, and nothing comes meanwhile; but never this long.
REPLY_PATIENCE = 600
PICTURES_KEPT = 24  # pictures made for the model, kept for the next replies
# Where LEVAx shortened a message for the model, so that it knows
CUT_NOTE = "[…the rest was left out here: it is longer than this model can read at once]"

# Why a reply failed, from what Ollama said
TOO_LONG = re.compile(r"context length|context window|prompt is (?:too )?long|exceeds .*context", re.IGNORECASE)
NO_MEMORY = re.compile(r"memory|alloc|\boom\b|killed|terminated|exited unexpectedly", re.IGNORECASE)
MISSING = re.compile(r"model .*not found|no such model|try pulling", re.IGNORECASE)

# About how many tokens a text takes, to see that a chat fits in what the
# model reads at once: English and code about one for every 3 or 4
# characters; Greek, Cyrillic, Hebrew and Arabic about one for every 2;
# Chinese, Japanese, Korean, the Indian scripts, Thai and emoji about one
# each. Guessing high only leaves out a little more of an old chat.
WIDE_LETTERS = re.compile(r"[^\x00-ɏͰ-ۿ]")
MIDDLE_LETTERS = re.compile(r"[Ͱ-ۿ]")


def log(text: str) -> None:
    print(f"LEVAx: {text}", file=sys.stderr)


def tokens_in(text: str) -> int:
    """About how many tokens of a model text takes."""
    if text.isascii():
        return len(text) // 3
    wide = len(WIDE_LETTERS.findall(text))
    middle = len(MIDDLE_LETTERS.findall(text))
    return (len(text) - wide - middle) // 3 + middle // 2 + wide


def shorten(text: str, tokens: int, keep_end: bool = False) -> str:
    """text, if it takes more than about tokens tokens, cut to fit, with
    CUT_NOTE where it was cut: its start kept, or its start and its end (a
    long message often asks its question at the end)."""
    have = tokens_in(text)
    if have <= tokens:
        return text
    keep = max(0, int(len(text) * max(tokens, 0) / have * 0.9))  # a little less: the guess is rough
    if keep_end:
        head = keep * 2 // 3
        tail = text[len(text) - (keep - head):] if keep > head else ""
        return f"{text[:head].rstrip()}\n{CUT_NOTE}\n{tail.lstrip()}".strip()
    return f"{text[:keep].rstrip()}\n{CUT_NOTE}".strip()


def with_files(text: str, files: list[tuple[str, str]], unread: list[str]) -> str:
    """A message as the model reads it: its text, then the text of each
    text file attached (name, text), then the names of the files it can't
    read."""
    content = text
    for name, body in files:
        content += f"\n\n--- {name} ---\n{body}\n--- end of {name} ---"
    if unread:
        content = (content + "\n\n" if content else "") + "(Attached: " + ", ".join(unread) + ")"
    return content


class OllamaError(Exception):
    """Ollama couldn't answer: what it said, and its HTTP status (0 if it
    said so part way through an answer)."""

    def __init__(self, status: int, message: str):
        super().__init__(f"Ollama answered HTTP {status}: {message}" if status else f"Ollama: {message}")
        self.status = status
        self.message = message


def ollama_message(detail: str) -> str:
    """What Ollama said in an answer that isn't one: its error, if it gave
    one as JSON, else the start of what it sent."""
    try:
        said = json.loads(detail)
        if isinstance(said, dict) and said.get("error"):
            return str(said["error"])
    except ValueError:
        pass
    return detail.strip()[:300]


def problem_of(error: BaseException) -> str:
    """Why a reply failed, for the message the chat shows:
    "engine": LEVAx's Ollama didn't start, or stopped;
    "timeout": the model said nothing for REPLY_PATIENCE seconds;
    "missing": the model isn't on this Mac any more;
    "tooLong": the chat is more than the model reads at once;
    "memory": the model didn't fit in the memory free, or was stopped;
    "failed": anything else."""
    if isinstance(error, ModelError):
        return "engine"
    if isinstance(error, (httpx.ConnectError, httpx.ConnectTimeout, httpx.RemoteProtocolError, httpx.ReadError,
                          httpx.WriteError)):
        return "engine"
    if isinstance(error, httpx.TimeoutException):
        return "timeout"
    if isinstance(error, OllamaError):
        if error.status == 404 or MISSING.search(error.message):
            return "missing"
        if TOO_LONG.search(error.message):
            return "tooLong"
        if NO_MEMORY.search(error.message):
            return "memory"
    return "failed"


class Thoughts:
    """Leaves out what a model thinks before it answers, when it writes that
    into its answer between <think> and </think> (as some do that Ollama
    doesn't know to take apart): it is held back until the answer starts."""

    OPEN, CLOSE = "<think>", "</think>"
    MOST = 40_000  # characters held at most; past that, it shows

    def __init__(self):
        self._held = ""
        # "start": it may yet begin with thinking; "inside" it; "after" it,
        # before the answer's first words; "done"
        self._state = "start"

    def feed(self, text: str) -> str:
        """The next piece of the answer: what of it to show."""
        if self._state == "done":
            return text
        if self._state == "after":  # the blank lines between thinking and answer go
            text = text.lstrip()
            if text:
                self._state = "done"
            return text
        self._held += text
        if self._state == "start":
            begun = self._held.lstrip()
            if len(begun) < len(self.OPEN) and self.OPEN.startswith(begun):
                return ""  # it may still become <think>
            if not begun.startswith(self.OPEN):
                self._state = "done"
                text, self._held = self._held, ""
                return text
            self._state = "inside"
        end = self._held.find(self.CLOSE)
        if end >= 0:
            text = self._held[end + len(self.CLOSE):].lstrip()
        elif len(self._held) > self.MOST:
            text = self._held  # thinking that goes on and on: the loop guard sees it
        else:
            return ""
        self._held = ""
        self._state = "done" if text else "after"
        return text

    def flush(self) -> str:
        """At the end of the answer: what is still held. Thinking that never
        came to an end is all the answer there is."""
        held, self._held = self._held, ""
        if self._state == "inside":
            held = held.lstrip()[len(self.OPEN):].lstrip()
        self._state = "done"
        return held


def picture_for_model(path: Path, side: int = PICTURE_SIDE) -> str:
    """The picture at path, at most side pixels across, as base64 JPEG; ""
    if it can't be read. Runs on a worker thread."""
    reader = QImageReader(str(path))
    reader.setAutoTransform(True)  # turned the way the camera held it
    size = reader.size()
    if size.isValid() and max(size.width(), size.height()) > side:
        reader.setScaledSize(size.scaled(QSize(side, side), Qt.AspectRatioMode.KeepAspectRatio))
    image = reader.read()
    if image.isNull():
        log(f"couldn't read the picture {path.name}: {reader.errorString()}")
        return ""
    if image.hasAlphaChannel():  # JPEG has no see-through parts: put it on white
        flat = QImage(image.size(), QImage.Format.Format_RGB32)
        flat.fill(QColor("white"))
        painter = QPainter(flat)
        painter.drawImage(0, 0, image)
        painter.end()
        image = flat
    data = QByteArray()
    buffer = QBuffer(data)
    buffer.open(QIODevice.OpenModeFlag.WriteOnly)
    image.save(buffer, "JPEG", 88)
    buffer.close()
    return base64.b64encode(bytes(data)).decode("ascii")


def text_of_file(path: Path) -> str:
    """The text of a text file, cut short if it is long; "" if it isn't one."""
    if path.suffix.lower() not in TEXT_SUFFIXES:
        return ""
    try:
        with open(path, encoding="utf-8", errors="replace") as file:
            text = file.read(TEXT_FILE_CHARACTERS + 1)
    except OSError:
        return ""
    if "\x00" in text:
        return ""  # not text after all
    if len(text) > TEXT_FILE_CHARACTERS:
        text = text[:TEXT_FILE_CHARACTERS] + "\n[…]"
    return text


def thinking_option(model: str):
    """How much the model should think before it answers: as little as it
    can, so that replies come quickly. gpt-oss always thinks some."""
    return "low" if model.startswith("gpt-oss") else False


class Assistant(QObject):
    """For QML: replies to the open chat. While replying, text is the reply
    so far, in chatId."""

    changed = Signal()
    textChanged = Signal()
    piece = Signal(str)     # each new piece of the reply, as it comes
    actionsChanged = Signal()
    finished = Signal(bool)  # the reply is complete (True), or stopped or failed

    def __init__(self, chat_store: ChatStore, models: ModelManager, computer: mac.Computer | None = None,
                 parent=None):
        super().__init__(parent)
        self._chats = chat_store
        self._models = models
        self._computer = computer
        self._actions: list[dict] = []  # what the reply did on the Mac: {kind, detail}
        self._new_round = False         # its text continues after using tools
        self._task: asyncio.Task | None = None
        self._chat_id = ""
        self._text = ""          # the reply so far, as shown
        self._unshown = ""       # written since it was last shown
        self._shown_at = 0.0
        self._show_later: asyncio.TimerHandle | None = None
        self._thinking = False
        self._error = ""
        self._model = ""  # the model writing the reply
        self._started_at = 0.0  # when the reply began (time.time())
        self._thought = 0.0  # seconds until its first words
        self._pictures: dict[tuple[str, float, int], str] = {}  # made for the model already
        # Chats waiting for a reply while LEVAx writes one in another: the
        # engine writes one at a time. Each: (spoken, when it was asked).
        self._waiting: dict[str, tuple[bool, float]] = {}
        # Why the latest reply in each chat didn't come, until that chat is
        # replied to again: {chat: {kind, model, seconds}}. Each chat shows
        # its own, with Try Again, whichever chat is open meanwhile.
        self._errors: dict[str, dict] = {}
        self._failed: dict[str, float] = {}  # chat: the time of what its failed reply had written
        self._closing = False  # LEVAx is quitting
        QSettings().remove(OLD_PERSONALITY_KEY)

    @Property(list, notify=actionsChanged)
    def actions(self):
        """What the reply being written did on the Mac, so far."""
        return self._actions

    @Property(bool, notify=changed)
    def busy(self):
        return self._task is not None

    @Property(str, notify=changed)
    def chatId(self):
        """The chat being replied to."""
        return self._chat_id

    @Property(str, notify=textChanged)
    def text(self):
        return self._text

    @Property(bool, notify=changed)
    def thinking(self):
        """The model is thinking: nothing written yet."""
        return self._thinking

    @Property(float, notify=changed)
    def startedAt(self):
        """When the reply began, in milliseconds since 1970, to count how
        long LEVAx thinks."""
        return self._started_at * 1000

    @Property(float, notify=changed)
    def thought(self):
        """How long it thought, in seconds, once it has stopped thinking:
        the reply's first words came, or it failed first."""
        return self._thought

    @Property(str, notify=changed)
    def model(self):
        """The model writing the reply."""
        return self._model

    @Property(str, notify=changed)
    def error(self):
        """Why the last reply didn't come: "noModel" (none downloaded),
        "empty" (the model said nothing), or one of problem_of()'s; "" if
        it came."""
        return self._error

    @Property("QVariantMap", notify=changed)
    def errors(self):
        """Why the latest reply in each chat didn't come, if it didn't:
        chat id: {kind (as error), model, seconds it took to fail}."""
        return self._errors

    @Property("QVariantMap", notify=changed)
    def waiting(self):
        """The chats waiting for a reply while LEVAx writes one in another,
        each with when it was asked (milliseconds since 1970)."""
        return {chat_id: asked * 1000 for chat_id, (_, asked) in self._waiting.items()}

    @Slot(bool)
    def reply(self, spoken: bool = False) -> None:
        """Replies to the open chat's last message: now, or, while LEVAx
        writes a reply in another chat, once that is done. spoken: for
        voice mode, short and without Markdown."""
        chat_id = self._chats.currentChatId
        if not chat_id:
            return
        if self._task is not None:
            if chat_id != self._chat_id and chat_id not in self._waiting:
                self._waiting[chat_id] = (spoken, time.time())
                self.changed.emit()
            return
        self._start(chat_id, spoken)

    @Slot()
    def retry(self) -> None:
        """Try Again, after a reply failed: replies to the open chat once
        more, in place of what the failed reply had written."""
        chat_id = self._chats.currentChatId
        when = self._failed.pop(chat_id, None)
        if when is not None:
            self._chats.removeReply(chat_id, when)
        self.reply(False)

    def save_unfinished(self) -> None:
        """When LEVAx quits: keeps what the reply being written has so far,
        and lets it go."""
        if self._task is None:
            return
        self._closing = True
        text = (self._text + self._unshown).strip()
        if text or self._actions:
            self._chats.addReply(self._chat_id, text, self._model, self._actions, self._thought)
        self._task.cancel()

    def _start(self, chat_id: str, spoken: bool, asked: float = 0.0) -> None:
        """Starts replying to the chat; asked: when the user asked, if it
        waited for its turn."""
        code = self._chats.chatMode(chat_id) == "code"
        model = self._models.codeModel if code else self._models.currentModel
        self._errors.pop(chat_id, None)
        self._failed.pop(chat_id, None)
        if not model:
            self._error = "noModel"
            self._errors[chat_id] = {"kind": "noModel", "model": "", "seconds": 0.0}
            self._chat_id = chat_id
            self.changed.emit()
            self.finished.emit(False)
            return
        self._chat_id = chat_id
        self._text = ""
        self._unshown = ""
        self._actions = []
        self._new_round = False
        self.actionsChanged.emit()
        self._thinking = True
        self._error = ""
        self._model = model
        self._started_at = asked or time.time()  # the wait counts as thinking
        self._thought = 0.0
        self._task = asyncio.ensure_future(self._reply(chat_id, model, spoken, code))
        self.changed.emit()
        self.textChanged.emit()

    def _next(self) -> None:
        """Replies to the chat that has waited longest, if one waits."""
        while self._waiting and self._task is None and not self._closing:
            chat_id = next(iter(self._waiting))
            spoken, asked = self._waiting.pop(chat_id)
            self.changed.emit()
            history = self._chats.history(chat_id)
            if history and history[-1]["role"] == "user":  # still there, and not answered meanwhile
                self._start(chat_id, spoken, asked)

    @Slot()
    def stop(self) -> None:
        """Stops the reply to the open chat, if it waits its turn; else the
        reply being written."""
        chat_id = self._chats.currentChatId
        if chat_id in self._waiting:
            del self._waiting[chat_id]
            self.changed.emit()
        elif self._task is not None:
            self._task.cancel()

    @Slot(str)
    def stopChat(self, chat_id: str) -> None:
        """Stops the reply to that chat, whether being written or waiting
        its turn, and no other."""
        if chat_id in self._waiting:
            del self._waiting[chat_id]
            self.changed.emit()
        elif self._task is not None and chat_id and chat_id == self._chat_id:
            self._task.cancel()

    async def _reply(self, chat_id: str, model: str, spoken: bool, code: bool = False) -> None:
        complete = False
        history: list[dict] = []
        try:
            address = await self._models.engine_address()
            capabilities = await self._models.capabilities(model)
            sees = "vision" in capabilities if capabilities else self._models.sees_images(model)
            if sees and not code and self._for_pictures(model):
                system = PICTURE_SYSTEM + (SPOKEN if spoken else "")
            else:
                system = ((CODE_SYSTEM if code else SYSTEM) + (SEES_IMAGES if sees else NO_IMAGES)
                          + (SPOKEN if spoken else ""))
            tools = []
            # Mac control, in Chat mode: in Code mode, models write code for it
            # instead. Not for a model made for pictures (Moondream, Granite
            # Vision): the tools only confuse it.
            if (not code and self._computer is not None and self._computer.on
                    and capabilities and "tools" in capabilities and not self._for_pictures(model)):
                tools = self._computer.tools
                system += mac.INSTRUCTIONS
            # A model whose template has no place for instructions (Moondream)
            # gets a prompt written here, with short ones in front
            exchange = prompt_only(self._models.template(model)) if not tools else ""
            short = SHORT_SYSTEM + (SHORT_SEES_IMAGES if sees else "")
            # The chat that fits in what the model reads, beside the instructions
            context = self._models.context_for(model)
            budget = int(context * REPLY_SHARE) - tokens_in(short if exchange else system)
            side = self._models.picture_side(model) or PICTURE_SIDE
            for attempt in range(3):
                history = await self._messages(chat_id, sees, budget, side)
                messages = [{"role": "system", "content": system}] + history
                # A model made for less than the engine gives (Moondream)
                # reads only what it was made for, and takes less memory
                body = {"model": model, "messages": messages, "stream": True,
                        "keep_alive": self._models.keep_alive,
                        "options": {"num_ctx": context}}
                if exchange:
                    body = written_body(body, exchange, short, history)
                elif tools:
                    body["tools"] = tools
                    body["options"]["temperature"] = TOOL_TEMPERATURE
                if (not capabilities or "thinking" in capabilities) and not exchange:
                    body["think"] = thinking_option(model)
                try:
                    await self._answer(address, body, messages, chat_id, model)
                    break
                except OllamaError as error:
                    # The chat was more than the model reads at once (its
                    # length was guessed low): again, with less of it
                    if problem_of(error) != "tooLong" or self._answered() or attempt == 2:
                        raise
                    budget //= 2
                    log(f"{model} can't read that much at once; trying with less of the chat ({budget} tokens)")
            latest = latest_only(history)
            if not self._answered() and latest is not None:
                # Some small models (Moondream) answer nothing at all, such as
                # when a question comes again. Asked once more with only the
                # latest question and picture, they mostly do.
                log(f"{model} gave no answer; asking once more with only the latest message")
                if exchange:
                    retry = written_body(body, exchange, short, [latest])
                else:
                    retry = dict(body, messages=[{"role": "system", "content": system}, latest])
                    retry.pop("tools", None)
                await self._stream(address, retry)
            if not self._answered():
                self._error = "empty"  # say so, rather than nothing
            complete = True
        except asyncio.CancelledError:
            pass  # stopped: keep what was written
        except Exception as error:  # whatever it was, no reply
            log(f"{model} couldn't reply: {error!r}")
            self._error = problem_of(error)
            if self._error == "missing":
                # Deleted some other way: the model menu offers what there is
                self._models.rescan()
                if not (self._models.codeModel if code else self._models.currentModel):
                    self._error = "noModel"
        finally:
            if not self._closing:  # quitting: save_unfinished() kept the reply
                self._finish(chat_id, model, complete)

    def _finish(self, chat_id: str, model: str, complete: bool) -> None:
        """The reply is done, stopped or failed: keeps what it has, says
        so, and replies to the next chat waiting, if one is."""
        self._show()
        if self._thinking:  # no words: it thought all along
            self._thought = time.time() - self._started_at
        text = self._text.strip()
        saved = 0.0
        if text or self._actions:
            saved = self._chats.addReply(chat_id, text, model, self._actions, self._thought)
        if self._error:
            self._errors[chat_id] = {"kind": self._error, "model": model,
                                     "seconds": max(0.0, time.time() - self._started_at)}
            if saved and not self._actions:
                self._failed[chat_id] = saved  # Try Again writes it afresh
        self._actions = []
        self.actionsChanged.emit()
        self._task = None
        self._thinking = False
        self._text = ""
        self.changed.emit()
        self.textChanged.emit()
        self.finished.emit(complete and bool(text))
        self._next()

    async def _answer(self, address: str, body: dict, messages: list[dict], chat_id: str, model: str) -> None:
        """Streams the model's answer into the reply. Where it asks to use
        tools (Mac control), does what it asks, tells it how that went and
        lets it go on, up to MAX_TOOL_ROUNDS times."""
        done: dict[str, str] = {}  # tool calls made, and their results
        for round_ in range(MAX_TOOL_ROUNDS + 1):
            try:
                written, calls = await self._stream(address, body)
            except _NoThinking:
                body.pop("think")
                written, calls = await self._stream(address, body)
            if not calls or round_ == MAX_TOOL_ROUNDS:
                break
            # Do what it asked, tell it how that went, and let it go on
            messages.append({"role": "assistant", "content": written, "tool_calls": calls})
            for call in calls:
                function = call.get("function") or {}
                name = str(function.get("name", ""))
                arguments = function.get("arguments") or {}
                key = json.dumps([name, arguments], sort_keys=True, default=str)
                if key in done:
                    # Small models sometimes ask again for what is done
                    messages.append({"role": "tool", "tool_name": name,
                                     "content": f"Already done: {done[key]} Now answer the user."})
                    continue
                result, action = await self._computer.run(name, arguments, chat_id)
                done[key] = result
                log(f"{model} used {name}: {result[:200]!r}")
                if action is not None:
                    self._actions = self._actions + [action]
                    self.actionsChanged.emit()
                messages.append({"role": "tool", "tool_name": name, "content": result})
            self._new_round = True

    async def _messages(self, chat_id: str, sees_images: bool, budget: int,
                        side: int = PICTURE_SIDE) -> list[dict]:
        """The chat as the model reads it, the latest messages that fit in
        budget tokens: text, the text of text files attached, and, for a
        model that sees images, the pictures of the latest few messages, at
        most side pixels across. The chat's latest picture stays, even when
        its message doesn't fit, so that "it" still means the picture. The
        latest message, if it is too long by itself, is shortened."""
        history = self._chats.history(chat_id)
        picture_messages = 0
        messages = []
        for index in range(len(history) - 1, -1, -1):
            message = history[index]
            images = []
            files = []  # (name, text) of the text files attached
            unread = []
            for file in message["files"]:
                path = Path(file["path"])
                if file["image"] and sees_images and picture_messages < PICTURES_SENT:
                    picture = await self._picture(path, side)
                    if picture:
                        images.append(picture)
                        continue
                text = await asyncio.to_thread(text_of_file, path) if not file["image"] else ""
                if text:
                    files.append((file["name"], text))
                else:
                    unread.append(file["name"])
            if images:
                picture_messages += 1
            content = with_files(message["text"], files, unread)
            cost = tokens_in(content) + 8 + PICTURE_TOKENS * len(images)
            if not messages and cost > budget:
                # The latest message alone is more than the model reads at
                # once (a long file, or a long text pasted in): its files
                # are shortened, then, if need be, the message itself
                room = max(300, budget - 8 - PICTURE_TOKENS * len(images))
                if files:
                    rest = tokens_in(with_files(message["text"], [], unread)) + 30 * len(files)
                    share = max(100, (room - rest) // len(files))
                    files = [(name, shorten(text, share)) for name, text in files]
                content = shorten(with_files(message["text"], files, unread), room, keep_end=True)
                log(f"the latest message is more than the model reads at once ({cost} tokens or so): "
                    f"shortened to {tokens_in(content)}")
                cost = tokens_in(content) + 8 + PICTURE_TOKENS * len(images)
            if messages and cost > budget:
                # Older messages don't fit; but bring the latest picture along
                if sees_images and picture_messages == 0:
                    pictures = await self._latest_pictures(history[:index + 1], side)
                    oldest_question = next((entry for entry in reversed(messages) if entry["role"] == "user"), None)
                    if pictures and oldest_question is not None:
                        oldest_question["images"] = pictures
                break
            budget -= cost
            entry = {"role": message["role"], "content": content}
            if images:
                entry["images"] = images
            messages.append(entry)
        messages.reverse()
        return messages

    async def _latest_pictures(self, history: list[dict], side: int = PICTURE_SIDE) -> list[str]:
        """The pictures of the latest message in history that has some."""
        for message in reversed(history):
            paths = [Path(file["path"]) for file in message["files"] if file["image"]]
            if paths:
                pictures = [await self._picture(path, side) for path in paths]
                return [picture for picture in pictures if picture]
        return []

    async def _picture(self, path: Path, side: int = PICTURE_SIDE) -> str:
        try:
            key = (str(path), path.stat().st_mtime, side)
        except OSError:
            return ""
        if key not in self._pictures:
            self._pictures[key] = await asyncio.to_thread(picture_for_model, path, side)
            while len(self._pictures) > PICTURES_KEPT:  # the oldest go: each is ~100 kB of memory
                self._pictures.pop(next(iter(self._pictures)))
        return self._pictures.get(key, "")

    def _for_pictures(self, model: str) -> bool:
        """Whether the model is made only to read pictures: Moondream,
        Granite Vision, or one whose template has room only for a question."""
        return self._models.for_pictures(model) or bool(prompt_only(self._models.template(model)))

    def _answered(self) -> bool:
        """Whether the reply has something: text (shown or about to be) or
        something done on the Mac."""
        return bool((self._text + self._unshown).strip() or self._actions)

    def _add(self, content: str) -> None:
        """Adds to the reply, showing it at most every SHOW_EVERY seconds so
        that a quick model doesn't keep the interface busy."""
        self._unshown += content
        wait = SHOW_EVERY - (time.monotonic() - self._shown_at)
        if wait <= 0:
            self._show()
        elif self._show_later is None:
            self._show_later = asyncio.get_event_loop().call_later(wait, self._show)

    def _show(self) -> None:
        if self._show_later is not None:
            self._show_later.cancel()
            self._show_later = None
        if not self._unshown:
            return
        content, self._unshown = self._unshown, ""
        self._shown_at = time.monotonic()
        if self._thinking:
            self._thinking = False
            self._thought = time.time() - self._started_at
            self.changed.emit()
        self._text += content
        self.textChanged.emit()
        self.piece.emit(content)

    async def _stream(self, address: str, body: dict) -> tuple[str, list]:
        """Streams one answer from the model into the reply: what it wrote,
        and the tools it asked to use."""
        written = ""
        calls = []
        tools = {tool["function"]["name"] for tool in body.get("tools", [])}
        shown = 0  # of written; what may be a tool call written out isn't shown yet
        looped = False  # it went round in circles, and was stopped
        thoughts = Thoughts()  # thinking written into the answer isn't shown
        # Loading a big model and reading a long chat take a while; but if
        # nothing comes for REPLY_PATIENCE seconds, something is wrong
        timeout = httpx.Timeout(REPLY_PATIENCE, connect=10)
        async with httpx.AsyncClient(timeout=timeout) as http:
            path = "/api/generate" if "prompt" in body else "/api/chat"  # a prompt written here, or a chat
            async with http.stream("POST", f"{address}{path}", json=body) as response:
                if response.status_code != 200:
                    said = ollama_message((await response.aread()).decode("utf-8", "replace"))
                    if "think" in said.lower() and "think" in body:
                        raise _NoThinking()
                    raise OllamaError(response.status_code, said)
                lines = response.aiter_lines()
                try:
                    async for line in lines:
                        if not line.strip():
                            continue
                        try:
                            news = json.loads(line)
                        except ValueError:
                            continue  # not part of the answer
                        if not isinstance(news, dict):
                            continue
                        if news.get("error"):
                            if ("think" in str(news["error"]).lower() and "think" in body
                                    and not self._text and not self._unshown):
                                raise _NoThinking()
                            raise OllamaError(0, str(news["error"]))
                        message = news.get("message") or {}
                        calls += message.get("tool_calls") or []
                        content = thoughts.feed(message.get("content") or news.get("response") or "")
                        if not content:
                            continue
                        written += content
                        upto = held_from(written, shown) if tools else len(written)
                        if upto > shown:
                            self._show_written(written[shown:upto])
                            shown = upto
                            reply = self._text + self._unshown
                            cut = loop_cut(reply)
                            if cut >= 0:
                                # Leaving stops the model writing
                                log(f"{body.get('model')} went round in circles; stopped after "
                                    f"{len(reply)} characters and kept {cut}")
                                self._cut(cut)
                                looped = True
                                break
                finally:
                    # Left early (an error, or a reply going round in
                    # circles): the answer is closed here, then what read
                    # it, so nothing is left for Python to close later,
                    # outside this task, which makes httpx print errors
                    await response.aclose()
                    await lines.aclose()
        if looped:
            return written[:shown], calls
        written += thoughts.flush()
        if shown < len(written):
            found = written_tool_calls(written[shown:], tools) if written[shown:].strip() else []
            if found:
                return written[:shown], calls + found
            self._show_written(written[shown:])
        return written, calls

    def _cut(self, length: int) -> None:
        """Cuts the reply back to its first length characters, those on
        screen too."""
        keep = (self._text + self._unshown)[:length].rstrip()
        if len(keep) >= len(self._text):
            self._unshown = keep[len(self._text):]
        else:
            self._text = keep
            self._unshown = ""
            self.textChanged.emit()

    def _show_written(self, content: str) -> None:
        if self._new_round:
            # After using tools: a new paragraph
            self._new_round = False
            if (self._text + self._unshown).strip():
                self._add("\n\n")
        self._add(content)


def prompt_only(template: str) -> str:
    """For a model whose template is only a question and its answer, with
    no place for instructions or the chat (Moondream's), one exchange of it,
    with {{ .Prompt }} and {{ .Response }} to fill in; else ""."""
    if ".System" in template or ".Messages" in template:
        return ""
    exchange = template.replace("{{ if .Prompt }}", "").replace("{{ end }}", "")
    if exchange.count("{{") != 2 or "{{ .Prompt }}" not in exchange or "{{ .Response }}" not in exchange:
        return ""
    return exchange


def written_body(body: dict, exchange: str, instructions: str, history: list[dict]) -> dict:
    """The request for a prompt-only model: the instructions, then the chat
    written as its template writes it, up to the answer to come. Pictures
    are marked [img-N] at the start of their question."""
    turns: list[list] = []  # [question, answer]
    pictures: list[str] = []
    for message in history:
        if message["role"] == "user":
            marks = ""
            for picture in message.get("images") or []:
                marks += f"[img-{len(pictures)}] "
                pictures.append(picture)
            question = marks + message["content"]
            if turns and turns[-1][1] is None:
                turns[-1][0] += "\n" + question  # asked again before an answer
            else:
                turns.append([question, None])
        elif message["role"] == "assistant" and turns and turns[-1][1] is None:
            turns[-1][1] = message["content"]
    prompt = instructions.strip() + "\n\n"
    for question, answer in turns[:-1]:
        prompt += exchange.replace("{{ .Prompt }}", question).replace("{{ .Response }}", answer or "")
    if turns:
        prompt += exchange.split("{{ .Response }}")[0].replace("{{ .Prompt }}", turns[-1][0])
    written = {key: value for key, value in body.items() if key not in ("messages", "tools", "think")}
    written.update(prompt=prompt.rstrip(), raw=True)
    if pictures:
        written["images"] = pictures
    return written


def latest_only(history: list[dict]) -> dict | None:
    """The latest user message alone, with the latest pictures of the chat
    if it has none of its own. None if there is no user message."""
    latest = next((message for message in reversed(history) if message["role"] == "user"), None)
    if latest is None:
        return None
    message = {"role": "user", "content": latest["content"]}
    pictures = latest.get("images") or next((m["images"] for m in reversed(history) if m.get("images")), None)
    if pictures:
        message["images"] = pictures
    return message


# Small models sometimes go round in circles, writing the same sentence
# again and again until they fill their context (Granite Vision wrote one
# 49 times). LEVAx stops them and keeps it once. A long stretch (a
# sentence) is a loop once it comes LOOP_TIMES times in a row; a short one
# (a line of a song's chorus may come three times) LOOP_TIMES_SHORT times
# and LOOP_WORDS words or LOOP_CHARACTERS characters in all. Code repeats
# itself more (a game's map of rows of zeros): there, only the same lines
# LOOP_TIMES_IN_CODE times in a row.
LOOP_TIMES = 3
LOOP_TIMES_SHORT = 5
LOOP_LONG_WORDS = 12       # a stretch of this many words is a long one...
LOOP_LONG_CHARACTERS = 60  # ...or, without spaces (Chinese, Japanese), of this many characters
LOOP_WORDS = 24
LOOP_CHARACTERS = 150
LOOP_TIMES_IN_CODE = 50
LOOP_LOOK = 4000           # characters at the end of a reply that are looked at
LOOP_LONGEST_WORDS = 80    # the longest stretch looked for, in words...
LOOP_LONGEST_CHARACTERS = 400  # ...in characters...
LOOP_LONGEST_LINES = 10    # ...and in lines of code
LOOP_WORD = re.compile(r"\w+")
LIST_NUMBER = re.compile(r"(?:^|\n)[ \t]*\d+[.)]")  # "2." starting a line: numbered loops count
LIST_MARK = re.compile(r"\n[ \t]*(?:[-*+•]|\d+[.)])[ \t]+$")
SENTENCE_END = re.compile(r"[。！？]|[.!?…][\"'”’)\]*_]*(?=\s|$)|\n")
ENDS_SENTENCE = re.compile(r"(?:[。！？]|[.!?…][\"'”’)\]*_]*|\n)\s*$")


def loop_cut(text: str) -> int:
    """Where to cut a reply that has started going round in circles: after
    the first time round, at the end of a sentence. -1 if it hasn't."""
    if _in_code(text, len(text)):
        return _code_loop_cut(text)
    start = max(0, len(text) - LOOP_LOOK)
    tail = text[start:]
    cuts = []
    # Word by word, so that punctuation and numbered lists don't hide a loop
    numbers = {match.end() - 1 for match in LIST_NUMBER.finditer(tail)}
    words = [(start + match.start(), match.group().lower()) for match in LOOP_WORD.finditer(tail)
             if match.end() not in numbers]
    if words and text[-1:].isalnum():
        words.pop()  # the last word may not be finished
    tokens = [word for _, word in words]
    count = len(tokens)
    for period in range(1, min(LOOP_LONGEST_WORDS, count // LOOP_TIMES) + 1):
        times = (LOOP_TIMES if period >= LOOP_LONG_WORDS
                 else max(LOOP_TIMES_SHORT, -(-LOOP_WORDS // period)))
        if times * period > count:
            continue
        stretch = tokens[count - times * period:]
        if stretch[period:] != stretch[:-period]:
            continue
        first = count - times * period
        while first > 0 and tokens[first - 1] == tokens[first - 1 + period]:
            first -= 1
        if _in_code(text, words[first][0]):
            continue
        cuts.append(_sentence_cut(text, words[first + period][0], words[first + 2 * period][0]))
        break
    # Character by character, for writing without spaces, and symbols
    for period in range(1, LOOP_LONGEST_CHARACTERS + 1):
        times = (LOOP_TIMES if period >= LOOP_LONG_CHARACTERS
                 else max(LOOP_TIMES_SHORT, -(-LOOP_CHARACTERS // period)))
        length = times * period
        if length > len(tail):
            continue
        stretch = tail[-length:]
        if stretch[period:] != stretch[:-period] or not stretch[:period].strip():
            continue
        first = len(text) - length
        while first > start and text[first - 1] == text[first - 1 + period]:
            first -= 1
        if _in_code(text, first):
            continue
        cuts.append(_sentence_cut(text, first + period, first + 2 * period))
        break
    return min(cuts) if cuts else -1


def _code_loop_cut(text: str) -> int:
    """loop_cut for code being written: the same lines LOOP_TIMES_IN_CODE
    times in a row, kept once."""
    begins = text.rfind("```")
    lines = text[begins:].split("\n")[1:-1]  # whole lines, after the fence's own
    offsets = []
    offset = begins + len(text[begins:].split("\n")[0]) + 1
    for line in lines:
        offsets.append(offset)
        offset += len(line) + 1
    keys = [line.strip() for line in lines]
    for period in range(1, LOOP_LONGEST_LINES + 1):
        length = LOOP_TIMES_IN_CODE * period
        if length > len(keys):
            break
        stretch = keys[-length:]
        if stretch[period:] == stretch[:-period] and any(len(key) > 2 for key in stretch[:period]):
            first = len(keys) - length
            while first > 0 and keys[first - 1] == keys[first - 1 + period]:
                first -= 1
            return len(text[:offsets[first + period]].rstrip())
    return -1


def _in_code(text: str, position: int) -> bool:
    """Whether position in Markdown text is inside a fenced code block."""
    return text.count("```", 0, position) % 2 == 1


def _sentence_cut(text: str, second: int, third: int) -> int:
    """Where to end a reply whose loop goes round the second time at
    second, and the third at third: there, if a sentence or line ends
    there; or else where the sentence the first time round ended in ends,
    if before third; or else there anyway."""
    mark = LIST_MARK.search(text, 0, second)  # "- " or "2. " in front of it
    if mark:
        second = mark.start() + 1
    if ENDS_SENTENCE.search(text, 0, second) or not text[:second].strip():
        return len(text[:second].rstrip())
    found = SENTENCE_END.search(text, second, third)
    return found.end() if found else len(text[:second].rstrip())


def maybe_tool_call(text: str) -> bool:
    """Whether text, the start of an answer, could still be a tool call
    that a small model wrote out instead of making it."""
    text = text.lstrip()
    if not text:
        return True
    for start in ("<tool_call>", "<|tool_call|>", "functools"):
        if start.startswith(text) or text.startswith(start):
            return True
    if text.startswith("```"):
        rest = text[3:]
        return len(rest) < 5 and "json".startswith(rest.strip()) or rest.startswith("json") or rest.lstrip().startswith(("{", "["))
    return text.startswith(("{", "["))


def held_from(text: str, start: int) -> int:
    """Where, from start on, text may begin a tool call written out: the
    first line start from which it still could be one, or its end."""
    starts = [start] if start == 0 or text[start - 1] == "\n" else []
    starts += [index + 1 for index in range(start, len(text)) if text[index] == "\n"]
    return next((at for at in starts if maybe_tool_call(text[at:])), len(text))


def balanced(text: str) -> str:
    """JSON with brackets a small model left out put back."""
    out, stack, quoted, escaped = [], [], False, False
    pairs = {"{": "}", "[": "]"}
    for char in text:
        if quoted:
            escaped = not escaped and char == "\\"
            quoted = escaped or char != '"'
        elif char == '"':
            quoted = True
        elif char in pairs:
            stack.append(pairs[char])
        elif char in "}]":
            while stack and stack[-1] != char:
                out.append(stack.pop())
            if stack:
                stack.pop()
        out.append(char)
    return "".join(out + stack[::-1])


def written_tool_calls(text: str, names: set[str]) -> list[dict]:
    """The tool calls text starts with, written out, in Ollama's form
    ({"function": {"name", "arguments"}}); else none. What follows them is
    dropped: small models go on to make up how the call went."""
    text = text.strip()
    text = re.sub(r"^```(?:json)?\s*", "", text)
    text = re.sub(r"^(<tool_call>|<\|tool_call\|>|functools)\s*", "", text)
    found = None
    for attempt in (text, balanced(text)):
        try:
            found = json.JSONDecoder().raw_decode(attempt)[0]
            break
        except ValueError:
            continue
    if found is None:
        return []
    calls = []
    for item in found if isinstance(found, list) else [found]:
        if not isinstance(item, dict):
            return []
        function = item.get("function") if isinstance(item.get("function"), dict) else item
        name = function.get("name") or next((item[key] for key in ("function", "type", "tool")
                                             if isinstance(item.get(key), str) and item[key] in names), None)
        arguments = function.get("arguments", function.get("parameters", {}))
        if isinstance(arguments, str):
            try:
                arguments = json.loads(arguments)
            except ValueError:
                arguments = {}
        if not isinstance(arguments, dict) or arguments.get("type") == "object" or "properties" in arguments:
            arguments = {}  # it wrote the tool's description, not a call
        if name not in names:
            return []
        calls.append({"function": {"name": name, "arguments": arguments}})
    return calls


class _NoThinking(Exception):
    """The model doesn't take the think option."""
