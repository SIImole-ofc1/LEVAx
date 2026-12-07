"""The look of LEVAx's replies: room between paragraphs, comfortable line
spacing, headings set apart, and code on a background of its own.

Qt shows Markdown without any spacing of its own, and Markdown takes no
style sheet, so after the reply's text changes ReplyText.qml asks
ReplyStyle to space out its document.
"""

from PySide6.QtCore import QObject, Slot
from PySide6.QtGui import (QColor, QTextBlockFormat, QTextCharFormat, QTextCursor, QTextDocument, QTextFormat,
                           QTextFrameFormat)
from PySide6.QtQuick import QQuickTextDocument

PARAGRAPH_SPACE = 10   # pixels under a paragraph
LIST_ITEM_SPACE = 4    # under an item of a list
HEADING_SPACE = 16     # over a heading
LINE_HEIGHT = 135      # percent of the font's height
CODE_LINE_HEIGHT = 120
PROPORTIONAL = 1       # QTextBlockFormat.LineHeightTypes.ProportionalHeight
FIXED = 2              # QTextBlockFormat.LineHeightTypes.FixedHeight


class ReplyStyle(QObject):
    """For QML, as the ReplyStyle singleton."""

    def __init__(self, parent=None):
        super().__init__(parent)
        self._busy = False  # styling changes the document, which tells the view again

    @Slot(QObject, str)
    def apply(self, quick_document: QQuickTextDocument, code_background: str) -> None:
        if self._busy or quick_document is None:
            return
        document = quick_document.textDocument()
        if document is None or document.isEmpty():
            return
        self._busy = True
        try:
            style_document(document, code_background)
        finally:
            self._busy = False


def style_document(document: QTextDocument, code_background: str) -> None:
    cursor = QTextCursor(document)
    cursor.beginEditBlock()
    background = QColor(code_background)
    block = document.begin()
    first = True
    code_runs: list[tuple[int, int]] = []  # code blocks, from where to where
    code_start: list[int] = []
    while block.isValid():
        style = block.blockFormat()
        after = block.next()
        in_list = block.textList() is not None
        heading = style.headingLevel() > 0
        code = (style.hasProperty(QTextFormat.Property.BlockCodeFence)
                or style.hasProperty(QTextFormat.Property.BlockCodeLanguage)
                or style.nonBreakableLines())
        last_in_list = in_list and not (after.isValid() and after.textList() is block.textList())
        wanted = QTextBlockFormat(style)
        # Space goes under blocks, so it doesn't add up between them; a
        # heading has more over it
        wanted.setTopMargin(HEADING_SPACE if heading and not first else 0)
        if code:
            wanted.setLineHeight(CODE_LINE_HEIGHT, PROPORTIONAL)
            wanted.setTopMargin(0)
            wanted.setBottomMargin(0)
            if not code_start:
                code_start = [block.position()]
            if not (after.isValid() and _is_code(after)):
                code_runs.append((code_start[0], block.position() + block.length() - 1))
                code_start = []
        elif heading:
            wanted.setLineHeight(115, PROPORTIONAL)
            wanted.setBottomMargin(6)
        else:
            wanted.setLineHeight(LINE_HEIGHT, PROPORTIONAL)
            wanted.setBottomMargin(LIST_ITEM_SPACE if in_list and not last_in_list else PARAGRAPH_SPACE)
        if not after.isValid():
            wanted.setBottomMargin(0)  # no gap under the reply
        if wanted != style:
            cursor.setPosition(block.position())
            cursor.setBlockFormat(wanted)
        first = False
        block = after
    # Code goes in a frame of its own colour; from the end, so the
    # places still to do stay where they are
    frame = QTextFrameFormat()
    frame.setBackground(background)
    frame.setPadding(10)
    frame.setBorder(0)
    frame.setTopMargin(0)
    frame.setBottomMargin(PARAGRAPH_SPACE)
    for start, end in reversed(code_runs):
        if _in_frame(document, start):
            continue  # styled already
        cursor.setPosition(start)
        cursor.setPosition(end, QTextCursor.MoveMode.KeepAnchor)
        cursor.insertFrame(frame)
    if code_runs:
        _flatten_frame_neighbours(document, cursor)
    cursor.endEditBlock()


def _flatten_frame_neighbours(document: QTextDocument, cursor: QTextCursor) -> None:
    """A frame comes with an empty line before and after it; makes those
    take no room. Its first line lost its spacing; gives it back."""
    flat = QTextBlockFormat()
    flat.setLineHeight(1, FIXED)
    flat.setTopMargin(0)
    flat.setBottomMargin(0)
    tiny = QTextCharFormat()
    tiny.setFontPointSize(1)
    root = document.rootFrame()
    block = document.begin()
    while block.isValid():
        after = block.next()
        before = block.previous()
        follows_frame = before.isValid() and document.frameAt(before.position()) is not root
        if (block.length() == 1 and document.frameAt(block.position()) is root
                and (follows_frame or (after.isValid() and document.frameAt(after.position()) is not root))):
            spacer = QTextBlockFormat(flat)
            if follows_frame and after.isValid():
                spacer.setBottomMargin(PARAGRAPH_SPACE)  # room between the code and what follows
            cursor.setPosition(block.position())
            cursor.setBlockFormat(spacer)
            cursor.setBlockCharFormat(tiny)
        elif document.frameAt(block.position()) is not root and block.blockFormat().lineHeight() != CODE_LINE_HEIGHT:
            code = QTextBlockFormat(block.blockFormat())
            code.setLineHeight(CODE_LINE_HEIGHT, PROPORTIONAL)
            code.setTopMargin(0)
            code.setBottomMargin(0)
            cursor.setPosition(block.position())
            cursor.setBlockFormat(code)
        block = after


def _in_frame(document: QTextDocument, position: int) -> bool:
    return document.frameAt(position) is not document.rootFrame()


def _is_code(block) -> bool:
    style = block.blockFormat()
    return (style.hasProperty(QTextFormat.Property.BlockCodeFence)
            or style.hasProperty(QTextFormat.Property.BlockCodeLanguage) or style.nonBreakableLines())
