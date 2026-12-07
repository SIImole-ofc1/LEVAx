"""Draws the background of the window LEVAx's disk image opens to: a card for
LEVAx and one for the Applications folder, a swooping arrow from one to the
other, and a line saying what to do.

    python dmg_background.py FOLDER

writes background.png and background@2x.png (for Retina screens) into FOLDER,
and layout.json: the window size and the icon positions, which build_macos.py
uses so that the icons land on the cards.
"""

import json
import math
import os
import sys
from pathlib import Path

os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")

from PySide6.QtCore import QPointF, QRectF, Qt
from PySide6.QtGui import (QColor, QFont, QFontMetricsF, QImage, QLinearGradient, QPainter,
                           QPainterPath, QPen, QPixmap, QPolygonF, QRadialGradient)
from PySide6.QtWidgets import (QApplication, QGraphicsDropShadowEffect, QGraphicsPathItem,
                               QGraphicsPixmapItem, QGraphicsScene)

# In points. The window shows about the top 400 points; the rest is spare,
# in case the title bar of some macOS version is smaller.
WIDTH, HEIGHT = 660, 420
ICON_SIZE = 112
TEXT_SIZE = 13
ICONS_Y = 150  # the icons' centres
LEVAX_X, APPLICATIONS_X = 170, 490
CARD_WIDTH, CARD_HEIGHT, CARD_RADIUS = 164, 176, 28
CARD_TOP = ICONS_Y - 74  # the icon and its name below it fit inside
CAPTION_Y = 318
VISIBLE_HEIGHT = 400


def layout():
    """Where build_macos.py puts the window and the icons, in points."""
    return {"width": WIDTH, "visible_height": VISIBLE_HEIGHT, "icon_size": ICON_SIZE, "text_size": TEXT_SIZE,
            "icons": {"LEVAx.app": [LEVAX_X, ICONS_Y], "Applications": [APPLICATIONS_X, ICONS_Y]}}

INK = QColor(20, 20, 24)  # LEVAx's black
SOFT_INK = QColor(74, 74, 84)


def card_path(scale, centre_x):
    path = QPainterPath()
    path.addRoundedRect(QRectF((centre_x - CARD_WIDTH / 2) * scale, CARD_TOP * scale,
                               CARD_WIDTH * scale, CARD_HEIGHT * scale),
                        CARD_RADIUS * scale, CARD_RADIUS * scale)
    return path


def shadow(scale, blur, dy, alpha):
    effect = QGraphicsDropShadowEffect()
    effect.setBlurRadius(blur * scale)
    effect.setOffset(0, dy * scale)
    effect.setColor(QColor(16, 20, 36, alpha))
    return effect


def arrow_line():
    """The arrow's middle line: up over a crest, down through a dip, and up
    into the head."""
    path = QPainterPath(QPointF(268, 154))
    path.cubicTo(QPointF(282, 128), QPointF(304, 122), QPointF(322, 142))
    path.cubicTo(QPointF(340, 164), QPointF(362, 160), QPointF(392, 140))
    return path


def draw_arrow(scale):
    """The arrow alone, on a transparent layer: it fades in from a thin tail
    and ends in an open head."""
    layer = QImage(round(WIDTH * scale), round(HEIGHT * scale), QImage.Format.Format_ARGB32_Premultiplied)
    layer.fill(Qt.GlobalColor.transparent)
    painter = QPainter(layer)
    painter.setRenderHint(QPainter.RenderHint.Antialiasing)
    painter.scale(scale, scale)

    line = arrow_line()
    steps = 240
    left, right = [], []
    for i in range(steps + 1):
        t = 0.985 * i / steps  # stops short of the tip, which the head covers
        point = line.pointAtPercent(t)
        angle = math.radians(line.angleAtPercent(t))
        normal = QPointF(math.sin(angle), math.cos(angle))  # Qt's angles go anticlockwise, y down
        half = 0.6 + 2.8 * t ** 0.9
        left.append(point + normal * half)
        right.append(point - normal * half)
    body = QPolygonF(left + right[::-1])
    start, end = line.pointAtPercent(0), line.pointAtPercent(1)
    fade = QLinearGradient(start, end)
    fade.setColorAt(0.0, QColor(INK.red(), INK.green(), INK.blue(), 0))
    fade.setColorAt(0.45, QColor(INK.red(), INK.green(), INK.blue(), 150))
    fade.setColorAt(1.0, INK)
    painter.setPen(Qt.PenStyle.NoPen)
    painter.setBrush(fade)
    painter.drawPolygon(body)

    # The head: two strokes back from the tip, either side of the line's direction
    angle = math.radians(line.angleAtPercent(1))
    back = QPointF(-math.cos(angle), math.sin(angle))
    head = QPainterPath()
    for side in (1, -1):
        turn = math.radians(36) * side
        wing = QPointF(back.x() * math.cos(turn) - back.y() * math.sin(turn),
                       back.x() * math.sin(turn) + back.y() * math.cos(turn))
        head.moveTo(end + wing * 16)
        head.lineTo(end)
    pen = QPen(INK, 6.0)
    pen.setCapStyle(Qt.PenCapStyle.RoundCap)
    pen.setJoinStyle(Qt.PenJoinStyle.RoundJoin)
    painter.setPen(pen)
    painter.setBrush(Qt.BrushStyle.NoBrush)
    painter.drawPath(head)
    painter.end()
    return layer


def draw(scale):
    width, height = round(WIDTH * scale), round(HEIGHT * scale)
    image = QImage(width, height, QImage.Format.Format_ARGB32_Premultiplied)
    painter = QPainter(image)
    painter.setRenderHint(QPainter.RenderHint.Antialiasing)
    painter.setRenderHint(QPainter.RenderHint.TextAntialiasing)

    # A soft light background, a little cooler towards the bottom right
    ground = QLinearGradient(0, 0, width, height)
    ground.setColorAt(0.0, QColor("#ffffff"))
    ground.setColorAt(0.55, QColor("#f3f4f8"))
    ground.setColorAt(1.0, QColor("#e4e6ee"))
    painter.fillRect(image.rect(), ground)
    # with a faint glow behind LEVAx, like light around its card
    for centre, radius, colour in (((LEVAX_X - 56, CARD_TOP - 4), 230, QColor(88, 96, 140, 54)),
                                   ((APPLICATIONS_X + 70, CARD_TOP + CARD_HEIGHT + 40), 260, QColor(120, 132, 170, 30))):
        glow = QRadialGradient(QPointF(centre[0] * scale, centre[1] * scale), radius * scale)
        glow.setColorAt(0.0, colour)
        glow.setColorAt(1.0, QColor(colour.red(), colour.green(), colour.blue(), 0))
        painter.fillRect(image.rect(), glow)

    # The cards and the arrow, with soft shadows
    scene = QGraphicsScene(0, 0, width, height)
    for centre_x in (LEVAX_X, APPLICATIONS_X):
        card = QGraphicsPathItem(card_path(scale, centre_x))
        fill = QLinearGradient(0, CARD_TOP * scale, 0, (CARD_TOP + CARD_HEIGHT) * scale)
        fill.setColorAt(0.0, QColor(255, 255, 255, 250))
        fill.setColorAt(1.0, QColor(255, 255, 255, 214))
        card.setBrush(fill)
        card.setPen(QPen(QColor(18, 22, 40, 22), max(1.0, 0.5 * scale)))
        card.setGraphicsEffect(shadow(scale, 34, 10, 34))
        scene.addItem(card)
    arrow = QGraphicsPixmapItem(QPixmap.fromImage(draw_arrow(scale)))
    arrow.setGraphicsEffect(shadow(scale, 9, 3, 60))
    scene.addItem(arrow)
    scene.render(painter, QRectF(0, 0, width, height), QRectF(0, 0, width, height))

    # "Drag LEVAx to Applications", LEVAx in black
    runs = [("Drag ", QFont.Weight.DemiBold, SOFT_INK), ("LEVAx", QFont.Weight.Black, INK),
            (" to Applications", QFont.Weight.DemiBold, SOFT_INK)]
    fonts = []
    for _, weight, _ in runs:
        font = QFont(".AppleSystemUIFont")
        font.setPixelSize(round(20 * scale))
        font.setWeight(weight)
        fonts.append(font)
    widths = [QFontMetricsF(font).horizontalAdvance(text) for (text, _, _), font in zip(runs, fonts)]
    x = (width - sum(widths)) / 2
    metrics = QFontMetricsF(fonts[0])
    baseline = CAPTION_Y * scale + (metrics.ascent() - metrics.descent()) / 2
    for (text, _, colour), font, advance in zip(runs, fonts, widths):
        painter.setFont(font)
        painter.setPen(colour)
        painter.drawText(QPointF(x, baseline), text)
        x += advance
    painter.end()
    return image


def main():
    folder = Path(sys.argv[1])
    folder.mkdir(parents=True, exist_ok=True)
    app = QApplication.instance() or QApplication([])
    for scale, name in ((1, "background.png"), (2, "background@2x.png")):
        image = draw(scale)
        image.setDotsPerMeterX(round(72 * scale / 0.0254))
        image.setDotsPerMeterY(round(72 * scale / 0.0254))
        if not image.save(str(folder / name)):
            sys.exit(f"couldn't save {folder / name}")
    (folder / "layout.json").write_text(json.dumps(layout()))
    del app


if __name__ == "__main__":
    main()
