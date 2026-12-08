"""The AI models LEVAx runs on this Mac, and Ollama, the engine that runs them.

LEVAx carries its own Ollama: tools/build_macos.py puts it in the app, so
there is nothing else to install. LEVAx runs it privately, on a port of its
own and with the models in its own data folder, so an Ollama the user
installed separately is left alone. The engine starts the first time it is
needed and stops when LEVAx quits. It keeps one model in memory at a time,
reading only as much of a chat as this Mac's memory allows (engine_limits),
so that a model doesn't slow the whole Mac down.

Settings > Models lists the AI models in CATALOG, and any other model in
Ollama's folder. A model is downloaded only when the user asks for it, and
can be deleted again. The message box offers the models downloaded; those
that see images can read pictures attached to a message.

The voice models (VOICE_CATALOG) download the same way, from the Plugins
page: one that speaks (Text to Speech) and ones that listen (Speech to
Text). levax/voice.py runs them, with sherpa-onnx rather than Ollama, so
they come from sherpa-onnx's releases as archives, unpacked into the Voice
folder next to the models.
"""

import asyncio
import json
import os
import shutil
import signal
import socket
import subprocess
import sys
import tarfile
import time
from pathlib import Path

import httpx
import psutil
from PySide6.QtCore import Property, QObject, QSettings, QStandardPaths, Signal, Slot

from levax.bundle import installed_bundle
from levax.chats import ListModel

# id (as Ollama names it), name, what it's for ("chat", "code" or
# "search"), download size in bytes (as Ollama's library gave it in
# December 2026), and whether it sees images (it can read pictures attached
# to a message: checked on 7 December 2026 against the build a Mac downloads,
# for a projector or, in an MLX build, picture weights). Each kind smallest
# first. Where Ollama has an MLX build of
# a model as well, it downloads that one on Apple silicon (it runs those
# faster there), so the size is the MLX build's.
CATALOG = [
    ("qwen3.5:0.8b", "Qwen3.5 0.8B", "chat", 1_244_131_357, True),
    ("moondream:latest", "Moondream 2", "chat", 1_738_451_197, True),
    ("qwen3-vl:2b-instruct", "Qwen3-VL 2B", "chat", 1_930_568_531, True),
    ("granite3.2-vision:2b", "Granite Vision 2B", "chat", 2_437_852_465, True),
    ("phi4-mini:latest", "Phi-4-mini 3.8B", "chat", 2_491_876_774, False),
    ("qwen3.5:2b", "Qwen3.5 2B", "chat", 3_117_475_416, True),
    ("qwen3.5:4b", "Qwen3.5 4B", "chat", 3_973_304_734, True),
    ("qwen3-vl:4b-instruct", "Qwen3-VL 4B", "chat", 3_337_225_651, True),
    ("gemma4:e2b", "Gemma 4 E2B", "chat", 7_476_594_888, True),
    ("qwen3.5:9b", "Qwen3.5 9B", "chat", 8_903_014_479, True),
    ("gemma4:e4b", "Gemma 4 E4B", "chat", 9_461_575_918, True),
    ("gemma4:12b", "Gemma 4 12B", "chat", 7_714_091_072, True),
    ("gpt-oss:20b", "gpt-oss 20B", "chat", 13_793_441_566, False),
    ("qwen3.8:27b", "Qwen3.8 27B", "chat", 18_174_721_596, True),
    ("qwen3.6:27b", "Qwen3.6 27B", "chat", 18_785_065_845, True),
    ("gemma4:26b", "Gemma 4 26B", "chat", 18_334_412_236, True),
    ("gemma4:31b", "Gemma 4 31B", "chat", 19_424_434_468, True),
    ("qwen3.5:35b", "Qwen3.5 35B", "chat", 21_909_193_959, True),
    ("gpt-oss:120b", "gpt-oss 120B", "chat", 65_369_819_583, False),
    ("qwen3.5:122b", "Qwen3.5 122B", "chat", 81_370_036_360, True),
    # Made for code: they write, explain and fix it, and are weak at the rest
    ("qwen2.5-coder:0.5b", "Qwen2.5-Coder 0.5B", "code", 397_821_026, False),
    ("deepseek-coder:1.3b", "DeepSeek Coder 1.3B", "code", 776_080_356, False),
    ("qwen2.5-coder:1.5b", "Qwen2.5-Coder 1.5B", "code", 986_061_602, False),
    ("qwen2.5-coder:3b", "Qwen2.5-Coder 3B", "code", 1_929_912_139, False),
    ("deepseek-coder:6.7b", "DeepSeek Coder 6.7B", "code", 3_827_834_020, False),
    ("qwen2.5-coder:7b", "Qwen2.5-Coder 7B", "code", 4_683_087_074, False),
    ("qwen2.5-coder:14b", "Qwen2.5-Coder 14B", "code", 8_988_123_810, False),
    ("devstral-small-2:24b", "Devstral Small 2 24B", "code", 15_177_373_679, True),
    ("qwen3-coder:30b", "Qwen3-Coder 30B", "code", 18_556_700_222, False),
    ("qwen3-embedding:0.6b", "Qwen3 Embedding 0.6B", "search", 639_150_858, False),
]
PURPOSES = ("chat", "code", "search")  # the order Settings lists them in

# What Settings > Models says about a model, when its info button is
# pressed: by the start of its name, the family it belongs to (the text is
# "about-<family>" in the translations) and who made it. The first match wins.
FAMILIES = [
    ("qwen3-embedding", "embedding", "Alibaba"),
    ("qwen3-vl", "qwen-vl", "Alibaba"),
    ("qwen2.5-coder", "qwen-coder", "Alibaba"),
    ("qwen3-coder", "qwen-coder", "Alibaba"),
    ("qwen", "qwen", "Alibaba"),
    ("moondream", "moondream", "M87 Labs"),
    ("granite3.2-vision", "granite-vision", "IBM"),
    ("phi4", "phi", "Microsoft"),
    ("gemma", "gemma", "Google"),
    ("gpt-oss", "gpt-oss", "OpenAI"),
    ("deepseek-coder", "deepseek-coder", "DeepSeek"),
    ("devstral", "devstral", "Mistral AI"),
    ("supertonic", "supertonic", "Supertone"),
    ("parakeet", "parakeet", "NVIDIA"),
    ("whisper", "whisper", "OpenAI"),
]
# Words in the name of a model LEVAx doesn't list that make it one for code
CODE_WORDS = ("coder", "codellama", "codegemma", "codestral", "devstral", "starcoder", "granite-code",
              "codeqwen")

# The voice models: id, name, "speak" or "listen", download size in bytes,
# and the archive. Supertonic 3 speaks 31 languages. Parakeet listens fast
# in 25 European languages; Whisper Turbo in about 100, more slowly.
VOICE_RELEASES = "https://github.com/k2-fsa/sherpa-onnx/releases/download"
VOICE_CATALOG = [
    ("supertonic", "Supertonic 3", "speak", 128_774_318,
     f"{VOICE_RELEASES}/tts-models/sherpa-onnx-supertonic-3-tts-int8-2026-05-11.tar.bz2"),
    ("parakeet", "Parakeet v3", "listen", 487_211_443,
     f"{VOICE_RELEASES}/asr-models/sherpa-onnx-nemo-parakeet-tdt-0.6b-v3-int8.tar.bz2"),
    ("whisper-turbo", "Whisper Turbo", "listen", 563_790_207,
     f"{VOICE_RELEASES}/asr-models/sherpa-onnx-whisper-turbo.tar.bz2"),
]
# Finds where speech starts and stops, for the listening models (644 kB)
VAD_URL = f"{VOICE_RELEASES}/asr-models/silero_vad.onnx"
VAD_FILE = "silero_vad.onnx"
DONE_FILE = ".complete"  # in a voice model's folder once it is all unpacked

# The chat model to suggest: the first of these that fits this Mac
RECOMMENDED_CHAT = ["qwen3.6:27b", "gemma4:12b", "qwen3.5:9b", "qwen3.5:4b", "qwen3.5:2b", "qwen3.5:0.8b"]
# The model that sees images to suggest, on a Mac where the chat model
# suggested doesn't see them, or for a quicker look at pictures
RECOMMENDED_VISION = ["qwen3-vl:4b-instruct", "qwen3-vl:2b-instruct"]
# Suggested as well on every Mac it runs on comfortably: small and quick,
# for questions about pictures
RECOMMENDED_PICTURES = "moondream:latest"
# Made to read pictures and documents, and weak at the rest. They don't get
# the Mac control tools, which only confuse them (assistant.py).
PICTURE_MODELS = ("moondream", "granite3.2-vision")
# The model to suggest for Code mode: the first of these that runs
# comfortably, with room to spare for the code editor and the browser
RECOMMENDED_CODE = ["qwen3-coder:30b", "qwen2.5-coder:14b", "qwen2.5-coder:7b", "qwen2.5-coder:3b",
                    "qwen2.5-coder:1.5b", "qwen2.5-coder:0.5b"]
COMFORTABLE_SHARE = 0.8  # of what fits: a model that comfortable leaves room for other apps

# Disk space left free after a download, for macOS and the other apps
SPARE_SPACE = 2 * (1 << 30)
# A voice model's archive and its unpacked files are on the disk at once
VOICE_SPACE_FACTOR = 3
# Seconds without a byte from a download before it counts as failed. Ollama
# checks a big model for minutes after downloading it, saying nothing.
PULL_PATIENCE = 900
VOICE_PATIENCE = 60

# A Mac's graphics can use about this much of its memory for a model
MEMORY_SHARE = 0.7
# A model needs about this much more than its download while it runs
RUNNING_OVERHEAD = 1.25
GB = 1 << 30

SETTINGS_KEY = "models/current"
CODE_SETTINGS_KEY = "models/currentCode"  # the model chosen in Code mode
ROLES = ["modelId", "name", "purpose", "size", "fit", "recommended", "status", "progress", "vision",
         "family", "maker"]

ENGINE_VARIABLE = "LEVAX_OLLAMA"  # another engine to use, for testing
FOLDER_VARIABLE = "LEVAX_MODELS"  # another models folder, for testing
# Ollama keeps a manifest for each model it has, at
# <folder>/<host>/<namespace>/<name>/<tag>, in one of these folders: the
# older layout, or the one Ollama 0.40 writes as well
MANIFEST_FOLDERS = ("manifests", "manifests-v2")
LIBRARY_HOSTS = ("registry.ollama.ai", "ollama.com")


def log(text: str) -> None:
    print(f"LEVAx: {text}", file=sys.stderr)


def models_folder() -> Path:
    """~/Library/Application Support/LEVAx/LEVAx/Models"""
    if os.environ.get(FOLDER_VARIABLE):
        return Path(os.environ[FOLDER_VARIABLE])
    data = Path(QStandardPaths.writableLocation(QStandardPaths.StandardLocation.AppDataLocation))
    return data / "Models"


def voice_folder(models: Path | None = None) -> Path:
    """~/Library/Application Support/LEVAx/LEVAx/Voice"""
    return (models or models_folder()).parent / "Voice"


def engine_log() -> Path:
    return Path.home() / "Library" / "Logs" / "LEVAx" / "ollama.log"


def find_engine() -> Path | None:
    """The Ollama to run: the one in LEVAx.app, or, running from source, the
    one the build unpacked, or one installed on this Mac."""
    candidates = []
    if os.environ.get(ENGINE_VARIABLE):
        candidates.append(Path(os.environ[ENGINE_VARIABLE]))
    bundle = installed_bundle()
    if bundle is not None:
        candidates.append(bundle / "Contents" / "Resources" / "Ollama" / "ollama")
    else:
        candidates.append(Path(__file__).resolve().parent.parent / "build" / "ollama" / "ollama")
        candidates.append(Path("/Applications/Ollama.app/Contents/Resources/ollama"))
        if shutil.which("ollama"):
            candidates.append(Path(shutil.which("ollama")))
    return next((path for path in candidates if path.is_file() and os.access(path, os.X_OK)), None)


def free_port() -> int:
    with socket.socket() as probe:
        probe.bind(("127.0.0.1", 0))
        return probe.getsockname()[1]


def fit(size: int, memory: int) -> str:
    """Whether a model runs well on a Mac with this much memory: "fits",
    "tight" (it runs, slowly, with little room to spare), or "tooBig"."""
    budget = memory * MEMORY_SHARE
    if size * RUNNING_OVERHEAD <= budget:
        return "fits"
    return "tight" if size <= budget else "tooBig"


def engine_limits(memory: int) -> tuple[int, str]:
    """How much of a chat a model reads at once (its context, in tokens),
    and how long it stays loaded after replying, on a Mac with this much
    memory. Left to itself, Ollama gives a model all the context it can
    take (262,144 tokens for Qwen3.5), and on an 8 GB Mac a model then
    takes nearly all the memory and slows the whole Mac down."""
    if memory <= 8.5 * GB:
        return 8192, "2m"
    if memory <= 16.5 * GB:
        return 16384, "5m"
    return 32768, "10m"


def scan_manifests(folder: Path) -> dict[str, int]:
    """The models Ollama has in folder, whatever got them there: model id
    (as Ollama names it, such as qwen3.5:4b or hf.co/user/model:tag) → size
    in bytes."""
    found: dict[str, int] = {}
    for layout in MANIFEST_FOLDERS:
        base = folder / layout
        if not base.is_dir():
            continue
        for manifest in base.glob("*/*/*/*"):
            try:
                host, namespace, name, tag = manifest.relative_to(base).parts
            except ValueError:
                continue
            if tag.startswith("."):
                continue
            if host in LIBRARY_HOSTS:
                model_id = f"{name}:{tag}" if namespace == "library" else f"{namespace}/{name}:{tag}"
            else:
                model_id = f"{host}/{namespace}/{name}:{tag}"
            if model_id in found:
                continue
            try:
                layers = json.loads(manifest.read_text(encoding="utf-8")).get("layers", [])
                found[model_id] = sum(int(layer.get("size", 0)) for layer in layers)
            except (OSError, ValueError, TypeError, AttributeError):
                continue  # half written, or not a manifest
    return found


def guess_purpose(model_id: str) -> str:
    """For a model LEVAx doesn't list: "search" for one that makes
    embeddings (it can't chat), "code" for one made for code, else "chat"."""
    name = model_id.lower()
    if "embed" in name:
        return "search"
    return "code" if any(word in name for word in CODE_WORDS) else "chat"


def family(model_id: str) -> tuple[str, str]:
    """The family a model belongs to and who made it, for its description;
    ("unknown", "") for one LEVAx knows nothing about."""
    name = model_id.lower().rsplit("/", 1)[-1]
    return next(((key, maker) for start, key, maker in FAMILIES if name.startswith(start)), ("unknown", ""))


def comfortable(size: int, memory: int) -> bool:
    """Whether a model runs with room to spare for other apps."""
    return size * RUNNING_OVERHEAD <= memory * MEMORY_SHARE * COMFORTABLE_SHARE


def guess_vision(model_id: str) -> bool:
    """For a model LEVAx doesn't list, until Ollama says: whether it sees
    images, going by its name."""
    name = model_id.lower()
    return any(word in name for word in ("vision", "-vl", "llava", "moondream", "minicpm-v", "gemma3", "gemma4",
                                         "qwen3.5", "qwen3.6", "qwen3.8", "mistral-small3", "ministral-3"))


class ModelError(Exception):
    """Why a download or the engine failed, for the log."""


class Engine:
    """LEVAx's own Ollama server."""

    def __init__(self, folder: Path, memory: int):
        self._folder = folder
        self._process: subprocess.Popen | None = None
        self._starting: asyncio.Future | None = None
        self.context, self.keep_alive = engine_limits(memory)
        self.address = ""

    @property
    def running(self) -> bool:
        return self._process is not None and self._process.poll() is None

    def _pid_file(self) -> Path:
        return self._folder / "engine.pid"

    def _stop_leftover(self) -> None:
        """Stops an engine an earlier LEVAx left running, if it crashed."""
        try:
            pid = int(self._pid_file().read_text())
            process = psutil.Process(pid)
            if process.name() == "ollama" and str(self._folder) in process.environ().get("OLLAMA_MODELS", ""):
                process.terminate()
                process.wait(5)
        except (OSError, ValueError, psutil.Error):
            pass

    async def start(self) -> None:
        """Starts the engine, if it isn't running, and waits until it
        answers. Callers that come while it starts wait for the same start."""
        if self.running and self._starting is None:
            return
        if self._starting is None:
            self._starting = asyncio.ensure_future(self._start())
        starting = self._starting
        try:
            await asyncio.shield(starting)
        finally:
            if starting.done() and self._starting is starting:
                self._starting = None

    async def _start(self) -> None:
        engine = find_engine()
        if engine is None:
            raise ModelError("there is no Ollama to run the models with")
        self._folder.mkdir(parents=True, exist_ok=True)
        await asyncio.to_thread(self._stop_leftover)
        port = free_port()
        environment = {
            **os.environ,
            "OLLAMA_HOST": f"127.0.0.1:{port}",
            "OLLAMA_MODELS": str(self._folder),
            "OLLAMA_CONTEXT_LENGTH": str(self.context),
            "OLLAMA_KEEP_ALIVE": self.keep_alive,
            "OLLAMA_MAX_LOADED_MODELS": "1",  # one model in memory at a time
            "OLLAMA_NUM_PARALLEL": "1",       # one reply at a time, so no memory for more
            "OLLAMA_FLASH_ATTENTION": "1",
            "OLLAMA_NO_CLOUD": "1",           # LEVAx runs everything on the Mac
        }
        engine_log().parent.mkdir(parents=True, exist_ok=True)
        with open(engine_log(), "a", encoding="utf-8") as output:
            output.write(f"\n--- {time.strftime('%Y-%m-%d %H:%M:%S')} {engine} serve, port {port}\n")
            output.flush()
            self._process = subprocess.Popen([str(engine), "serve"], env=environment, stdin=subprocess.DEVNULL,
                                             stdout=output, stderr=output)
        self._pid_file().write_text(str(self._process.pid))
        self.address = f"http://127.0.0.1:{port}"
        async with httpx.AsyncClient(timeout=2) as http:
            for _ in range(150):  # up to 30 seconds
                if not self.running:
                    raise ModelError(f"Ollama stopped as it started (see {engine_log()})")
                try:
                    if (await http.get(f"{self.address}/api/version")).status_code == 200:
                        return
                except httpx.HTTPError:
                    pass
                await asyncio.sleep(0.2)
        self.stop()
        raise ModelError(f"Ollama didn't start (see {engine_log()})")

    def stop(self) -> None:
        if self._starting is not None:
            self._starting.cancel()
            self._starting = None
        if self._process is None:
            return
        if self._process.poll() is None:
            self._process.send_signal(signal.SIGTERM)
            try:
                self._process.wait(5)
            except subprocess.TimeoutExpired:
                self._process.kill()
                self._process.wait()
        self._process = None
        self._pid_file().unlink(missing_ok=True)


class ModelManager(QObject):
    """The models for QML: what there is, what is downloaded, downloading
    and deleting them, and the chat model chosen in the message box.

    What is downloaded is read from Ollama's folder, so a model that got
    there some other way shows too. The folder is read again after each
    download or deletion, and when the interface asks (rescan), such as
    when the model menu opens."""

    chatModelsChanged = Signal()   # downloadedModels / chatModels changed
    currentModelChanged = Signal()
    voiceModelsChanged = Signal()  # a voice model was downloaded or deleted

    def __init__(self, parent=None, folder: Path | None = None, memory: int | None = None):
        super().__init__(parent)
        self._folder = folder or models_folder()
        self._memory = memory or psutil.virtual_memory().total
        self._engine = Engine(self._folder, self._memory)
        self._voice_folder = voice_folder(self._folder)
        self._downloaded_model = ListModel(ROLES, "modelId", self)
        self._available_model = ListModel(ROLES, "modelId", self)
        self._voice_model = ListModel(ROLES, "modelId", self)
        self._states: dict[str, str] = {}      # "downloading" or "failed" while it matters
        self._progress: dict[str, float] = {}
        self._tasks: dict[str, asyncio.Task] = {}
        self._found: dict[str, int] = {}       # the models in Ollama's folder → size
        self._capabilities: dict[str, set[str]] = {}  # as Ollama gave them
        self._contexts: dict[str, int] = {}  # the most tokens each model can read, as Ollama gave it
        self._templates: dict[str, str] = {}  # how each model's prompt is written, as Ollama gave it
        self._picture_sides: dict[str, int] = {}  # see picture_side()
        self._picker: list[dict] = []
        self._recommended_chat = ""
        self._recommended_code = ""
        self._current = QSettings().value(SETTINGS_KEY, "", str)
        self._current_code = QSettings().value(CODE_SETTINGS_KEY, "", str)
        self._refresh(rescan=True)

    # --- for QML ---

    @Property(QObject, constant=True)
    def downloadedModels(self):
        """The models downloaded, for Settings > Models: chat models first."""
        return self._downloaded_model

    @Property(QObject, constant=True)
    def availableModels(self):
        """The models to download, smallest first."""
        return self._available_model

    @Property(QObject, constant=True)
    def voiceModels(self):
        """The voice models, for the Plugins page."""
        return self._voice_model

    @Property("QVariantList", notify=voiceModelsChanged)
    def installedVoiceModels(self):
        """The ids of the voice models downloaded."""
        return [entry[0] for entry in VOICE_CATALOG if self._installed(entry[0])]

    def voice_model_path(self, model_id: str) -> Path:
        return self._voice_folder / model_id

    def vad_path(self) -> Path:
        return self._voice_folder / VAD_FILE

    async def engine_address(self) -> str:
        """The address of the running engine; starts it if need be."""
        await self._engine.start()
        return self._engine.address

    @property
    def context(self) -> int:
        """How many tokens of a chat the model reads at once."""
        return self._engine.context

    def context_for(self, model_id: str) -> int:
        """How many tokens of a chat this model reads at once: the engine's
        context, or less for a model made for less (Moondream: 2,048).
        Known once capabilities() has asked about the model."""
        return min(self.context, self._contexts.get(model_id) or self.context)

    def picture_side(self, model_id: str) -> int:
        """The most pixels across a picture for this model should be; 0 for
        as big as LEVAx makes them. A projector that cuts a big picture into
        tiles (LLaVA-NeXT's "anyres": Granite Vision) gets a picture no bigger
        than one tile: Ollama 0.40 hands it the tiles in a way it can't put
        together, and it sees noise. Granite Vision then made up a list of
        quiz questions for a red circle, or said it can't see pictures; at
        one tile it saw them right. Known once capabilities() has asked."""
        return self._picture_sides.get(model_id, 0)

    def template(self, model_id: str) -> str:
        """The model's prompt template (Go template syntax), as Ollama gave
        it. Known once capabilities() has asked about the model."""
        return self._templates.get(model_id, "")

    @property
    def keep_alive(self) -> str:
        return self._engine.keep_alive

    @Property("QVariantList", notify=chatModelsChanged)
    def chatModels(self):
        """The models downloaded, for the menu in the message box, as
        {modelId, name, canChat, code, vision}: chat models, then those
        for code, then those that can't chat."""
        return self._picker

    def _pick(self, chosen: str, recommended: str, purpose: str) -> str:
        """The model to use: the one chosen, while it is downloaded; or else
        the one recommended for this Mac, if it is downloaded; or else the
        biggest of this purpose that fits, or of any that chats; "" if
        none can chat."""
        usable = [model["modelId"] for model in self._picker if model["canChat"]]
        if chosen in usable:
            return chosen
        if recommended in usable:
            return recommended
        own = [model["modelId"] for model in self._picker if model["purpose"] == purpose]
        for group in (own, usable):
            fitting = [id_ for id_ in group if fit(self._found.get(id_, 0), self._memory) == "fits"]
            if fitting or group:
                return fitting[-1] if fitting else group[0]  # smallest first
        return ""

    @Property(str, notify=currentModelChanged)
    def currentModel(self):
        """The model chats use."""
        return self._pick(self._current, self._recommended_chat, "chat")

    @Property(str, notify=currentModelChanged)
    def currentModelName(self):
        return self._name(self.currentModel) if self.currentModel else ""

    @Property(bool, notify=currentModelChanged)
    def currentModelSeesImages(self):
        return bool(self.currentModel) and self.sees_images(self.currentModel)

    @Property(str, notify=currentModelChanged)
    def codeModel(self):
        """The model Code mode uses: one made for code, unless the user
        chose another, or has none."""
        return self._pick(self._current_code, self._recommended_code, "code")

    @Property(str, notify=currentModelChanged)
    def codeModelName(self):
        return self._name(self.codeModel) if self.codeModel else ""

    @Property(bool, notify=currentModelChanged)
    def codeModelSeesImages(self):
        return bool(self.codeModel) and self.sees_images(self.codeModel)

    @Slot(str, result=str)
    def nameOf(self, model_id: str) -> str:
        """A model's name as people read it."""
        return self._name(model_id) if model_id else ""

    def for_pictures(self, model_id: str) -> bool:
        """Whether the model is made only to read pictures (Moondream,
        Granite Vision)."""
        return model_id.lower().startswith(PICTURE_MODELS)

    @Slot(str)
    def choose(self, model_id: str) -> None:
        """The model for chats."""
        if model_id != self._current:
            before = self.currentModel
            self._current = model_id
            QSettings().setValue(SETTINGS_KEY, model_id)
            if self.currentModel != before:
                self.currentModelChanged.emit()

    @Slot(str)
    def chooseCode(self, model_id: str) -> None:
        """The model for Code mode."""
        if model_id != self._current_code:
            before = self.codeModel
            self._current_code = model_id
            QSettings().setValue(CODE_SETTINGS_KEY, model_id)
            if self.codeModel != before:
                self.currentModelChanged.emit()

    @Slot()
    def rescan(self) -> None:
        """Reads Ollama's folder again, for models downloaded or deleted
        some other way."""
        self._refresh(rescan=True)

    @Slot(str)
    def download(self, model_id: str) -> None:
        if model_id in self._tasks or self._installed(model_id) or self._entry(model_id) is None:
            return
        if not self._room_for(model_id):
            log(f"not enough free disk space to download {model_id}")
            self._states[model_id] = "noSpace"  # the list says so, with Try Again
            self._refresh()
            return
        self._states[model_id] = "downloading"
        self._progress[model_id] = 0.0
        self._refresh()
        self._tasks[model_id] = asyncio.ensure_future(self._download(model_id))

    def _room_for(self, model_id: str) -> bool:
        """Whether the disk has room for the model, with SPARE_SPACE left."""
        size = self._entry(model_id)[3] * (VOICE_SPACE_FACTOR if self._is_voice(model_id) else 1)
        folder = self._voice_folder if self._is_voice(model_id) else self._folder
        while not folder.exists() and folder != folder.parent:
            folder = folder.parent  # not made yet: the disk it will be on
        try:
            return shutil.disk_usage(folder).free >= size + SPARE_SPACE
        except OSError:
            return True  # can't tell: let the download say

    @Slot(str)
    def cancel(self, model_id: str) -> None:
        task = self._tasks.get(model_id)
        if task is not None:
            task.cancel()

    @Slot(str)
    def remove(self, model_id: str) -> None:
        if model_id in self._tasks or not self._installed(model_id):
            return
        self._tasks[model_id] = asyncio.ensure_future(self._remove(model_id))

    def stop(self) -> None:
        """When LEVAx quits: stops downloading and stops the engine."""
        for task in self._tasks.values():
            task.cancel()
        self._engine.stop()

    def sees_images(self, model_id: str) -> bool:
        """Whether the model can read pictures: as Ollama said, once asked
        (capabilities), else as the catalog says."""
        if model_id in self._capabilities:
            return "vision" in self._capabilities[model_id]
        entry = next((entry for entry in CATALOG if entry[0] == model_id), None)
        return entry[4] if entry is not None else guess_vision(model_id)

    async def capabilities(self, model_id: str) -> set[str]:
        """What the model can do, as Ollama says: completion, vision,
        thinking, tools, embedding… Asked once per model; empty if Ollama
        couldn't say."""
        if model_id not in self._capabilities:
            try:
                address = await self.engine_address()
                async with httpx.AsyncClient(timeout=30) as http:
                    response = await http.post(f"{address}/api/show", json={"model": model_id})
                shown = response.json() if response.status_code == 200 else {}
                found = set(shown.get("capabilities") or [])
                info = shown.get("model_info") or {}
                length = info.get(f"{info.get('general.architecture')}.context_length")
                if isinstance(length, int) and length > 0:
                    self._contexts[model_id] = length
                if isinstance(shown.get("template"), str):
                    self._templates[model_id] = shown["template"]
                projector = shown.get("projector_info") or {}
                tile = projector.get("clip.vision.image_size")
                if projector.get("clip.vision.image_grid_pinpoints") and isinstance(tile, int) and tile > 0:
                    self._picture_sides[model_id] = tile
            except (httpx.HTTPError, ValueError, ModelError) as error:
                log(f"couldn't ask what {model_id} can do: {error!r}")
                return set()
            if not found:
                return set()
            vision_before = self.sees_images(model_id)
            self._capabilities[model_id] = found
            if self.sees_images(model_id) != vision_before:
                self._refresh()
                if model_id in (self.currentModel, self.codeModel):
                    self.currentModelChanged.emit()  # for currentModelSeesImages
        return self._capabilities[model_id]

    # --- the work ---

    def _entry(self, model_id):
        return next((entry for entry in CATALOG + VOICE_CATALOG if entry[0] == model_id), None)

    def _name(self, model_id: str) -> str:
        entry = self._entry(model_id)
        if entry is not None:
            return entry[1]
        return model_id.removesuffix(":latest")

    def _purpose(self, model_id: str) -> str:
        """"chat", "code" or "search" (it can't chat): as the catalog says,
        or as the name suggests; once Ollama said, whether it can chat."""
        entry = self._entry(model_id)
        purpose = entry[2] if entry is not None else guess_purpose(model_id)
        caps = self._capabilities.get(model_id)
        if caps and "embedding" in caps and "completion" not in caps:
            return "search"
        if caps and purpose == "search":
            return "chat"  # it can chat after all
        return purpose

    @staticmethod
    def _is_voice(model_id: str) -> bool:
        return any(entry[0] == model_id for entry in VOICE_CATALOG)

    def _installed(self, model_id: str) -> bool:
        if self._is_voice(model_id):
            return (self._voice_folder / model_id / DONE_FILE).is_file() and (
                self._entry(model_id)[2] != "listen" or self.vad_path().is_file())
        return model_id in self._found

    def _item(self, model_id: str, size: int, recommended: set[str]) -> dict:
        status = "installed" if self._installed(model_id) else self._states.get(model_id, "absent")
        key, maker = family(model_id)
        return {"modelId": model_id, "name": self._name(model_id), "purpose": self._purpose(model_id),
                "size": float(size), "fit": fit(size, self._memory), "recommended": model_id in recommended,
                "status": status, "progress": self._progress.get(model_id, 0.0),
                "vision": self.sees_images(model_id), "family": key, "maker": maker}

    def _refresh(self, rescan: bool = False) -> None:
        if rescan:
            self._found = scan_manifests(self._folder)
        fits = {id_: fit(size, self._memory) for id_, _, _, size, _ in CATALOG}
        sizes = {id_: size for id_, _, _, size, _ in CATALOG}
        # A chat model that leaves room for other apps: one that only just
        # fits answers slowly and slows the whole Mac down
        chat = next((id_ for id_ in RECOMMENDED_CHAT if comfortable(sizes[id_], self._memory)), "")
        self._recommended_chat = chat
        self._recommended_code = next((id_ for id_ in RECOMMENDED_CODE
                                       if comfortable(sizes[id_], self._memory)), "")
        recommended = {chat, self._recommended_code}
        if comfortable(sizes[RECOMMENDED_PICTURES], self._memory):
            recommended.add(RECOMMENDED_PICTURES)
        if chat and not self.sees_images(chat):
            recommended.add(next((id_ for id_ in RECOMMENDED_VISION if fits[id_] == "fits"), ""))

        downloaded = [self._item(id_, self._found.get(id_) or sizes.get(id_, 0), recommended)
                      for id_ in self._found]
        # Chat models, then those for code, then the rest; smallest first, as in the catalog
        order = {purpose: index for index, purpose in enumerate(PURPOSES)}
        downloaded.sort(key=lambda item: (order.get(item["purpose"], len(order)), item["size"],
                                          item["name"].lower()))
        available = [self._item(id_, size, recommended) for id_, _, _, size, _ in CATALOG
                     if id_ not in self._found]
        available.sort(key=lambda item: order.get(item["purpose"], len(order)))  # stable: by size within

        before = (self.currentModel, self.codeModel)
        voices_before = self.installedVoiceModels
        self._downloaded_model.set_items(downloaded)
        self._available_model.set_items(available)
        self._voice_model.set_items([{
            "modelId": id_, "name": name, "purpose": purpose, "size": float(size), "fit": "fits",
            "recommended": id_ in ("supertonic", "parakeet"),
            "status": "installed" if self._installed(id_) else self._states.get(id_, "absent"),
            "progress": self._progress.get(id_, 0.0), "vision": False,
            "family": family(id_)[0], "maker": family(id_)[1],
        } for id_, name, purpose, size, _ in VOICE_CATALOG])
        if self.installedVoiceModels != voices_before:
            self.voiceModelsChanged.emit()
        picker = [{"modelId": item["modelId"], "name": item["name"], "purpose": item["purpose"],
                   "canChat": item["purpose"] in ("chat", "code"), "code": item["purpose"] == "code",
                   "vision": item["vision"]} for item in downloaded]
        if picker != self._picker:
            self._picker = picker
            self.chatModelsChanged.emit()
        if (self.currentModel, self.codeModel) != before:
            self.currentModelChanged.emit()

    async def _download(self, model_id: str) -> None:
        size = self._entry(model_id)[3]
        received: dict[str, int] = {}
        last_shown = 0.0
        try:
            if self._is_voice(model_id):
                await self._download_voice(model_id)
                return
            await self._engine.start()
            # A big model takes as long as it takes, but a download that
            # stopped moving has failed
            timeout = httpx.Timeout(PULL_PATIENCE, connect=10)
            async with httpx.AsyncClient(timeout=timeout) as http:
                async with http.stream("POST", f"{self._engine.address}/api/pull",
                                       json={"model": model_id, "stream": True}) as response:
                    if response.status_code != 200:
                        raise ModelError(f"Ollama answered HTTP {response.status_code}")
                    async for line in response.aiter_lines():
                        if not line.strip():
                            continue
                        news = json.loads(line)
                        if news.get("error"):
                            raise ModelError(news["error"])
                        if news.get("digest") and news.get("completed") is not None:
                            received[news["digest"]] = int(news["completed"])
                        if time.monotonic() - last_shown > 0.25:
                            last_shown = time.monotonic()
                            self._progress[model_id] = min(1.0, sum(received.values()) / size)
                            self._refresh()
            self._found = scan_manifests(self._folder)
            if not self._installed(model_id):
                raise ModelError("Ollama finished, but the model isn't there")
            if not self._current and self._purpose(model_id) == "chat":
                self.choose(model_id)  # the first chat model: use it
            if not self._current_code and self._purpose(model_id) == "code":
                self.chooseCode(model_id)  # the first model for code: Code mode uses it
        except asyncio.CancelledError:
            log(f"stopped downloading {model_id}")
        except Exception as error:  # whatever it was, the download didn't work
            log(f"couldn't download {model_id}: {error!r}")
            full = isinstance(error, OSError) and error.errno == 28 or "no space left" in str(error).lower()
            self._states[model_id] = "noSpace" if full else "failed"  # the list says so, with Try Again
        else:
            self._states.pop(model_id, None)
        finally:
            if self._states.get(model_id) == "downloading":
                self._states.pop(model_id)
            self._progress.pop(model_id, None)
            self._tasks.pop(model_id, None)
            self._refresh(rescan=True)

    async def _download_voice(self, model_id: str) -> None:
        """Downloads a voice model's archive and unpacks it into its folder;
        for a listening model, also the file that finds speech. Errors go
        to _download."""
        _, _, purpose, size, url = self._entry(model_id)
        self._voice_folder.mkdir(parents=True, exist_ok=True)
        timeout = httpx.Timeout(VOICE_PATIENCE, connect=10)  # a download that stopped moving has failed
        async with httpx.AsyncClient(timeout=timeout, follow_redirects=True) as http:
            if purpose == "listen" and not self.vad_path().is_file():
                response = await http.get(VAD_URL)
                if response.status_code != 200:
                    raise ModelError(f"{VAD_URL} answered HTTP {response.status_code}")
                partial = self.vad_path().with_name(VAD_FILE + ".part")
                partial.write_bytes(response.content)
                partial.replace(self.vad_path())
            archive = self._voice_folder / f"{model_id}.tar.bz2.part"
            received = 0
            last_shown = 0.0
            async with http.stream("GET", url) as response:
                if response.status_code != 200:
                    raise ModelError(f"{url} answered HTTP {response.status_code}")
                with open(archive, "wb") as file:
                    async for chunk in response.aiter_bytes(1 << 20):
                        file.write(chunk)
                        received += len(chunk)
                        if time.monotonic() - last_shown > 0.25:
                            last_shown = time.monotonic()
                            self._progress[model_id] = min(0.99, received / size)
                            self._refresh()
        try:
            await asyncio.to_thread(self._unpack, archive, self._voice_folder / model_id)
        finally:
            archive.unlink(missing_ok=True)

    @staticmethod
    def _unpack(archive: Path, target: Path) -> None:
        """Unpacks the archive's one folder as target."""
        work = target.with_name(target.name + ".unpacking")
        shutil.rmtree(work, ignore_errors=True)
        work.mkdir(parents=True)
        with tarfile.open(archive, "r:bz2") as tar:
            tar.extractall(work, filter="data")
        inner = [path for path in work.iterdir() if path.is_dir()]
        source = inner[0] if len(inner) == 1 else work
        shutil.rmtree(target, ignore_errors=True)
        source.rename(target)
        shutil.rmtree(work, ignore_errors=True)
        (target / DONE_FILE).write_text("")

    async def _remove(self, model_id: str) -> None:
        if self._is_voice(model_id):
            try:
                await asyncio.to_thread(shutil.rmtree, self._voice_folder / model_id, True)
            finally:
                self._tasks.pop(model_id, None)
                self._states.pop(model_id, None)
                self._refresh()
            return
        try:
            await self._engine.start()
            async with httpx.AsyncClient(timeout=30) as http:
                response = await http.request("DELETE", f"{self._engine.address}/api/delete",
                                              json={"model": model_id})
            if response.status_code != 200:
                raise ModelError(f"Ollama answered HTTP {response.status_code}: {response.text[:200]}")
        except Exception as error:  # whatever it was, the model is still there
            log(f"couldn't delete {model_id}: {error!r}")
        finally:
            self._tasks.pop(model_id, None)
            self._states.pop(model_id, None)
            self._capabilities.pop(model_id, None)
            self._contexts.pop(model_id, None)
            self._templates.pop(model_id, None)
            self._refresh(rescan=True)
