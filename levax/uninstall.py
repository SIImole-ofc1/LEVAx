"""Delete LEVAx, from Settings: moves the app to the Trash, and the user's
chats and settings too if they want, and quits."""

import shutil
import sys
from pathlib import Path

from PySide6.QtCore import (
    Property,
    QCoreApplication,
    QObject,
    QSettings,
    QStandardPaths,
    QTimer,
    Signal,
    Slot,
)

from levax import updates
from levax.bundle import BUNDLE_ID, can_change, installed_bundle

# Set once the app is in the Trash if the user wants their data gone too.
# finish() deletes it as LEVAx exits, when nothing can save it again.
delete_data_at_exit = False


def trash(path: Path) -> None:
    """Moves path to the Trash, from where it can still be put back."""
    from Foundation import NSURL, NSFileManager

    done, _, error = NSFileManager.defaultManager().trashItemAtURL_resultingItemURL_error_(
        NSURL.fileURLWithPath_(str(path)), None, None)
    if not done:
        raise OSError(str(error.localizedDescription()) if error is not None
                      else f"couldn't move {path} to the Trash")


def chat_folder() -> Path:
    """The user's chats and projects (chats.default_data_folder)."""
    return Path(QStandardPaths.writableLocation(QStandardPaths.StandardLocation.AppDataLocation))


def leftovers() -> list[Path]:
    """What LEVAx keeps besides the chats and its settings, none of it worth
    keeping: caches, the update log and the window state macOS saves."""
    return [
        Path(QStandardPaths.writableLocation(QStandardPaths.StandardLocation.CacheLocation)),
        updates.LOG.parent,
        Path.home() / "Library" / "Saved Application State" / f"{BUNDLE_ID}.savedState",
    ]


def remove_empty_parent(path: Path) -> None:
    """Removes the folder named after the organization that held path, such
    as ~/Library/Application Support/LEVAx, if nothing else is in it."""
    parent = path.parent
    if parent.name != QCoreApplication.organizationName():
        return
    try:
        (parent / ".DS_Store").unlink(missing_ok=True)
        parent.rmdir()
    except OSError:
        pass


def delete_data() -> None:
    """Moves the chats to the Trash, deletes the rest, and clears the settings."""
    folder = chat_folder()
    if folder.exists():
        try:
            trash(folder)
        except OSError as error:
            print(f"LEVAx: couldn't move {folder} to the Trash: {error}", file=sys.stderr)
        remove_empty_parent(folder)
    for path in leftovers():
        shutil.rmtree(path, ignore_errors=True)
        remove_empty_parent(path)

    settings = QSettings()
    file = Path(settings.fileName())
    settings.clear()
    settings.sync()
    del settings
    # Clearing leaves an empty file behind
    file.unlink(missing_ok=True)


def finish() -> None:
    """Called as LEVAx exits, once the interface is gone."""
    if delete_data_at_exit:
        delete_data()


class Uninstaller(QObject):
    """Delete LEVAx, for the interface."""

    failedChanged = Signal()

    def __init__(self, parent=None):
        super().__init__(parent)
        self._bundle = installed_bundle()
        self._failed = ""

    @Property(bool, constant=True)
    def available(self):
        """Whether LEVAx can delete itself: it must be an installed app, in a
        folder it may change. Not when it runs from source or from its disk
        image, say."""
        return self._bundle is not None and can_change(self._bundle)

    @Property(str, notify=failedChanged)
    def failed(self):
        """Why the last try to delete LEVAx failed, or ""."""
        return self._failed

    @Slot()
    def reset(self):
        if self._failed:
            self._failed = ""
            self.failedChanged.emit()

    @Slot(bool)
    def deleteApp(self, delete_data):
        """Moves LEVAx to the Trash and quits. With delete_data, also deletes
        the chats and settings as LEVAx exits."""
        global delete_data_at_exit
        if not self.available:
            return
        try:
            trash(self._bundle)
        except OSError as error:
            print(f"LEVAx: couldn't move {self._bundle} to the Trash: {error}", file=sys.stderr)
            self._failed = str(error)
            self.failedChanged.emit()
            return
        delete_data_at_exit = delete_data
        QTimer.singleShot(0, QCoreApplication.quit)
