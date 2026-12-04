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

if sys.platform == "darwin":
    from levax import macos

APP_NAME = "LEVAx"
PACKAGE_DIR = Path(__file__).resolve().parent
QML_IMPORT_DIR = PACKAGE_DIR / "qml"
LOGO_PATH = PACKAGE_DIR.parent / "assets" / "LOVAxLOGO.png"
FONT_DIR = PACKAGE_DIR.parent / "assets" / "fonts" / "JetBrainsMono"
FONT_FAMILY = "JetBrains Mono"


def use_bundled_font(app: QGuiApplication) -> None:
    """Make JetBrains Mono, which ships with LEVAx, the font for all text.

    Must run before the QML loads. The system font stays as a fallback.
    """
    for path in sorted(FONT_DIR.glob("*.ttf")):
        if QFontDatabase.addApplicationFont(str(path)) == -1:
            print(f"LEVAx: could not load the font {path.name}", file=sys.stderr)
    font = app.font()
    font.setFamilies([FONT_FAMILY, *font.families()])
    app.setFont(font)


async def run_app(app: QGuiApplication) -> int:
    """Show the main window, then wait until the app quits."""
    engine = QQmlApplicationEngine()
    engine.addImportPath(str(QML_IMPORT_DIR))
    engine.setInitialProperties({
        "logoSource": QUrl.fromLocalFile(str(LOGO_PATH)),
        "appInfo": {
            "version": __version__,
            "qt": qVersion(),
            "python": platform.python_version(),
        },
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
    use_bundled_font(app)

    # Run Qt and asyncio on one event loop, so async code (httpx, etc.) can
    # update the UI directly.
    return qasync.run(run_app(app))
