"""Start LEVAx: Qt, the QML user interface and the asyncio event loop."""

import functools
import inspect
import os
import sys
from pathlib import Path

import qasync
from PySide6.QtCore import QSettings, QStandardPaths, QUrl
from PySide6.QtGui import QFontDatabase, QGuiApplication, QIcon
from PySide6.QtQml import QQmlApplicationEngine, qmlRegisterSingletonInstance
from PySide6.QtQuick import QQuickWindow
from PySide6.QtQuickControls2 import QQuickStyle

from levax import __version__, uninstall
from levax.assistant import Assistant
from levax.chats import ChatStore, default_data_folder
from levax.computer import Computer
from levax.desktop import Desktop
from levax.i18n import Language
from levax.models import ModelManager
from levax.reply_style import ReplyStyle
from levax.uninstall import Uninstaller
from levax.updates import Updater
from levax.voice import Speech

if sys.platform == "darwin":
    from levax import macos

APP_NAME = "LEVAx"
PACKAGE_DIR = Path(__file__).resolve().parent
QML_IMPORT_DIR = PACKAGE_DIR / "qml"
LOGO_PATH = PACKAGE_DIR.parent / "assets" / "LOVAxLOGO.png"
FONT_DIR = PACKAGE_DIR.parent / "assets" / "fonts" / "JetBrainsMono"
def load_bundled_fonts() -> None:
    """Make JetBrains Mono, which ships with LEVAx, available to the QML.

    Must run before the QML loads. Theme.qml uses it unless the user picks
    the system font in Settings, so the app font stays the system font.
    """
    for path in sorted(FONT_DIR.glob("*.ttf")):
        if QFontDatabase.addApplicationFont(str(path)) == -1:
            print(f"LEVAx: could not load the font {path.name}", file=sys.stderr)


def accept_socket_contexts() -> None:
    """Let the qasync loop watch sockets the way Python 3.15's asyncio asks.

    Since Python 3.15, asyncio passes the context to run a socket's callback
    in when it asks the loop to watch the socket. qasync 0.28, the latest,
    doesn't take that argument, so every connection fails, httpx's too.
    Until qasync takes it, accept it here and run the callback in that
    context, as asyncio's own loops do.
    """
    loop_class = getattr(qasync, "_QEventLoop", None)
    for name in ("_add_reader", "_add_writer"):
        watch = getattr(loop_class, name, None)
        if watch is None or "context" in inspect.signature(watch).parameters:
            continue  # not there, or qasync takes it already

        def watch_in_context(self, fd, callback, *args, context=None, _watch=watch):
            if context is not None:
                callback = functools.partial(context.run, callback)
            return _watch(self, fd, callback, *args)

        setattr(loop_class, name, watch_in_context)


def start(app: QGuiApplication, models: ModelManager, speech: Speech,
          computer: Computer) -> QQmlApplicationEngine | None:
    """Load the user interface and show the window. Returns the engine, to
    keep while the app runs, or None if the QML failed to load (Qt has
    printed why)."""
    language = Language(app, parent=app)
    chat_store = ChatStore(default_data_folder(), parent=app)
    reply_style = ReplyStyle(parent=app)
    qmlRegisterSingletonInstance(ReplyStyle, "LEVAxNative", 1, 0, "ReplyStyle", reply_style)
    engine = QQmlApplicationEngine()
    language.set_engine(engine)
    engine.addImportPath(str(QML_IMPORT_DIR))
    engine.setInitialProperties({
        "logoSource": QUrl.fromLocalFile(str(LOGO_PATH)),
        "appInfo": {"version": __version__},
        "chatStore": chat_store,
        "language": language,
        "desktop": Desktop(parent=app),
        "updater": Updater(parent=app),
        "uninstaller": Uninstaller(parent=app),
        "models": models,
        "assistant": Assistant(chat_store, models, computer, parent=app),
        "speech": speech,
        "computer": computer,
    })
    if sys.platform == "darwin":
        # The see-through themes draw the window in transparent colours
        # over the desktop; the others draw it opaque, as before
        QQuickWindow.setDefaultAlphaBuffer(True)
    engine.loadFromModule("LEVAx", "Main")
    if not engine.rootObjects():
        return None

    window = engine.rootObjects()[0]
    if sys.platform == "darwin":
        macos.hide_window_title(window)
    window.show()
    if sys.platform == "darwin":
        follow_window_material(engine, window)
    return engine


def follow_window_material(engine: QQmlApplicationEngine, window) -> None:
    """Give the window the native background Theme.material asks for, now
    and whenever the theme changes."""
    theme = engine.singletonInstance("LEVAx", "Theme")

    def apply():
        macos.set_window_material(window, theme.property("material"))

    theme.materialChanged.connect(apply)
    apply()


def use_test_profile() -> None:
    """With LEVAX_TEST=1, LEVAx keeps its data and settings apart, in Qt's
    test folders (~/.qttest), so tests leave the user's own alone. Models
    still come from the user's folder unless LEVAX_MODELS says otherwise."""
    if os.environ.get("LEVAX_TEST") == "1":
        QStandardPaths.setTestModeEnabled(True)
        QSettings.setDefaultFormat(QSettings.Format.IniFormat)


def main() -> int:
    if sys.platform == "darwin":
        macos.set_menu_bar_name(APP_NAME)  # must happen before Qt starts

    use_test_profile()

    QQuickStyle.setStyle("FluentWinUI3")
    if sys.platform == "darwin":
        # macOS's own audio, for voice: quicker to start than FFmpeg's, and
        # the app needn't carry FFmpeg
        os.environ.setdefault("QT_MEDIA_BACKEND", "darwin")
    app = QGuiApplication(sys.argv)
    app.setApplicationName(APP_NAME)
    app.setOrganizationName(APP_NAME)
    app.setApplicationVersion(__version__)
    if sys.platform == "darwin":
        app.setWindowIcon(macos.dock_icon(LOGO_PATH))
    else:
        app.setWindowIcon(QIcon(str(LOGO_PATH)))
    load_bundled_fonts()

    # Qt and asyncio share one event loop, so async code (httpx, etc.) can
    # update the interface directly. The loop runs until the app quits.
    # (Not qasync.run(): on Python 3.14 and later it starts the Qt loop a
    # second time after quitting, and the app never exits.)
    accept_socket_contexts()
    with qasync.QEventLoop(app) as loop:
        models = ModelManager(parent=app)
        speech = Speech(models, parent=app)
        computer = Computer(parent=app)
        engine = start(app, models, speech, computer)
        if engine is None:
            return 1
        loop.run_forever()
        assistant = app.findChild(Assistant)
        if assistant is not None:
            assistant.save_unfinished()  # a reply being written keeps what it has
        speech.stop()
        computer.stop()
        models.stop()  # stops LEVAx's Ollama, if it ran
        del engine  # before the app object goes
        uninstall.finish()  # once the interface can't save anything again
    return 0
