"""The language of the interface: 47 of the most spoken languages, with
English for any text a translation lacks.

QML marks each text with an id, qsTrId("new-chat"), and translations/<code>.json
gives the text for each id. check_translations.py checks the files.
"""

import json
import sys
from pathlib import Path

from PySide6.QtCore import (
    Property,
    QCoreApplication,
    QLocale,
    QObject,
    QSettings,
    Qt,
    QTranslator,
    Signal,
    Slot,
)

TRANSLATION_DIR = Path(__file__).resolve().parent / "translations"
# Not "general/language": INI files (the settings format on Linux) read a
# group named general back as General, so the choice would be lost
SETTINGS_KEY = "interface/language"

# Code, name in the language itself, name in English
LANGUAGES = [
    ("en", "English", "English"),
    ("zh_CN", "简体中文", "Chinese (Simplified)"),
    ("zh_TW", "繁體中文", "Chinese (Traditional)"),
    ("es", "Español", "Spanish"),
    ("hi", "हिन्दी", "Hindi"),
    ("bn", "বাংলা", "Bengali"),
    ("pt", "Português", "Portuguese"),
    ("ru", "Русский", "Russian"),
    ("ja", "日本語", "Japanese"),
    ("de", "Deutsch", "German"),
    ("fr", "Français", "French"),
    ("id", "Bahasa Indonesia", "Indonesian"),
    ("tr", "Türkçe", "Turkish"),
    ("ko", "한국어", "Korean"),
    ("vi", "Tiếng Việt", "Vietnamese"),
    ("it", "Italiano", "Italian"),
    ("pl", "Polski", "Polish"),
    ("uk", "Українська", "Ukrainian"),
    ("nl", "Nederlands", "Dutch"),
    ("th", "ไทย", "Thai"),
    ("ta", "தமிழ்", "Tamil"),
    ("te", "తెలుగు", "Telugu"),
    ("mr", "मराठी", "Marathi"),
    ("gu", "ગુજરાતી", "Gujarati"),
    ("kn", "ಕನ್ನಡ", "Kannada"),
    ("ml", "മലയാളം", "Malayalam"),
    ("pa", "ਪੰਜਾਬੀ", "Punjabi"),
    ("sw", "Kiswahili", "Swahili"),
    ("fil", "Filipino", "Filipino"),
    ("ms", "Bahasa Melayu", "Malay"),
    ("ro", "Română", "Romanian"),
    ("el", "Ελληνικά", "Greek"),
    ("cs", "Čeština", "Czech"),
    ("hu", "Magyar", "Hungarian"),
    ("sv", "Svenska", "Swedish"),
    ("he", "עברית", "Hebrew"),
    ("da", "Dansk", "Danish"),
    ("fi", "Suomi", "Finnish"),
    ("nb", "Norsk bokmål", "Norwegian Bokmål"),
    ("sk", "Slovenčina", "Slovak"),
    ("bg", "Български", "Bulgarian"),
    ("sr", "Српски", "Serbian"),
    ("hr", "Hrvatski", "Croatian"),
    ("ca", "Català", "Catalan"),
    ("lt", "Lietuvių", "Lithuanian"),
    ("sl", "Slovenščina", "Slovenian"),
    ("lv", "Latviešu", "Latvian"),
]
CODES = {code for code, _, _ in LANGUAGES}
RIGHT_TO_LEFT = {"he"}
RIGHT_TO_LEFT_MARK = "‏"
# Older or other codes for the same languages
ALIASES = {"no": "nb", "nn": "nb", "tl": "fil", "iw": "he", "in": "id"}


def system_language() -> str:
    """The first of the computer's preferred languages that LEVAx has."""
    for name in QLocale.system().uiLanguages():  # such as "en-US" or "zh-Hant-TW"
        parts = name.replace("_", "-").split("-")
        base = parts[0].lower()
        if base == "zh":
            traditional = any(part in ("Hant", "TW", "HK", "MO") for part in parts[1:])
            return "zh_TW" if traditional else "zh_CN"
        base = ALIASES.get(base, base)
        if base in CODES:
            return base
    return "en"


class JsonTranslator(QTranslator):
    """Translates text ids with a translations/<code>.json file."""

    def __init__(self, code: str, parent=None):
        super().__init__(parent)
        path = TRANSLATION_DIR / f"{code}.json"
        try:
            self._texts = json.loads(path.read_text(encoding="utf-8"))
        except (OSError, ValueError) as error:
            print(f"LEVAx: could not read the translation {path.name}: {error}", file=sys.stderr)
            self._texts = {}
        if code in RIGHT_TO_LEFT:
            # A text reads in the direction of its first letter, so one that
            # starts with LEVAx or a size ("12 kB of 40 kB") would read from
            # the left. The mark makes it start from the right.
            self._texts = {id_: RIGHT_TO_LEFT_MARK + text for id_, text in self._texts.items()}

    def translate(self, context, source_text, disambiguation=None, n=-1):
        # None lets the next translator try, ending with English
        return self._texts.get(source_text)

    def isEmpty(self):
        return not self._texts


class Language(QObject):
    """The language chosen in Settings, saved between launches. Until one is
    chosen, the computer's language if LEVAx has it, else English."""

    changed = Signal()

    def __init__(self, app: QCoreApplication, parent=None):
        super().__init__(parent)
        self._app = app
        self._engine = None
        self._translator = None
        # Installed first, so it is asked last: for any text the chosen
        # language lacks
        self._english = JsonTranslator("en", self)
        app.installTranslator(self._english)
        saved = QSettings().value(SETTINGS_KEY, "", str)
        self._code = ""
        self._apply(saved if saved in CODES else system_language())

    def set_engine(self, engine) -> None:
        """The QML engine whose texts to update when the language changes."""
        self._engine = engine

    @Property(str, notify=changed)
    def code(self):
        return self._code

    @Property(bool, notify=changed)
    def rightToLeft(self):
        return self._code in RIGHT_TO_LEFT

    @Property("QVariantList", constant=True)
    def languages(self):
        return [{"code": code, "name": name, "englishName": english}
                for code, name, english in LANGUAGES]

    @Slot(str)
    def setLanguage(self, code):
        if code not in CODES or code == self._code:
            return
        QSettings().setValue(SETTINGS_KEY, code)
        self._apply(code)
        if self._engine is not None:
            self._engine.retranslate()

    def _apply(self, code):
        if self._translator is not None:
            self._app.removeTranslator(self._translator)
            self._translator.deleteLater()
            self._translator = None
        if code != "en":
            self._translator = JsonTranslator(code, self)
            self._app.installTranslator(self._translator)
        self._code = code
        QLocale.setDefault(QLocale(code))  # for numbers and file sizes
        self._app.setLayoutDirection(Qt.LayoutDirection.RightToLeft if code in RIGHT_TO_LEFT
                                     else Qt.LayoutDirection.LeftToRight)
        self.changed.emit()
