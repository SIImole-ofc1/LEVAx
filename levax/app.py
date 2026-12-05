"""Start LEVAx: Qt, the QML user interface and the asyncio event loop."""

import asyncio
import platform
import sys
from pathlib import Path

import qasync
from PySide6.QtCore import QUrl, qVersion
from PySide6.QtGui import QFontDatabase, QGuiApplication, QIcon
from PySide6.QtQml import QQmlApplicationEngine
from PySide6.QtQuickControls2 import QQuickStyle

from levax import __version__
from levax.chats import ChatStore, default_chat_file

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


async def run_app(app: QGuiApplication) -> int:
    """Show the main window, then wait until the app quits."""
    chat_store = ChatStore(default_chat_file(), parent=app)
    engine = QQmlApplicationEngine()
    engine.addImportPath(str(QML_IMPORT_DIR))
    engine.setInitialProperties({
        "logoSource": QUrl.fromLocalFile(str(LOGO_PATH)),
        "appInfo": {
            "version": __version__,
            "qt": qVersion(),
            "python": platform.python_version(),
        },
        "chatStore": chat_store,
    })
    engine.loadFromModule("LEVAx", "Main")
    if not engine.rootObjects():
        return 1  # the QML failed to load; Qt has printed why

    window = engine.rootObjects()[0]
    if sys.platform == "darwin":
        macos.hide_window_title(window)
    window.show()

    quit_requested = asyncio.Event()
    app.aboutToQuit.connect(quit_requested.set)
    await quit_requested.wait()
    return 0


def main() -> int:
    if sys.platform == "darwin":
        macos.set_menu_bar_name(APP_NAME)  # must happen before Qt starts

    QQuickStyle.setStyle("FluentWinUI3")
    app = QGuiApplication(sys.argv)
    app.setApplicationName(APP_NAME)
    app.setOrganizationName(APP_NAME)
    app.setApplicationVersion(__version__)
    if sys.platform == "darwin":
        app.setWindowIcon(macos.dock_icon(LOGO_PATH))
    else:
        app.setWindowIcon(QIcon(str(LOGO_PATH)))
    load_bundled_fonts()

    # Run Qt and asyncio on one event loop, so async code (httpx, etc.) can
    # update the UI directly.
    return qasync.run(run_app(app))
