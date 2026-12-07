"""What the interface can ask of the computer it runs on."""

import sys

from PySide6.QtCore import Property, QObject, QSettings, Signal, Slot
from PySide6.QtGui import QGuiApplication

if sys.platform == "darwin":
    from levax import macos


SCALE_KEY = "appearance/scale"  # Settings > Appearance > Interface size, in percent
SCALES = (80, 90, 100, 110, 125, 150)


class Desktop(QObject):

    scaleChanged = Signal()

    def __init__(self, parent=None):
        super().__init__(parent)
        scale = QSettings().value(SCALE_KEY, 100, int)
        self._scale = scale if scale in SCALES else 100

    @Property(bool, constant=True)
    def canDictate(self):
        """Whether the computer can write down what the user says."""
        return sys.platform == "darwin"

    @Slot()
    def startDictation(self):
        """Start the system's dictation into the text field that has focus."""
        if sys.platform == "darwin":
            macos.start_dictation()

    @Slot(str)
    def copyText(self, text):
        QGuiApplication.clipboard().setText(text)

    @Property(int, notify=scaleChanged)
    def scale(self):
        """The interface size, in percent. Main.qml scales the window's
        content by it, so a new size shows at once."""
        return self._scale

    @Property("QVariantList", constant=True)
    def scales(self):
        return list(SCALES)

    @Slot(int)
    def setScale(self, percent):
        if percent in SCALES and percent != self._scale:
            self._scale = percent
            QSettings().setValue(SCALE_KEY, percent)
            self.scaleChanged.emit()
