"""Build LEVAx for macOS: LEVAx.app, and a disk image to install it from.

    python3 tools/build_macos.py                   # the version in levax/__init__.py
    python3 tools/build_macos.py --next            # the next version, saved there first
    python3 tools/build_macos.py --version 0.1.1   # another number, for testing

Versions go in order: 0.1.0 was the first, and each update adds one to the
last number (0.1.1, 0.1.2 and so on). --next does that: it saves the next
number in levax/__init__.py and builds it.

The disk image opens to a window with LEVAx and the Applications folder,
on cards in a background that tools/dmg_background.py draws; dragging one
onto the other installs LEVAx. It goes to dist/, named
LEVAx-<version>-macOS-arm64.dmg: the name Check for Updates looks for in a
release (see levax/updates.py). Work files go to build/.

The app is compiled with Nuitka, with a portable Python from
python-build-standalone rather than the development one: Homebrew's Python
only runs on the macOS version it was built on. As PySide6 6.12 is built
for macOS 26, the app runs on macOS 26 (Tahoe) and newer, on Macs with
Apple silicon.

Ollama, which runs the AI models, goes into the app too (see add_ollama).

The app is signed ad hoc, which is enough on the Mac that built it. A copy
downloaded on another Mac opens only after the user allows it in System
Settings > Privacy & Security, until LEVAx is signed with an Apple Developer
ID and notarized. Updates that LEVAx installs itself are not affected.
"""

import argparse
import hashlib
import json
import os
import plistlib
import re
import shutil
import subprocess
import sys
import tarfile
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BUILD = ROOT / "build"
DIST = ROOT / "dist"

APP_NAME = "LEVAx"
# The program inside the app. Not "LEVAx": next to it is the folder levax
# (the QML and translations), and the Mac's disk ignores the difference.
EXECUTABLE = "LEVAxApp"
BUNDLE_ID = "com.levax.LEVAx"  # levax/updates.py checks updates against it
# PySide6 6.12's Python modules are built for macOS 26 (Qt itself needs
# 14.4, the Python 11.0), whatever their wheels' tags say
MIN_MACOS = "26.0"
ARCH = "arm64"

# The Python LEVAx is built with: python-build-standalone, made for macOS 11
# and newer. Pinned, and checked against its published SHA-256.
PYTHON_URL = ("https://github.com/astral-sh/python-build-standalone/releases/download/20261201/"
              "cpython-3.15.2%2B20261201-aarch64-apple-darwin-install_only.tar.gz")
PYTHON_SHA256 = "f29fe3f13c4f939806e1c28bf3da86068b91c93f5dc9c27811cda8371d43f354"

# Ollama, which runs the AI models LEVAx downloads (MIT licence). It goes in
# the app, so there's nothing else to install. Pinned, and checked against
# its published SHA-256.
OLLAMA_URL = "https://github.com/ollama/ollama/releases/download/v0.40.21/ollama-darwin.tgz"
OLLAMA_SHA256 = "f6eb3742fafa6ed9bfe337ddcb8047a4fc369bb75f4eb4097761624e19c012ac"
# Its own licence, which its download leaves out
OLLAMA_LICENSE_URL = "https://raw.githubusercontent.com/ollama/ollama/v0.40.21/LICENSE"
OLLAMA_LICENSE_SHA256 = "5934ed2ce0d15154bcdb9c85203210abac0da4314af34081e36df4599f90b226"

# Build tools, besides LEVAx's own requirements.txt
BUILD_TOOLS = ["Nuitka==4.4.1", "dmgbuild==2.0.0"]

MICROPHONE_USE = "LEVAx uses the microphone for dictation and voice mode."
APPLE_EVENTS_USE = "With Mac control on, LEVAx controls apps when you ask, such as quitting an app or playing music."


def step(text):
    print(f"\n==> {text}", flush=True)


def run(command, **kwargs):
    """Runs a command, stopping the build if it fails."""
    print("$ " + " ".join(str(part) for part in command), flush=True)
    return subprocess.run([str(part) for part in command], check=True, **kwargs)


def output(command, **kwargs):
    return subprocess.run([str(part) for part in command], check=True, capture_output=True,
                          text=True, **kwargs).stdout


def source_version():
    text = (ROOT / "levax" / "__init__.py").read_text(encoding="utf-8")
    return re.search(r'__version__ = "([^"]+)"', text).group(1)


def next_version(version):
    """The version after this one: one more in the last number."""
    major, minor, patch = (int(part) for part in version.split("."))
    return f"{major}.{minor}.{patch + 1}"


def save_version(version):
    init = ROOT / "levax" / "__init__.py"
    text = init.read_text(encoding="utf-8")
    init.write_text(re.sub(r'__version__ = "[^"]+"', f'__version__ = "{version}"', text, count=1),
                    encoding="utf-8")


# --- The Python and the tools to build with ---

def download(url, archive, expected):
    """url to archive, unless it's there already; stops the build if it
    doesn't match the expected SHA-256."""
    archive.parent.mkdir(parents=True, exist_ok=True)
    if not archive.exists() or sha256(archive) != expected:
        partial = archive.with_name(archive.name + ".part")
        with urllib.request.urlopen(url) as response, open(partial, "wb") as file:
            shutil.copyfileobj(response, file)
        partial.replace(archive)
    if sha256(archive) != expected:
        archive.unlink()
        sys.exit(f"The download of {archive.name} doesn't match its published SHA-256.")


def build_python():
    """python-build-standalone in build/python, with LEVAx's requirements
    and the build tools installed in it; set up again whenever any of them
    change. Not a virtual environment: Nuitka looks for libpython next to
    the Python it runs on, which a virtual environment doesn't have."""
    home = BUILD / "python"
    python = home / "bin" / "python3"
    wanted = "\n".join([PYTHON_URL, (ROOT / "requirements.txt").read_text(), *BUILD_TOOLS])
    marker = home / "levax-build.txt"
    if marker.exists() and marker.read_text() == wanted:
        return python

    step("Setting up the Python to build with")
    archive = BUILD / "downloads" / PYTHON_URL.rsplit("/", 1)[1].replace("%2B", "+")
    download(PYTHON_URL, archive, PYTHON_SHA256)

    shutil.rmtree(home, ignore_errors=True)
    unpacked = BUILD / "python-unpacking"
    shutil.rmtree(unpacked, ignore_errors=True)
    with tarfile.open(archive) as tar:
        tar.extractall(unpacked, filter="data")
    (unpacked / "python").rename(home)
    unpacked.rmdir()
    run([python, "-m", "pip", "install", "--disable-pip-version-check", "--no-warn-script-location",
         "-r", ROOT / "requirements.txt", *BUILD_TOOLS])
    marker.write_text(wanted)
    return python


# --- What goes into the app ---

def copy_sources(version):
    """The app's files in build/src, with the version number to build."""
    step(f"Copying the sources (version {version})")
    src = BUILD / "src"
    shutil.rmtree(src, ignore_errors=True)
    src.mkdir(parents=True)
    junk = shutil.ignore_patterns("__pycache__", "*.pyc", ".DS_Store")
    shutil.copy2(ROOT / "main.py", src / "main.py")
    shutil.copytree(ROOT / "levax", src / "levax", ignore=junk)
    shutil.copytree(ROOT / "assets", src / "assets", ignore=junk)

    init = src / "levax" / "__init__.py"
    text = init.read_text(encoding="utf-8")
    init.write_text(re.sub(r'__version__ = "[^"]+"', f'__version__ = "{version}"', text),
                    encoding="utf-8")
    return src


ICON_SIZES = [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)]

ICON_SCRIPT = """
import sys
from pathlib import Path
from PySide6.QtCore import Qt
from PySide6.QtGui import QGuiApplication
app = QGuiApplication(sys.argv[:1])
from levax.macos import app_icon_image
image = app_icon_image(Path("assets/LOVAxLOGO.png"))
iconset = Path(sys.argv[1])
for size, scale in %r:
    name = f"icon_{size}x{size}" + ("@2x" if scale == 2 else "") + ".png"
    pixels = size * scale
    image.scaled(pixels, pixels, Qt.AspectRatioMode.IgnoreAspectRatio,
                 Qt.TransformationMode.SmoothTransformation).save(str(iconset / name))
""" % (ICON_SIZES,)


def make_icon(python, src):
    """LEVAx.icns, drawn like the Dock icon when running from source."""
    step("Drawing the app icon")
    iconset = BUILD / "LEVAx.iconset"
    shutil.rmtree(iconset, ignore_errors=True)
    iconset.mkdir()
    run([python, "-c", ICON_SCRIPT, iconset], cwd=src,
        env={**os.environ, "QT_QPA_PLATFORM": "offscreen", "PYTHONPATH": str(src)})
    icns = BUILD / "LEVAx.icns"
    run(["iconutil", "--convert", "icns", "--output", icns, iconset])
    return icns


def unused_qml(python, src):
    """Nuitka options that leave out the QML modules LEVAx doesn't use (Qt
    WebEngine, Qt Quick 3D and more). Qt's qmlimportscanner lists what the
    QML imports, and what that imports. The Qt libraries behind them go in
    prune_libraries."""
    pyside = Path(output([python, "-c", "import PySide6, os; print(os.path.dirname(PySide6.__file__))"]).strip())
    qml = pyside / "Qt" / "qml"
    scan = json.loads(output([pyside / "Qt" / "libexec" / "qmlimportscanner",
                              "-rootPath", src / "levax" / "qml",
                              "-importPath", qml, "-importPath", src / "levax" / "qml"]))
    needed = set()
    for entry in scan:
        path = Path(entry.get("path", ""))
        if entry.get("type") == "module" and path.is_relative_to(qml):
            needed.add(path.relative_to(qml).as_posix())

    def has_module(folder):
        return any(folder.rglob("qmldir"))

    left_out = []

    def visit(folder):
        for child in sorted(p for p in folder.iterdir() if p.is_dir()):
            relative = child.relative_to(qml).as_posix()
            if relative in needed or any(name.startswith(relative + "/") for name in needed):
                visit(child)
            elif has_module(child):  # folders without a module are files of the one above
                left_out.append(relative)

    visit(qml)
    print(f"QML modules used: {len(needed)}; left out: {', '.join(left_out)}")
    options = []
    for relative in left_out:
        options += [f"--noinclude-data-files=PySide6/qml/{relative}",
                    f"--noinclude-dlls=PySide6/qml/{relative}/*"]
    return options


def compile_app(python, src, version, icns):
    step("Compiling LEVAx.app with Nuitka (this takes a while)")
    out = BUILD / "nuitka"
    shutil.rmtree(out, ignore_errors=True)
    command = [
        python, "-m", "nuitka",
        "--mode=app",
        "--assume-yes-for-downloads",
        # The ccache Nuitka downloads is an Intel program: under Rosetta it
        # starts the compiler as Intel too, which then fails to load
        "--disable-cache=ccache",
        "--enable-plugin=pyside6",
        "--include-qt-plugins=qml,multimedia",
        *unused_qml(python, src),
        # Sound goes through macOS's own audio (see levax/app.py), so Qt's
        # FFmpeg backend, and FFmpeg with it, stays out
        "--noinclude-dlls=PySide6/qt-plugins/multimedia/libffmpegmediaplugin.dylib",
        # Reading PDFs as pictures, with Qt PDF behind it
        "--noinclude-dlls=PySide6/qt-plugins/imageformats/libqpdf.dylib",
        "--include-data-dir=levax/qml=levax/qml",
        "--include-data-dir=levax/translations=levax/translations",
        "--include-data-dir=assets=assets",
        f"--macos-app-name={APP_NAME}",
        f"--macos-signed-app-name={BUNDLE_ID}",
        f"--macos-app-version={version}",
        f"--macos-app-macos-min-version={MIN_MACOS}",
        f"--macos-target-arch={ARCH}",
        "--macos-app-category-type=public.app-category.productivity",
        f"--macos-app-icon={icns}",
        f"--macos-app-protected-resource=NSMicrophoneUsageDescription:{MICROPHONE_USE}",
        f"--macos-app-protected-resource=NSAppleEventsUsageDescription:{APPLE_EVENTS_USE}",
        f"--output-dir={out}",
        f"--output-filename={EXECUTABLE}",
        f"--report={BUILD / 'nuitka-report.xml'}",
        "main.py",
    ]
    run(command, cwd=src, env={**os.environ, "MACOSX_DEPLOYMENT_TARGET": MIN_MACOS})
    apps = list(out.glob("*.app"))
    if len(apps) != 1:
        sys.exit(f"Expected one app in {out}, found {apps}")
    app = BUILD / f"{APP_NAME}.app"
    shutil.rmtree(app, ignore_errors=True)
    apps[0].rename(app)
    return app


def add_ollama(app):
    """Puts Ollama in the app, in Contents/Resources/Ollama, where
    levax/models.py runs it from. Its Intel-only code stays out. Ollama's
    files keep Ollama's own signature. The copy in build/ollama is
    the one LEVAx uses when it runs from source."""
    step("Adding Ollama, which runs the models")
    archive = BUILD / "downloads" / f"ollama-{OLLAMA_URL.split('/')[-2]}-darwin.tgz"
    download(OLLAMA_URL, archive, OLLAMA_SHA256)
    folder = BUILD / "ollama"
    shutil.rmtree(folder, ignore_errors=True)
    folder.mkdir(parents=True)
    with tarfile.open(archive) as tar:
        tar.extractall(folder, filter="data")
    for path in list(macho_files(folder)):
        if ARCH not in output(["lipo", "-archs", path]).split():
            path.unlink()
    for path in list(folder.rglob("*")):
        if path.is_symlink() and not path.exists():  # pointed at something that went
            path.unlink()
    if not (folder / "ollama").is_file():
        sys.exit("Ollama's download has no ollama in it.")
    licence = BUILD / "downloads" / "ollama-LICENSE"
    download(OLLAMA_LICENSE_URL, licence, OLLAMA_LICENSE_SHA256)
    shutil.copy(licence, folder / "OLLAMA_LICENSE")
    target = app / "Contents" / "Resources" / "Ollama"
    shutil.rmtree(target, ignore_errors=True)
    run(["ditto", folder, target])
    size = sum(path.stat().st_size for path in target.rglob("*") if path.is_file() and not path.is_symlink())
    print(f"Ollama: {size / 1e6:.0f} MB")


def prune_libraries(python, app):
    """Deletes the Qt libraries nothing in the app loads. Nuitka leaves out
    the QML modules LEVAx doesn't use, but still copies in the libraries
    those would need, such as QtWebEngineCore (225 MB). Only Qt libraries
    go: they are loaded where something links to them, never by name."""
    step("Leaving out the Qt libraries nothing uses")
    pyside = Path(output([python, "-c", "import PySide6, os; print(os.path.dirname(PySide6.__file__))"]).strip())
    qt_libraries = {path.stem for path in (pyside / "Qt" / "lib").glob("*.framework")}
    macos = app / "Contents" / "MacOS"
    binaries = list(macho_files(macos))
    candidates = {path.name for path in binaries if path.parent == macos and path.name in qt_libraries}
    used = set()
    pending = [path for path in binaries if path.parent != macos or path.name not in candidates]
    while pending:
        for line in output(["otool", "-L", pending.pop()]).splitlines()[1:]:
            name = line.strip().split(" (compatibility")[0].removeprefix("@executable_path/")
            if name in candidates and name not in used:
                used.add(name)
                pending.append(macos / name)
    unused = sorted(candidates - used)
    size = sum((macos / name).stat().st_size for name in unused)
    for name in unused:
        (macos / name).unlink()
    print(f"Left out {len(unused)} of {len(candidates)} Qt libraries, {size / 1e6:.0f} MB: {', '.join(unused)}")
    # Sign again: the app's signature lists the files that were there
    run(["codesign", "--force", "--deep", "--sign", "-", app])


# --- Checks ---

def macho_files(app):
    for path in app.rglob("*"):
        if path.is_file() and not path.is_symlink():
            with open(path, "rb") as file:
                magic = file.read(4)
            if magic in (b"\xcf\xfa\xed\xfe", b"\xca\xfe\xba\xbe", b"\xbe\xba\xfe\xca"):
                yield path


def version_tuple(text):
    return tuple(int(part) for part in text.split("."))


def minimum_macos(path):
    """The macOS versions a binary says it needs, one for each architecture
    in it: what its LC_BUILD_VERSION or LC_VERSION_MIN_MACOSX says."""
    found = []
    for command in output(["otool", "-l", path]).split("Load command")[1:]:
        if "cmd LC_BUILD_VERSION" in command:
            match = re.search(r"\n\s*minos (\d+(?:\.\d+)+)", command)
        elif "cmd LC_VERSION_MIN_MACOSX" in command:
            match = re.search(r"\n\s*version (\d+(?:\.\d+)+)", command)
        else:
            continue
        if match:
            found.append(match.group(1))
    return found


# Ollama loads the MLX build the Mac's macOS supports: this one only on
# macOS 26.2 and newer, mlx_metal_v3 (macOS 14 and newer) before that
LOADED_ON_NEWER_MACOS = "Contents/Resources/Ollama/mlx_metal_v4/"


def check_app(app, version):
    """Stops the build if the app isn't self-contained, needs a newer macOS
    than MIN_MACOS, isn't signed properly, or is labelled wrongly."""
    step("Checking the app")
    problems = []

    info = plistlib.loads((app / "Contents" / "Info.plist").read_bytes())
    expected = {"CFBundleIdentifier": BUNDLE_ID, "CFBundleShortVersionString": version,
                "LSMinimumSystemVersion": MIN_MACOS}
    for key, value in expected.items():
        if info.get(key) != value:
            problems.append(f"Info.plist {key} is {info.get(key)!r}, not {value!r}")

    allowed = ("/usr/lib/", "/System/", "@rpath/", "@loader_path/", "@executable_path/")
    newest = (0,)
    count = 0
    for path in macho_files(app):
        count += 1
        own_names = set(output(["otool", "-D", path]).splitlines()[1:])  # a library's own install name
        for line in output(["otool", "-L", path]).splitlines()[1:]:
            dependency = line.strip().split(" (compatibility")[0]
            if dependency in own_names:
                continue
            if dependency and not dependency.endswith(":") and not dependency.startswith(allowed):
                problems.append(f"{path.relative_to(app)} needs {dependency}, outside the app")
        for found in minimum_macos(path):
            if str(path.relative_to(app)).startswith(LOADED_ON_NEWER_MACOS):
                continue
            if version_tuple(found) > version_tuple(MIN_MACOS):
                problems.append(f"{path.relative_to(app)} needs macOS {found}")
            newest = max(newest, version_tuple(found))

    signature = subprocess.run(["codesign", "--verify", "--deep", "--strict", app],
                               capture_output=True, text=True)
    if signature.returncode != 0:
        problems.append("signature: " + signature.stderr.strip())

    size = sum(path.stat().st_size for path in app.rglob("*") if path.is_file() and not path.is_symlink())
    print(f"{count} binaries, the newest macOS any of them needs: "
          f"{'.'.join(map(str, newest))}; size {size / 1e6:.0f} MB")
    if problems:
        sys.exit("The app has problems:\n  " + "\n  ".join(problems[:40]))


# --- The disk image ---

DMG_SETTINGS = """
files = [{app!r}]
symlinks = {{"Applications": "/Applications"}}
icon = {icns!r}
format = "UDZO"
filesystem = "HFS+"
default_view = "icon-view"
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False
window_rect = ((200, 120), ({width}, {height}))
icon_size = {icon_size}
text_size = {text_size}
background = {background!r}
icon_locations = {icons!r}
"""
# The height of a Finder window's title bar (without a toolbar) on macOS 26
TITLE_BAR = 32


def make_background(python):
    """The picture behind the icons, for normal and Retina screens, and where
    the icons go on it."""
    folder = BUILD / "dmg-background"
    shutil.rmtree(folder, ignore_errors=True)
    run([python, ROOT / "tools" / "dmg_background.py", folder],
        env={**os.environ, "QT_QPA_PLATFORM": "offscreen"})
    picture = BUILD / "dmg-background.tiff"
    picture.unlink(missing_ok=True)
    run(["tiffutil", "-cathidpicheck", folder / "background.png", folder / "background@2x.png", "-out", picture])
    return picture, json.loads((folder / "layout.json").read_text())


def make_dmg(python, app, icns, version):
    step("Making the disk image")
    DIST.mkdir(exist_ok=True)
    dmg = DIST / f"{APP_NAME}-{version}-macOS-{ARCH}.dmg"
    dmg.unlink(missing_ok=True)
    background, layout = make_background(python)
    settings = BUILD / "dmg-settings.py"
    settings.write_text(DMG_SETTINGS.format(
        app=str(app), icns=str(icns), background=str(background),
        width=layout["width"], height=layout["visible_height"] + TITLE_BAR,
        icon_size=layout["icon_size"], text_size=layout["text_size"],
        icons={name: tuple(place) for name, place in layout["icons"].items()}))
    run([python, "-m", "dmgbuild", "-s", settings, APP_NAME, dmg])
    run(["hdiutil", "verify", dmg], stdout=subprocess.DEVNULL)

    # Open it as the user would, and check what's inside
    mount = BUILD / "dmg-check"
    shutil.rmtree(mount, ignore_errors=True)
    mount.mkdir()
    run(["hdiutil", "attach", "-nobrowse", "-noautoopen", "-readonly", "-mountpoint", mount, dmg],
        stdout=subprocess.DEVNULL)
    try:
        inside = sorted(path.name for path in mount.iterdir() if not path.name.startswith("."))
        applications = mount / "Applications"
        if inside != ["Applications", f"{APP_NAME}.app"] or os.readlink(applications) != "/Applications":
            sys.exit(f"The disk image holds {inside}, not LEVAx and a link to Applications")
        run(["codesign", "--verify", "--deep", "--strict", mount / f"{APP_NAME}.app"])
    finally:
        run(["hdiutil", "detach", mount], stdout=subprocess.DEVNULL)
    return dmg


def sha256(path):
    digest = hashlib.sha256()
    with open(path, "rb") as file:
        for block in iter(lambda: file.read(1 << 20), b""):
            digest.update(block)
    return digest.hexdigest()


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    which = parser.add_mutually_exclusive_group()
    which.add_argument("--next", action="store_true",
                       help="build the next version in order (0.1.0, 0.1.1, 0.1.2...), saving it in "
                            "levax/__init__.py first")
    which.add_argument("--version",
                       help="the version number to build, for testing (default: the one in levax/__init__.py)")
    parser.add_argument("--no-dmg", action="store_true", help="only build LEVAx.app")
    args = parser.parse_args()
    if sys.platform != "darwin":
        sys.exit("This builds the macOS app, on macOS.")
    current = source_version()
    if args.version and not re.fullmatch(r"\d+\.\d+\.\d+", args.version):
        sys.exit(f"Use a version such as 1.2.3, not {args.version!r}.")
    if args.version and version_tuple(args.version) < version_tuple(current):
        sys.exit(f"Versions only go forward: {args.version} comes before {current}, the one in levax/__init__.py.")
    if args.next:
        args.version = next_version(current)
        save_version(args.version)
        print(f"Version {current} → {args.version} (saved in levax/__init__.py)")
    args.version = args.version or current

    python = build_python()
    src = copy_sources(args.version)
    icns = make_icon(python, src)
    app = compile_app(python, src, args.version, icns)
    add_ollama(app)
    prune_libraries(python, app)
    check_app(app, args.version)
    print(f"\nBuilt {app}")
    if not args.no_dmg:
        dmg = make_dmg(python, app, icns, args.version)
        print(f"\nBuilt {dmg}\n  {dmg.stat().st_size / 1e6:.0f} MB, SHA-256 {sha256(dmg)}")


if __name__ == "__main__":
    main()
