"""macOS-only touches, done with pyobjc."""

from pathlib import Path

import objc
from AppKit import (NSApplication, NSColor, NSGlassEffectView, NSViewHeightSizable, NSViewWidthSizable,
                    NSVisualEffectView, NSWindowBelow, NSWindowTitleHidden)
from Foundation import NSBundle
from PySide6.QtCore import QRectF, Qt
from PySide6.QtGui import QBrush, QIcon, QImage, QPainter, QPainterPath, QPixmap, QTransform


def set_menu_bar_name(name: str) -> None:
    """Show `name` in the menu bar instead of "Python".

    Only matters when running from source: a packaged app takes its name from
    Info.plist. Must run before QGuiApplication is created.
    """
    bundle = NSBundle.mainBundle()
    info = bundle.localizedInfoDictionary() or bundle.infoDictionary()
    if info is not None:
        info["CFBundleName"] = name


def hide_window_title(window) -> None:
    """Hide the title text in the transparent title bar; keep the traffic lights."""
    ns_view = objc.objc_object(c_void_p=int(window.winId()))
    ns_view.window().setTitleVisibility_(NSWindowTitleHidden)


# The see-through themes' backgrounds, by window number: the view, and
# the window's own opacity and colour, to give back when it goes
_materials: dict[int, tuple] = {}

# NSVisualEffectMaterialFullScreenUI: lets the colours of what is behind
# through, frosted, and follows light and dark
_BLUR_MATERIAL = 15


def set_window_material(window, material: str) -> None:
    """Show the desktop behind the window, under its transparent parts.

    "blur" frosts it (NSVisualEffectView), "glass" shows it through
    Liquid Glass (NSGlassEffectView), "none" takes either away. The view
    goes behind Qt's own, in the window's frame, so the window's corners
    still round it. Qt draws the rest: the window needs an alpha channel
    (QQuickWindow.setDefaultAlphaBuffer) and a transparent colour.
    """
    ns_view = objc.objc_object(c_void_p=int(window.winId()))
    ns_window = ns_view.window()
    if ns_window is None:
        return
    number = ns_window.windowNumber()
    old = _materials.pop(number, None)
    if old is not None:
        view, opaque, background = old
        view.removeFromSuperview()
        ns_window.setOpaque_(opaque)
        ns_window.setBackgroundColor_(background)
    if material not in ("blur", "glass"):
        return
    opaque, background = ns_window.isOpaque(), ns_window.backgroundColor()

    content = ns_window.contentView()
    frame = content.superview() or content
    if material == "glass":
        view = NSGlassEffectView.alloc().initWithFrame_(frame.bounds())
        view.setStyle_(0)  # NSGlassEffectViewStyleRegular
    else:
        view = NSVisualEffectView.alloc().initWithFrame_(frame.bounds())
        view.setMaterial_(_BLUR_MATERIAL)
        view.setBlendingMode_(0)  # NSVisualEffectBlendingModeBehindWindow
        view.setState_(1)  # NSVisualEffectStateActive: frosted even when another app is in front
    view.setAutoresizingMask_(NSViewWidthSizable | NSViewHeightSizable)
    if frame is content:
        content.addSubview_positioned_relativeTo_(view, NSWindowBelow, None)
    else:
        frame.addSubview_positioned_relativeTo_(view, NSWindowBelow, content)
    ns_window.setOpaque_(False)
    ns_window.setBackgroundColor_(NSColor.clearColor())
    _materials[number] = (view, opaque, background)


def start_dictation() -> None:
    """Start macOS Dictation, as Edit > Start Dictation does: what the user
    says is typed into the focused text field. The first time, macOS asks
    whether to turn Dictation on."""
    NSApplication.sharedApplication().sendAction_to_from_("startDictation:", None, None)


def dock_icon(logo_path: Path) -> QIcon:
    """The logo as a rounded-square Dock icon, sized like other macOS app icons."""
    return QIcon(QPixmap.fromImage(app_icon_image(logo_path)))


def app_icon_image(logo_path: Path) -> QImage:
    """The app icon, 1024 px: the logo on a rounded tile. Also what
    tools/build_macos.py puts in the app bundle."""
    canvas = QImage(1024, 1024, QImage.Format.Format_ARGB32_Premultiplied)
    canvas.fill(Qt.GlobalColor.transparent)

    # Apple's icon grid: an 824 px rounded tile centered on a 1024 px canvas
    tile = QPainterPath()
    tile.addRoundedRect(QRectF(100, 100, 824, 824), 185, 185)

    logo = QImage(str(logo_path)).scaled(
        824, 824,
        Qt.AspectRatioMode.KeepAspectRatioByExpanding,
        Qt.TransformationMode.SmoothTransformation,
    )
    brush = QBrush(logo)
    brush.setTransform(QTransform.fromTranslate(512 - logo.width() / 2, 512 - logo.height() / 2))

    painter = QPainter(canvas)
    painter.setRenderHint(QPainter.RenderHint.Antialiasing)
    painter.setPen(Qt.PenStyle.NoPen)
    painter.setBrush(brush)
    painter.drawPath(tile)
    painter.end()
    return canvas
