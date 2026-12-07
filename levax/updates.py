"""Check for Updates: finds out whether a newer LEVAx is out, and installs it.

New versions are the GitHub releases of RELEASES_REPO, tagged with their
version (v1.2.3). Each holds the app in a disk image named
LEVAx-<version>-macOS-<arch>.dmg, as tools/build_macos.py makes it.

To install one, LEVAx downloads the disk image and checks it against the
release (size and SHA-256), opens it and checks the app inside: that it is
LEVAx, of the version the release says, with an intact signature, and, once
LEVAx is signed with a Developer ID, signed by the same developer. It copies
the new app next to itself and quits; a small script then swaps the two
and opens LEVAx again. The next start reports how it went.
"""

import asyncio
import hashlib
import os
import platform
import plistlib
import re
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

import httpx
from PySide6.QtCore import (
    Property,
    QCoreApplication,
    QObject,
    QSettings,
    QStandardPaths,
    QTimer,
    QUrl,
    Signal,
    Slot,
)
from PySide6.QtGui import QDesktopServices

from levax import __version__
from levax.bundle import BUNDLE_ID, can_change, installed_bundle

# Where new versions are published. The releases must be public: LEVAx reads
# them without signing in to GitHub.
RELEASES_REPO = "SIImole-ofc1/LEVAx"
LATEST_RELEASE = f"https://api.github.com/repos/{RELEASES_REPO}/releases/latest"
RELEASES_PAGE = f"https://github.com/{RELEASES_REPO}/releases/latest"

# For testing: the address of a server that answers like LATEST_RELEASE
FEED_VARIABLE = "LEVAX_UPDATE_FEED"

PENDING_KEY = "updates/installing"  # the version being installed, across the restart

# LEVAx also checks by itself, this long after it opens and then this often;
# it says something only when there is a new version
AUTOMATIC_CHECK_AFTER_MS = 8_000
AUTOMATIC_CHECK_EVERY_MS = 24 * 60 * 60 * 1000
LOG = Path.home() / "Library" / "Logs" / "LEVAx" / "update.log"

# Waits for LEVAx to quit, swaps in the new app (putting the old one back if
# that fails), and opens LEVAx again
INSTALL_SCRIPT = """\
pid="$1"; app="$2"; new="$3"; log="$4"
exec >>"$log" 2>&1
stage=$(dirname "$new")
tries=0
while kill -0 "$pid" 2>/dev/null; do
    # Quit, but its parent hasn't collected it yet
    case "$(ps -o stat= -p "$pid" 2>/dev/null)" in Z*) break ;; esac
    tries=$((tries + 1))
    if [ "$tries" -gt 300 ]; then
        echo "$(date '+%Y-%m-%d %H:%M:%S') LEVAx didn't quit; the update was not installed"
        rm -rf "$stage"
        exit 1
    fi
    sleep 0.2
done
if mv "$app" "$stage/previous.app"; then
    if mv "$new" "$app"; then
        echo "$(date '+%Y-%m-%d %H:%M:%S') installed $app"
    else
        mv "$stage/previous.app" "$app"
        echo "$(date '+%Y-%m-%d %H:%M:%S') couldn't put the new version in place; kept the old one"
    fi
else
    echo "$(date '+%Y-%m-%d %H:%M:%S') couldn't move the old version aside; the update was not installed"
fi
rm -rf "$stage"
open "$app"
"""


class UpdateError(Exception):
    """Why checking for or installing an update failed, for the log."""


def log(text: str) -> None:
    """Notes text on stderr and in LOG, which Console.app also shows."""
    print(f"LEVAx: {text}", file=sys.stderr)
    try:
        LOG.parent.mkdir(parents=True, exist_ok=True)
        with open(LOG, "a", encoding="utf-8") as file:
            file.write(time.strftime("%Y-%m-%d %H:%M:%S ") + text + "\n")
    except OSError:
        pass


def parse_version(text: str) -> tuple:
    """A version such as "v1.2.3" or "1.2.3-beta.1", in a form that compares
    in order: a pre-release comes before its release."""
    match = re.fullmatch(r"[vV]?(\d+(?:\.\d+){0,2})(?:-([0-9A-Za-z.-]+))?(?:\+[0-9A-Za-z.-]+)?", text.strip())
    if match is None:
        raise ValueError(f"not a version: {text!r}")
    numbers = [int(part) for part in match.group(1).split(".")]
    numbers += [0] * (3 - len(numbers))
    prerelease = match.group(2)
    return (*numbers, 0, prerelease) if prerelease else (*numbers, 1, "")


def pick_disk_image(assets) -> dict | None:
    """The release's disk image for this Mac, if it has one."""
    endings = (f"-macOS-{platform.machine()}.dmg", "-macOS-universal.dmg")
    for asset in assets:
        if isinstance(asset, dict) and str(asset.get("name", "")).endswith(endings):
            return asset
    return None


def client() -> httpx.AsyncClient:
    return httpx.AsyncClient(
        timeout=httpx.Timeout(30.0, connect=10.0),
        follow_redirects=True,
        headers={"User-Agent": f"LEVAx/{__version__}"},
    )


def download_folder() -> Path:
    return Path(QStandardPaths.writableLocation(QStandardPaths.StandardLocation.CacheLocation)) / "Updates"


def update_folder() -> Path:
    """An empty folder to download an update to."""
    folder = download_folder()
    shutil.rmtree(folder, ignore_errors=True)
    folder.mkdir(parents=True)
    return folder


def clean_up(bundle: Path | None) -> None:
    """Removes what earlier updates left behind: the download, and copies of
    the new app that never got moved into place (if LEVAx crashed while
    installing one, say)."""
    shutil.rmtree(download_folder(), ignore_errors=True)
    if bundle is None or not can_change(bundle):
        return
    for stage in bundle.parent.glob(".LEVAx-update-*"):
        try:
            if time.time() - stage.stat().st_mtime > 600:  # so not one being installed now
                shutil.rmtree(stage, ignore_errors=True)
        except OSError:
            pass


def team_id(app: Path) -> str:
    """The Apple developer team that signed app, or "" if it is signed ad hoc."""
    result = subprocess.run(["codesign", "--display", "--verbose=2", str(app)],
                            capture_output=True, text=True)
    match = re.search(r"^TeamIdentifier=(.+)$", result.stderr, re.MULTILINE)
    team = match.group(1).strip() if match else ""
    return "" if team == "not set" else team


def stage_update(disk_image: Path, bundle: Path, version: str) -> Path:
    """Opens the disk image, checks the app in it, and copies that next to
    bundle, on the same disk, to move into place in an instant. Returns the
    copy. Runs in a worker thread: it takes a few seconds."""
    mount = Path(tempfile.mkdtemp(prefix="LEVAx-update-"))
    command = ["hdiutil", "attach", "-nobrowse", "-noautoopen", "-readonly", "-mountpoint", str(mount),
               str(disk_image)]
    subprocess.run(command, check=True, capture_output=True)
    try:
        new = mount / "LEVAx.app"
        info = plistlib.loads((new / "Contents" / "Info.plist").read_bytes())
        if info.get("CFBundleIdentifier") != BUNDLE_ID:
            raise UpdateError(f"the disk image holds {info.get('CFBundleIdentifier')}, not LEVAx")
        if info.get("CFBundleShortVersionString") != version:
            raise UpdateError(f"the disk image holds version {info.get('CFBundleShortVersionString')}, "
                              f"not {version}")
        signature = subprocess.run(["codesign", "--verify", "--deep", "--strict", str(new)],
                                   capture_output=True, text=True)
        if signature.returncode != 0:
            raise UpdateError(f"the new app's signature is broken: {signature.stderr.strip()}")
        team = team_id(bundle)
        if team and team_id(new) != team:
            raise UpdateError("the new app isn't signed by the same developer")

        stage = bundle.parent / f".LEVAx-update-{os.getpid()}"
        shutil.rmtree(stage, ignore_errors=True)
        stage.mkdir()
        try:
            subprocess.run(["ditto", str(new), str(stage / "LEVAx.app")], check=True, capture_output=True)
        except BaseException:
            shutil.rmtree(stage, ignore_errors=True)
            raise
        return stage / "LEVAx.app"
    finally:
        subprocess.run(["hdiutil", "detach", str(mount), "-force"], capture_output=True)
        try:
            mount.rmdir()
        except OSError:
            pass


def start_installer(new_app: Path, bundle: Path, folder: Path) -> None:
    """Starts the script that puts new_app in bundle's place once LEVAx has
    quit. It runs on its own, so it outlives LEVAx."""
    LOG.parent.mkdir(parents=True, exist_ok=True)
    script = folder / "install.sh"
    script.write_text(INSTALL_SCRIPT, encoding="utf-8")
    subprocess.Popen(["/bin/sh", str(script), str(os.getpid()), str(bundle), str(new_app), str(LOG)],
                     stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                     start_new_session=True, close_fds=True)


class Updater(QObject):
    """Check for Updates, for the interface. state is one of

        idle         nothing checked yet
        checking     asking for the latest release
        upToDate     this is the latest version
        available    a newer version is out: latestVersion
        downloading  downloading it: receivedBytes of totalBytes
        installing   checking and copying it; LEVAx quits when done
        failed       failure says what failed: "check", "download" or "install"
        updated      LEVAx has just been updated, to currentVersion
    """

    changed = Signal()
    progressChanged = Signal()

    def __init__(self, parent=None):
        super().__init__(parent)
        self._state = "idle"
        self._failure = ""
        self._latest = ""
        self._notes = ""
        self._page = RELEASES_PAGE
        self._asset = None
        self._received = 0
        self._total = 0
        self._task = None
        self._bundle = installed_bundle()
        self._after_restart()
        clean_up(self._bundle)
        QTimer.singleShot(AUTOMATIC_CHECK_AFTER_MS, self._check_automatically)
        self._daily = QTimer(self)
        self._daily.timeout.connect(self._check_automatically)
        self._daily.start(AUTOMATIC_CHECK_EVERY_MS)

    def _after_restart(self):
        """Whether LEVAx quit last time to install an update, and how that went."""
        settings = QSettings()
        pending = settings.value(PENDING_KEY, "", str)
        if not pending:
            return
        settings.remove(PENDING_KEY)
        if pending == __version__:
            self._state = "updated"
        else:
            log(f"LEVAx {pending} wasn't installed; this is still {__version__} (see {LOG})")
            self._latest = pending
            self._state, self._failure = "failed", "install"

    def _set(self, state, failure=None):
        self._state = state
        if failure is not None:
            self._failure = failure
        self.changed.emit()

    @Property(str, notify=changed)
    def state(self):
        return self._state

    @Property(str, notify=changed)
    def failure(self):
        return self._failure

    @Property(str, constant=True)
    def currentVersion(self):
        return __version__

    @Property(str, notify=changed)
    def latestVersion(self):
        return self._latest

    @Property(str, notify=changed)
    def releaseNotes(self):
        """What's new, in Markdown, as the release describes it."""
        return self._notes

    @Property(bool, notify=changed)
    def canInstall(self):
        """Whether LEVAx can install the new version itself. If not, the
        interface offers the download page instead."""
        return self._asset is not None and self._bundle is not None and can_change(self._bundle)

    @Property(float, notify=progressChanged)
    def receivedBytes(self):
        return float(self._received)

    @Property(float, notify=progressChanged)
    def totalBytes(self):
        return float(self._total)

    @Slot()
    def check(self):
        self._start_check(quiet=False)

    def _check_automatically(self):
        """A check LEVAx makes by itself. A new version opens the update
        dialog, as with Check for Updates; otherwise nothing shows, not
        even a failure (no internet, say). Not while an update is being
        installed or has just been, nor while a failed install waits to be
        seen."""
        if self._state in ("idle", "upToDate", "available") or (self._state == "failed" and self._failure == "check"):
            self._start_check(quiet=True)

    def _start_check(self, quiet):
        if self._state in ("checking", "downloading", "installing"):
            return
        self._asset = None
        self._set("checking", failure="")  # at once, so the interface never shows an old answer
        self._task = asyncio.ensure_future(self._check(quiet))

    @Slot()
    def install(self):
        if self._state not in ("available", "failed") or not self.canInstall:
            return
        self._received, self._total = 0, int(self._asset.get("size") or 0)
        self.progressChanged.emit()
        self._set("downloading", failure="")
        self._task = asyncio.ensure_future(self._install())

    @Slot()
    def retry(self):
        """After a failure: tries the download or the install again, or else
        the check."""
        if self._failure in ("download", "install") and self.canInstall:
            self.install()
        else:
            self.check()

    @Slot()
    def cancel(self):
        """Stops a download."""
        if self._state == "downloading" and self._task is not None:
            self._task.cancel()

    @Slot()
    def openReleasePage(self):
        QDesktopServices.openUrl(QUrl(self._page))

    @Slot()
    def acknowledge(self):
        """The interface has shown that LEVAx was updated."""
        if self._state == "updated":
            self._set("idle")

    async def _check(self, quiet=False):
        started = time.monotonic()
        try:
            release = await self._latest_release()
            tag = str(release["tag_name"])
            newer = parse_version(tag) > parse_version(__version__)
        except Exception as error:  # whatever it is, the check failed
            log(f"couldn't check for updates: {error!r}")
            if quiet:
                self._set("idle", failure="")
                return
            await self._linger(started)
            self._set("failed", failure="check")
            return
        if not quiet:
            await self._linger(started)
        if not newer:
            self._set("upToDate")
            return
        self._latest = tag.lstrip("vV")
        self._notes = str(release.get("body") or "")
        self._page = str(release.get("html_url") or RELEASES_PAGE)
        self._asset = pick_disk_image(release.get("assets") or [])
        self._set("available")

    async def _linger(self, started):
        """Keeps "Checking for updates" up for a moment, so it doesn't just flash."""
        await asyncio.sleep(max(0.0, 0.8 - (time.monotonic() - started)))

    async def _latest_release(self) -> dict:
        address = os.environ.get(FEED_VARIABLE) or LATEST_RELEASE
        async with client() as http:
            response = await http.get(address, headers={"Accept": "application/vnd.github+json"})
        if response.status_code != 200:
            raise UpdateError(f"{address} answered HTTP {response.status_code}")
        release = response.json()
        if not isinstance(release, dict):
            raise UpdateError(f"{address} didn't answer with a release")
        return release

    async def _install(self):
        asset = self._asset
        try:
            folder = update_folder()
            disk_image = await self._download(asset, folder)
        except asyncio.CancelledError:
            log("download cancelled")
            self._set("available")
            raise
        except Exception as error:
            log(f"couldn't download {asset.get('name')}: {error!r}")
            self._set("failed", failure="download")
            return

        self._set("installing")
        new_app = None
        try:
            new_app = await asyncio.to_thread(stage_update, disk_image, self._bundle, self._latest)
            start_installer(new_app, self._bundle, folder)
        except Exception as error:
            log(f"couldn't install LEVAx {self._latest}: {error!r}")
            if new_app is not None:
                shutil.rmtree(new_app.parent, ignore_errors=True)
            self._set("failed", failure="install")
            return
        settings = QSettings()
        settings.setValue(PENDING_KEY, self._latest)
        settings.sync()
        log(f"quitting so that LEVAx {self._latest} can be installed in {self._bundle}")
        QTimer.singleShot(400, QCoreApplication.quit)

    async def _download(self, asset, folder) -> Path:
        address = str(asset.get("browser_download_url", ""))
        if not address.startswith("https://") and not os.environ.get(FEED_VARIABLE):
            raise UpdateError(f"not a secure address: {address}")
        size = int(asset.get("size") or 0)
        expected = str(asset.get("digest") or "")  # GitHub gives "sha256:<hex>"
        target = folder / Path(str(asset["name"])).name
        partial = target.with_name(target.name + ".part")
        digest = hashlib.sha256()
        async with client() as http:
            async with http.stream("GET", address) as response:
                if response.status_code != 200:
                    raise UpdateError(f"{address} answered HTTP {response.status_code}")
                if not self._total:
                    self._total = int(response.headers.get("content-length") or 0)
                with open(partial, "wb") as file:
                    async for chunk in response.aiter_bytes():  # as it comes, for the progress
                        file.write(chunk)
                        digest.update(chunk)
                        self._received += len(chunk)
                        self.progressChanged.emit()
        if size and self._received != size:
            raise UpdateError(f"downloaded {self._received} bytes, not {size}")
        if expected.startswith("sha256:") and digest.hexdigest() != expected[7:].lower():
            raise UpdateError("the download doesn't match the release's SHA-256")
        partial.replace(target)
        return target
