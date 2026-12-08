"""Speaking and listening, on this Mac and without the internet: the Text to
Speech and Speech to Text plugins.

LEVAx speaks with Supertonic 3, in the voice chosen in Settings > My LEVAx,
in 31 languages, and listens with Parakeet or Whisper; sherpa-onnx runs
both. Silero finds where
speech starts and stops, so that in voice mode each thing the user says is
written down when they pause. The models download from the Plugins page
(see levax/models.py), where each plugin can also be turned off.

Sound goes in and out through Qt Multimedia. Models load and run on worker
threads, one for speaking and one for listening, so the interface keeps
moving; everything else happens on the main thread.
"""

import asyncio
import math
import re
import sys
import time
from concurrent.futures import ThreadPoolExecutor

import numpy as np
import sherpa_onnx
from PySide6.QtCore import Property, QObject, QSettings, QTimer, Signal, Slot
from PySide6.QtMultimedia import QAudio, QAudioFormat, QAudioSink, QAudioSource, QMediaDevices

from levax.models import ModelManager

# Supertonic's voices, in the order of its voices file: five women's, then
# five men's
VOICES = ["F1", "F2", "F3", "F4", "F5", "M1", "M2", "M3", "M4", "M5"]
DEFAULT_VOICE = "F1"
# The languages Supertonic 3 reads
SPEAK_LANGUAGES = {"en", "ko", "ja", "ar", "bg", "cs", "da", "de", "el", "es", "et", "fi", "fr", "hi", "hr",
                   "hu", "id", "it", "lt", "lv", "nl", "pl", "pt", "ro", "ru", "sk", "sl", "sv", "tr", "uk",
                   "vi"}
NON_LATIN = {"ko", "ja", "ar", "hi", "el", "ru", "uk", "bg"}
# Parakeet's languages; for others, Whisper listens better
PARAKEET_LANGUAGES = {"bg", "hr", "cs", "da", "nl", "en", "et", "fi", "fr", "de", "el", "hu", "it", "lv",
                      "lt", "mt", "pl", "pt", "ro", "sk", "sl", "es", "sv", "ru", "uk"}

VOICE_KEY = "voice/supertonic"
SPEAK_KEY = "plugins/speak"    # the Text to Speech plugin is on
LISTEN_KEY = "plugins/listen"  # the Speech to Text plugin is on

LISTEN_RATE = 16_000  # what the listening models take
LEVEL_STEP = 0.02     # seconds per level reading of the voice LEVAx speaks
QUIET_DB, LOUD_DB = -48.0, -16.0  # level 0 (a quiet room) and level 1
SILENT_SECONDS = 3.0  # nothing but zeros this long: the microphone isn't allowed
# No sound at all from the microphone this long, not even silence: it was
# unplugged or switched off (AirPods put away), so LEVAx listens through the
# one the Mac uses now. Bluetooth microphones take a few seconds to start.
NO_SOUND_SECONDS = 6.0
# The speakers play none of what they were given this long: they were
# unplugged, and the rest goes to the ones the Mac uses now
STALLED_SECONDS = 3.0
# Talking over LEVAx (voice mode) stops it. The microphone also hears LEVAx's
# own voice from the speakers, so what it hears is written down and compared
# with what LEVAx is saying: only other words count.
BARGE_IN_AFTER = 0.5  # seconds of voice heard before the first check
BARGE_IN_GAP = 0.7    # more seconds of voice before checking again
KEEP_HEARD = 3.0      # seconds of sound kept while LEVAx speaks
ECHO_SHARE = 0.5      # this share of the words heard is LEVAx's own: its echo


def log(text: str) -> None:
    print(f"LEVAx: {text}", file=sys.stderr)


def for_speech(text: str) -> str:
    """Text without what shouldn't be read aloud: code, Markdown marks,
    web addresses."""
    text = re.sub(r"```.*?(```|$)", " ", text, flags=re.S)
    text = re.sub(r"`([^`]*)`", r"\1", text)
    text = re.sub(r"!?\[([^\]]*)\]\([^)]*\)", r"\1", text)
    text = re.sub(r"https?://\S+", " ", text)
    text = re.sub(r"^\s{0,3}(#{1,6}|[-*+>]|\d+[.)])\s+", "", text, flags=re.M)
    text = re.sub(r"(\*\*|__|\*|_|~~)(?=\S)(.+?)(?<=\S)\1", r"\2", text)
    text = re.sub(r"[|#*]", " ", text)
    return " ".join(text.split())


# A sentence ends at . ! ? … (and their CJK forms) before a space, or at a
# blank line
SENTENCE_END = re.compile(r"(?<=[.!?…])[\"')\]]*\s+|(?<=[。！？])|\n\s*\n")


def reading_language(text: str, language: str) -> str:
    """The language to read text in: the one its letters show, or else
    the interface's language, if Supertonic reads it, or else English."""
    if re.search(r"[\uac00-\ud7af\u1100-\u11ff]", text):
        return "ko"
    if re.search(r"[\u3040-\u30ff\u4e00-\u9fff]", text):
        return "ja"
    if re.search(r"[\u0600-\u06ff]", text):
        return "ar"
    if re.search(r"[\u0900-\u097f]", text):
        return "hi"
    if re.search(r"[\u0370-\u03ff]", text):
        return "el"
    if re.search(r"[\u0400-\u04ff]", text):
        if re.search(r"[іїєґІЇЄҐ]", text):
            return "uk"
        return language if language in ("ru", "uk", "bg") else "ru"
    if language in SPEAK_LANGUAGES and language not in NON_LATIN:
        return language
    return "en"


def words_of(text: str) -> list[str]:
    return re.findall(r"\w+", text.lower())


def is_echo(heard: str, said: str) -> bool:
    """Whether heard, written down from the microphone while LEVAx spoke,
    is only LEVAx's own voice: mostly words it was saying, or no words."""
    heard_words = words_of(heard)
    if not heard_words:
        return True
    said_words = set(words_of(said))
    own = sum(1 for word in heard_words if word in said_words)
    return own / len(heard_words) >= ECHO_SHARE


def level_of(samples: np.ndarray) -> float:
    """How loud: 0 (quiet) to 1 (loud)."""
    if samples.size == 0:
        return 0.0
    rms = float(np.sqrt(np.mean(np.square(samples, dtype=np.float64))))
    decibels = 20 * math.log10(rms + 1e-9)
    return min(1.0, max(0.0, (decibels - QUIET_DB) / (LOUD_DB - QUIET_DB)))


def to_float(data: bytes, audio_format: QAudioFormat) -> np.ndarray:
    """Samples as floats from -1 to 1, the channels mixed into one."""
    kind = audio_format.sampleFormat()
    if kind == QAudioFormat.SampleFormat.Float:
        samples = np.frombuffer(data, np.float32)
    elif kind == QAudioFormat.SampleFormat.Int16:
        samples = np.frombuffer(data, np.int16).astype(np.float32) / 32768
    elif kind == QAudioFormat.SampleFormat.Int32:
        samples = np.frombuffer(data, np.int32).astype(np.float32) / 2147483648
    elif kind == QAudioFormat.SampleFormat.UInt8:
        samples = (np.frombuffer(data, np.uint8).astype(np.float32) - 128) / 128
    else:
        return np.zeros(0, np.float32)
    channels = max(1, audio_format.channelCount())
    if channels > 1:
        samples = samples[: samples.size - samples.size % channels].reshape(-1, channels).mean(axis=1)
    return samples.astype(np.float32, copy=False)


def from_float(samples: np.ndarray, audio_format: QAudioFormat) -> bytes:
    """Mono samples from -1 to 1 as audio_format wants them."""
    samples = np.clip(samples, -1, 1)
    channels = max(1, audio_format.channelCount())
    if channels > 1:
        samples = np.repeat(samples, channels)
    kind = audio_format.sampleFormat()
    if kind == QAudioFormat.SampleFormat.Int16:
        return (samples * 32767).astype(np.int16).tobytes()
    if kind == QAudioFormat.SampleFormat.Int32:
        return (samples * 2147483647).astype(np.int32).tobytes()
    if kind == QAudioFormat.SampleFormat.UInt8:
        return (samples * 127 + 128).astype(np.uint8).tobytes()
    return samples.astype(np.float32).tobytes()


def resample(samples: np.ndarray, rate: int, new_rate: int) -> np.ndarray:
    if rate == new_rate or samples.size == 0:
        return samples
    if rate > new_rate and rate % new_rate == 0:  # such as 48 kHz to 16 kHz: average each few
        step = rate // new_rate
        return samples[: samples.size - samples.size % step].reshape(-1, step).mean(axis=1)
    count = max(1, round(samples.size * new_rate / rate))
    return np.interp(np.linspace(0, samples.size - 1, count), np.arange(samples.size), samples).astype(np.float32)


class Speech(QObject):
    """For the interface: says text aloud, and writes down what the user
    says, either once (dictation, into the message box) or each time they
    pause (voice mode). level, 0 to 1, follows the voice being heard: the
    user's while listening, LEVAx's while speaking."""

    changed = Signal()
    levelChanged = Signal()
    heard = Signal(str)       # voice mode: what the user said, at each pause
    dictated = Signal(str)    # dictation: what the user said, when it stopped
    finishedSpeaking = Signal()
    interrupted = Signal()    # voice mode: the user started talking over LEVAx

    def __init__(self, models: ModelManager, parent=None):
        super().__init__(parent)
        self._models = models
        models.voiceModelsChanged.connect(self._models_changed)
        settings = QSettings()
        self._voice = settings.value(VOICE_KEY, DEFAULT_VOICE, str)
        if self._voice not in VOICES:
            self._voice = DEFAULT_VOICE
        self._speak_on = settings.value(SPEAK_KEY, True, bool)
        self._listen_on = settings.value(LISTEN_KEY, True, bool)
        self._language = "en"
        self._problem = ""
        self._level = 0.0

        # Speaking
        self._mouth = ThreadPoolExecutor(1, thread_name_prefix="speak")
        self._tts = None
        self._sentences: list[str] = []  # waiting to be said
        self._partial = ""               # the start of a sentence still being written
        self._generating = False
        self._round = 0                  # each stop starts a new round; older work is dropped
        self._sink: QAudioSink | None = None
        self._sink_device = None
        self._sink_format: QAudioFormat | None = None
        self._unplayed = bytearray()
        self._levels: list[float] = []   # of the sound queued, every LEVEL_STEP seconds
        self._ticker = QTimer(self)
        self._ticker.setInterval(20)
        self._ticker.timeout.connect(self._tick)
        self._speaking = False
        self._sink_id = None             # the speakers' id
        self._played = -1                # how much the speakers had played at the last look (µs)
        self._played_at = 0.0            # when that changed (time.monotonic())

        # Listening
        self._ear = ThreadPoolExecutor(1, thread_name_prefix="listen")
        self._recognizer = None
        self._recognizer_id = ""
        self._source: QAudioSource | None = None
        self._source_device = None
        self._source_format: QAudioFormat | None = None
        self._mode = ""                  # "", "conversation" or "dictation"
        self._paused = False
        self._recorded: list[np.ndarray] = []
        self._vad = None
        self._window = np.zeros(0, np.float32)
        self._hearing_voice = False
        self._transcribing = 0
        self._silent_for = 0.0
        self._heard_sound = False
        self._source_id = None           # the microphone's id
        self._heard_at = 0.0             # when sound last came from it (time.monotonic())
        self._microphone_watch = QTimer(self)
        self._microphone_watch.setInterval(1000)
        self._microphone_watch.timeout.connect(self._watch_microphone)

        # Microphones and speakers coming and going, or others chosen in
        # System Settings > Sound: LEVAx follows the Mac's choice
        self._devices = QMediaDevices(self)
        self._devices.audioInputsChanged.connect(self._inputs_changed)
        self._devices.audioOutputsChanged.connect(self._outputs_changed)

        # Hearing the user talk over LEVAx
        self._said: list[str] = []       # sentences LEVAx is saying, this round
        self._barge_vad = None
        self._barge_window = np.zeros(0, np.float32)
        self._heard_lately = np.zeros(0, np.float32)
        self._voice_for = 0.0            # seconds of voice heard without a pause
        self._checked_at = 0.0           # _voice_for at the last check
        self._checking = False

    # --- for QML ---

    @Property(bool, notify=changed)
    def speakInstalled(self):
        return "supertonic" in self._models.installedVoiceModels

    @Property(bool, notify=changed)
    def listenInstalled(self):
        return self._listen_model() != ""

    @Property(bool, notify=changed)
    def speakOn(self):
        return self._speak_on

    @Property(bool, notify=changed)
    def listenOn(self):
        return self._listen_on

    @Property(bool, notify=changed)
    def canSpeak(self):
        """The Text to Speech plugin is on and its model downloaded."""
        return self._speak_on and self.speakInstalled

    @Property(bool, notify=changed)
    def canListen(self):
        """The Speech to Text plugin is on and a model downloaded."""
        return self._listen_on and self.listenInstalled

    @Property(bool, notify=changed)
    def speaking(self):
        return self._speaking

    @Property(bool, notify=changed)
    def listening(self):
        return self._mode != "" and not self._paused

    @Property(str, notify=changed)
    def listenMode(self):
        return self._mode

    @Property(bool, notify=changed)
    def hearingVoice(self):
        """Voice mode: the user is talking right now."""
        return self._hearing_voice

    @Property(bool, notify=changed)
    def transcribing(self):
        return self._transcribing > 0

    @Property(str, notify=changed)
    def problem(self):
        """"microphone" when LEVAx can't hear anything: macOS doesn't let it
        use the microphone; "noMicrophone" when there is none."""
        return self._problem

    @Property(float, notify=levelChanged)
    def level(self):
        return self._level

    @Property(str, notify=changed)
    def voice(self):
        return self._voice

    @Property("QVariantList", constant=True)
    def voices(self):
        """Each voice: its id, gender ("f" or "m") and number."""
        return [{"voiceId": voice, "gender": voice[0].lower(), "number": int(voice[1:])} for voice in VOICES]

    def _get_language(self):
        return self._language

    def _set_language(self, code):
        code = (code or "en").split("-")[0].split("_")[0].lower()
        if code != self._language:
            self._language = code
            self.changed.emit()

    # The interface's language: the listening model that suits it is used
    language = Property(str, _get_language, _set_language, notify=changed)

    @Slot(str)
    def setVoice(self, voice: str) -> None:
        if voice in VOICES and voice != self._voice:
            self._voice = voice
            QSettings().setValue(VOICE_KEY, voice)
            self.changed.emit()

    @Slot(bool)
    def setSpeakOn(self, on: bool) -> None:
        if on != self._speak_on:
            self._speak_on = on
            QSettings().setValue(SPEAK_KEY, on)
            if not on:
                self.stopSpeaking()
            self.changed.emit()

    @Slot(bool)
    def setListenOn(self, on: bool) -> None:
        if on != self._listen_on:
            self._listen_on = on
            QSettings().setValue(LISTEN_KEY, on)
            if not on:
                self.stopListening()
            self.changed.emit()

    @Slot()
    def prepare(self) -> None:
        """Loads the models ahead, so that voice mode answers at once."""
        if self.canSpeak:
            self._mouth.submit(self._load_tts)
        if self.canListen:
            self._ear.submit(self._load_recognizer, self._listen_model())

    # Speaking

    @Slot(str)
    def speak(self, text: str) -> None:
        """Says text, after stopping anything being said."""
        self.stopSpeaking()
        self.feed(text)
        self.finish()

    @Slot(str)
    def feed(self, text: str) -> None:
        """More of a text being written, such as a reply: each sentence is
        said as soon as it is complete."""
        if not self.canSpeak:
            return
        self._partial += text
        pieces = SENTENCE_END.split(self._partial)
        self._partial = pieces.pop()
        self._queue([piece for piece in pieces if piece])

    @Slot()
    def finish(self) -> None:
        """The text is complete: says what is left of it."""
        rest, self._partial = self._partial, ""
        self._queue([rest])
        self._check_done()

    @Slot(str)
    def preview(self, text: str) -> None:
        """Says text, a sample, in the chosen voice."""
        self.speak(text)

    @Slot()
    def stopSpeaking(self) -> None:
        self._round += 1
        self._sentences.clear()
        self._partial = ""
        self._generating = False
        self._unplayed.clear()
        self._levels.clear()
        self._ticker.stop()
        if self._sink is not None:
            self._sink.stop()
            self._sink = None
            self._sink_device = None
        self._set_speaking(False)
        self._set_level(0.0)

    def _queue(self, sentences: list[str]) -> None:
        for sentence in sentences:
            text = for_speech(sentence)
            if re.search(r"\w", text):
                self._sentences.append(text)
                self._said = (self._said + [text])[-6:]
        if self._sentences:
            self._set_speaking(True)
            if not self._generating:
                self._say_next()

    def _say_next(self) -> None:
        if not self._sentences:
            self._generating = False
            self._check_done()
            return
        self._generating = True
        asyncio.ensure_future(self._generate(self._sentences.pop(0), self._round))

    async def _generate(self, text: str, round_: int) -> None:
        voice = self._voice
        try:
            samples, rate = await asyncio.get_running_loop().run_in_executor(
                self._mouth, self._synthesize, text, voice)
        except Exception as error:  # whatever it was, this sentence isn't said
            log(f"couldn't say {text[:40]!r}: {error!r}")
            samples, rate = np.zeros(0, np.float32), 24_000
        if round_ != self._round:
            return  # stopped meanwhile
        self._play(samples, rate)
        self._say_next()

    def _load_tts(self):
        if self._tts is None:
            folder = self._models.voice_model_path("supertonic")
            supertonic = sherpa_onnx.OfflineTtsSupertonicModelConfig(
                duration_predictor=str(folder / "duration_predictor.int8.onnx"),
                text_encoder=str(folder / "text_encoder.int8.onnx"),
                vector_estimator=str(folder / "vector_estimator.int8.onnx"),
                vocoder=str(folder / "vocoder.int8.onnx"), tts_json=str(folder / "tts.json"),
                unicode_indexer=str(folder / "unicode_indexer.bin"), voice_style=str(folder / "voice.bin"))
            config = sherpa_onnx.OfflineTtsConfig(
                model=sherpa_onnx.OfflineTtsModelConfig(supertonic=supertonic, num_threads=4),
                max_num_sentences=1)
            self._tts = sherpa_onnx.OfflineTts(config)
        return self._tts

    def _synthesize(self, text: str, voice: str):
        """On the speaking thread: the sound of text, and its sample rate."""
        tts = self._load_tts()
        options = sherpa_onnx.GenerationConfig()
        options.sid = VOICES.index(voice)
        options.speed = 1.05
        options.num_steps = 5
        options.extra = {"lang": reading_language(text, self._language)}
        audio = tts.generate(text, options)
        return np.asarray(audio.samples, dtype=np.float32), audio.sample_rate

    def _play(self, samples: np.ndarray, rate: int) -> None:
        if samples.size == 0:
            return
        if self._sink is None:
            device = QMediaDevices.defaultAudioOutput()
            if device.isNull():
                log("there are no speakers to speak through")
                return
            self._sink_format = device.preferredFormat()
            self._sink = QAudioSink(device, self._sink_format, self)
            self._sink.setBufferSize(int(self._sink_format.bytesForDuration(200_000)))
            self._sink_device = self._sink.start()
            if self._sink_device is None:
                log("couldn't open the speakers")
                self._sink = None
                return
            self._sink_id = device.id()
            self._played = -1
            self._played_at = time.monotonic()
            self._levels.clear()
        out_rate = self._sink_format.sampleRate()
        samples = resample(samples, rate, out_rate)
        step = max(1, int(out_rate * LEVEL_STEP))
        self._levels += [level_of(samples[i:i + step]) for i in range(0, samples.size, step)]
        self._unplayed += from_float(samples, self._sink_format)
        self._ticker.start()
        self._tick()

    def _tick(self) -> None:
        """Every 20 ms while speaking: passes on more sound, follows the
        level, and notices the end."""
        if self._sink is None:
            return
        free = self._sink.bytesFree()
        if free > 0 and self._unplayed:
            frame = max(1, self._sink_format.bytesPerFrame())
            count = min(free, len(self._unplayed)) // frame * frame
            if count:
                written = self._sink_device.write(bytes(self._unplayed[:count]))
                if written > 0:
                    del self._unplayed[:written]
        processed = self._sink.processedUSecs()
        now = time.monotonic()
        if processed != self._played:
            self._played, self._played_at = processed, now
        elif ((self._unplayed or self._sink.state() == QAudio.State.ActiveState)
              and now - self._played_at > STALLED_SECONDS):
            # Sound waits, but none of it is played: the speakers are gone
            log("the speakers stopped playing; going on through the ones the Mac uses now")
            self._move_sound()
            return
        index = int(processed / 1e6 / LEVEL_STEP)
        self._set_level(self._levels[index] if index < len(self._levels) else 0.0)
        self._check_done()

    def _move_sound(self) -> None:
        """Plays what the speakers didn't take yet through the ones the Mac
        uses now: they were unplugged, or others were chosen. With none,
        LEVAx is done speaking, rather than waiting for ever."""
        rest = to_float(bytes(self._unplayed), self._sink_format) if self._unplayed else np.zeros(0, np.float32)
        rate = self._sink_format.sampleRate()
        self._ticker.stop()
        self._sink.stop()
        self._sink = None
        self._sink_device = None
        self._sink_id = None
        self._unplayed.clear()
        self._levels.clear()
        self._play(rest, rate)
        self._check_done()

    def _outputs_changed(self) -> None:
        """Speakers or headphones came or went, or others were chosen in
        System Settings: what LEVAx is saying goes on through the Mac's
        choice."""
        if self._sink is None:
            return
        device = QMediaDevices.defaultAudioOutput()
        if not device.isNull() and device.id() == self._sink_id:
            return
        log("the Mac's speakers changed")
        self._move_sound()

    def _check_done(self) -> None:
        if not self._speaking or self._generating or self._sentences or self._partial or self._unplayed:
            return
        if self._sink is not None and self._sink.state() == QAudio.State.ActiveState:
            return  # still playing what it has
        self._ticker.stop()
        if self._sink is not None:
            self._sink.stop()
            self._sink = None
            self._sink_device = None
        self._set_level(0.0)
        self._set_speaking(False)
        self.finishedSpeaking.emit()

    def _set_speaking(self, speaking: bool) -> None:
        if speaking != self._speaking:
            self._speaking = speaking
            if speaking:
                self._reset_barge_in()
            else:
                self._said = []
            self.changed.emit()

    # Listening

    @Slot(str)
    def startListening(self, mode: str) -> None:
        """mode: "dictation" (until stopListening, then writes it all down)
        or "conversation" (writes down each thing said, at each pause)."""
        if not self.canListen or mode not in ("dictation", "conversation"):
            return
        self.stopListening(transcribe=False)
        self._mode = mode
        self._paused = False
        self._recorded = []
        self._window = np.zeros(0, np.float32)
        self._problem = ""
        if mode == "conversation":
            self._vad = self._make_vad()
        self._ear.submit(self._load_recognizer, self._listen_model())
        self._open_microphone()
        self.changed.emit()

    def _open_microphone(self) -> None:
        """Starts hearing through the microphone the Mac uses. Without one,
        or if it won't open, says so in problem; LEVAx keeps looking, and
        listens once there is one (_watch_microphone)."""
        self._close_microphone()
        self._silent_for = 0.0
        self._heard_sound = False
        self._heard_at = time.monotonic()
        self._microphone_watch.start()
        device = QMediaDevices.defaultAudioInput()
        if device.isNull():
            if self._problem != "noMicrophone":
                log("there is no microphone")
            self._problem = "noMicrophone"
            return
        self._source_format = device.preferredFormat()
        self._source = QAudioSource(device, self._source_format, self)
        self._source_device = self._source.start()
        if self._source_device is None:
            log("couldn't open the microphone")
            self._source = None
            self._problem = "microphone"
            return
        self._source_id = device.id()
        if self._problem == "noMicrophone":
            self._problem = ""
        self._source_device.readyRead.connect(self._hear)

    def _close_microphone(self) -> None:
        if self._source is not None:
            self._source.stop()
            self._source = None
            self._source_device = None
        self._source_id = None

    def _watch_microphone(self) -> None:
        """Every second while listening: a microphone that has sent nothing
        for NO_SOUND_SECONDS, not even silence, was unplugged or switched
        off; LEVAx listens through the one the Mac uses now."""
        if not self._mode:
            self._microphone_watch.stop()
            return
        if time.monotonic() - self._heard_at < NO_SOUND_SECONDS:
            return
        if self._source is not None:
            log("the microphone sends nothing; listening through the one the Mac uses now")
        problem = self._problem
        self._open_microphone()
        if self._problem != problem:
            self.changed.emit()

    def _inputs_changed(self) -> None:
        """A microphone came or went, or another was chosen in System
        Settings: LEVAx listens through the Mac's choice."""
        if not self._mode:
            return
        device = QMediaDevices.defaultAudioInput()
        if self._source is not None and not device.isNull() and device.id() == self._source_id:
            return
        log("the Mac's microphone changed")
        self._open_microphone()
        if self._vad is not None:
            self._vad.reset()
        self._window = np.zeros(0, np.float32)
        self._hearing_voice = False
        self.changed.emit()

    @Slot()
    def stopListening(self, transcribe: bool = True) -> None:
        self._close_microphone()
        self._microphone_watch.stop()
        mode, self._mode = self._mode, ""
        if mode == "dictation" and transcribe and self._recorded:
            samples = np.concatenate(self._recorded)
            asyncio.ensure_future(self._transcribe(samples, self.dictated))
        self._recorded = []
        self._vad = None
        self._hearing_voice = False
        self._set_level(0.0)
        self.changed.emit()

    @Slot(bool)
    def pauseListening(self, paused: bool) -> None:
        """Voice mode: stops writing down while LEVAx thinks and speaks."""
        if paused == self._paused:
            return
        self._paused = paused
        if self._vad is not None:
            self._vad.reset()
        self._window = np.zeros(0, np.float32)
        self._hearing_voice = False
        if paused:
            self._set_level(0.0)
        self.changed.emit()

    def _listen_model(self) -> str:
        installed = [id_ for id_ in self._models.installedVoiceModels if id_ != "supertonic"]
        if "parakeet" in installed and (self._language in PARAKEET_LANGUAGES or "whisper-turbo" not in installed):
            return "parakeet"
        return "whisper-turbo" if "whisper-turbo" in installed else ""

    def _make_vad(self):
        silero = sherpa_onnx.SileroVadModelConfig(
            model=str(self._models.vad_path()), threshold=0.5, min_silence_duration=0.7,
            min_speech_duration=0.25, window_size=512, max_speech_duration=30)
        config = sherpa_onnx.VadModelConfig(silero_vad=silero, sample_rate=LISTEN_RATE, num_threads=1)
        return sherpa_onnx.VoiceActivityDetector(config, buffer_size_in_seconds=60)

    def _load_recognizer(self, model_id: str):
        if not model_id:
            return None
        if self._recognizer is not None and self._recognizer_id == model_id:
            return self._recognizer
        folder = self._models.voice_model_path(model_id)
        if model_id == "parakeet":
            self._recognizer = sherpa_onnx.OfflineRecognizer.from_transducer(
                encoder=str(folder / "encoder.int8.onnx"), decoder=str(folder / "decoder.int8.onnx"),
                joiner=str(folder / "joiner.int8.onnx"), tokens=str(folder / "tokens.txt"),
                num_threads=4, model_type="nemo_transducer")
        else:
            def find(pattern):
                found = sorted(folder.glob(pattern))
                return str(found[0]) if found else ""
            self._recognizer = sherpa_onnx.OfflineRecognizer.from_whisper(
                encoder=find("*encoder.int8.onnx") or find("*encoder.onnx"),
                decoder=find("*decoder.int8.onnx") or find("*decoder.onnx"),
                tokens=find("*tokens.txt"), language="", task="transcribe", num_threads=4)
        self._recognizer_id = model_id
        return self._recognizer

    def _hear(self) -> None:
        """New sound from the microphone."""
        if self._source_device is None:
            return
        data = bytes(self._source_device.readAll())
        if not data:
            return
        self._heard_at = time.monotonic()
        samples = to_float(data, self._source_format)
        rate = self._source_format.sampleRate()
        if not self._heard_sound:
            if np.any(samples):
                self._heard_sound = True
                if self._problem == "microphone":  # allowed now, or another microphone
                    self._problem = ""
                    self.changed.emit()
            else:
                self._silent_for += samples.size / max(1, rate)
                if self._silent_for > SILENT_SECONDS and self._problem != "microphone":
                    self._problem = "microphone"
                    self.changed.emit()
        if self._paused:
            if self._mode == "conversation" and self._speaking:
                self._hear_over(resample(samples, rate, LISTEN_RATE))
            return
        samples = resample(samples, rate, LISTEN_RATE)
        self._set_level(level_of(samples))
        if self._mode == "dictation":
            self._recorded.append(samples)
            return
        self._listen(samples)

    def _listen(self, samples: np.ndarray) -> None:
        """Voice mode: passes sound to the voice detector, and writes down
        each thing said once the user pauses."""
        if self._vad is None:
            return
        self._window = np.concatenate([self._window, samples])
        while self._window.size >= 512:
            self._vad.accept_waveform(self._window[:512])
            self._window = self._window[512:]
        hearing = self._vad.is_speech_detected()
        if hearing != self._hearing_voice:
            self._hearing_voice = hearing
            self.changed.emit()
        while not self._vad.empty():
            said = np.asarray(self._vad.front.samples, dtype=np.float32)
            self._vad.pop()
            if said.size > LISTEN_RATE * 0.3:
                asyncio.ensure_future(self._transcribe(said, self.heard))

    def _reset_barge_in(self) -> None:
        if self._barge_vad is not None:
            self._barge_vad.reset()
        self._barge_window = np.zeros(0, np.float32)
        self._heard_lately = np.zeros(0, np.float32)
        self._voice_for = 0.0
        self._checked_at = 0.0

    def _hear_over(self, samples: np.ndarray) -> None:
        """Voice mode, while LEVAx speaks: notices the user talking."""
        self._heard_lately = np.concatenate([self._heard_lately, samples])[-int(LISTEN_RATE * KEEP_HEARD):]
        if self._barge_vad is None:
            self._barge_vad = self._make_vad()
        self._barge_window = np.concatenate([self._barge_window, samples])
        while self._barge_window.size >= 512:
            self._barge_vad.accept_waveform(self._barge_window[:512])
            self._barge_window = self._barge_window[512:]
        while not self._barge_vad.empty():
            self._barge_vad.pop()  # only whether there is voice matters here
        if not self._barge_vad.is_speech_detected():
            self._voice_for = self._checked_at = 0.0
            return
        self._voice_for += samples.size / LISTEN_RATE
        due = BARGE_IN_AFTER if self._checked_at == 0 else self._checked_at + BARGE_IN_GAP
        if self._voice_for >= due and not self._checking:
            self._checked_at = self._voice_for
            clip = self._heard_lately[-int(LISTEN_RATE * min(KEEP_HEARD, self._voice_for + 0.3)):]
            asyncio.ensure_future(self._check_barge_in(clip, self._round))

    async def _check_barge_in(self, clip: np.ndarray, round_: int) -> None:
        self._checking = True
        try:
            heard = await asyncio.get_running_loop().run_in_executor(
                self._ear, self._recognize, clip, self._listen_model())
        except Exception as error:  # whatever it was, it counts as nothing heard
            log(f"couldn't check for talking over: {error!r}")
            heard = ""
        finally:
            self._checking = False
        heard = re.sub(r"\[[^\]]*\]|\([^)]*\)", "", heard).strip()
        if round_ != self._round or not self._speaking or not self._paused or self._mode != "conversation":
            return
        if is_echo(heard, " ".join(self._said)):
            return
        # The user is talking: stop, and listen from where their voice began
        start = self._heard_lately[-int(LISTEN_RATE * min(1.5, self._voice_for + 0.3)):]
        self.stopSpeaking()
        self.interrupted.emit()
        self._paused = False
        if self._vad is not None:
            self._vad.reset()
        self._window = np.zeros(0, np.float32)
        self._hearing_voice = False
        self._listen(start)
        self.changed.emit()

    async def _transcribe(self, samples: np.ndarray, done: Signal) -> None:
        self._transcribing += 1
        self.changed.emit()
        model_id = self._listen_model()
        try:
            text = await asyncio.get_running_loop().run_in_executor(self._ear, self._recognize, samples, model_id)
        except Exception as error:  # whatever it was, nothing was written down
            log(f"couldn't write down what was said: {error!r}")
            text = ""
        finally:
            self._transcribing -= 1
            self.changed.emit()
        text = re.sub(r"\[[^\]]*\]|\([^)]*\)", "", text).strip()  # Whisper's [BLANK_AUDIO] and such
        if text:
            done.emit(text)

    def _recognize(self, samples: np.ndarray, model_id: str) -> str:
        recognizer = self._load_recognizer(model_id)
        if recognizer is None:
            return ""
        stream = recognizer.create_stream()
        stream.accept_waveform(LISTEN_RATE, samples)
        recognizer.decode_stream(stream)
        return stream.result.text.strip()

    # Both

    def _set_level(self, level: float) -> None:
        if abs(level - self._level) > 0.005 or (level == 0 and self._level != 0):
            self._level = level
            self.levelChanged.emit()

    def _models_changed(self) -> None:
        if not self.canSpeak:
            self.stopSpeaking()
        if not self.canListen and self._mode:
            self.stopListening(transcribe=False)
        self.changed.emit()

    def stop(self) -> None:
        """When LEVAx quits."""
        self.stopSpeaking()
        self.stopListening(transcribe=False)
        self._mouth.shutdown(wait=False, cancel_futures=True)
        self._ear.shutdown(wait=False, cancel_futures=True)
