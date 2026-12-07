"""The Mac control plugin: lets the model do things on the user's Mac when
they ask, such as opening and quitting apps, through Ollama's tool calls.

Each tool is a small, safe action. Nothing here deletes files, runs commands
the model writes, or shuts the Mac down. Controlling another app (quitting
it, playing music, dark mode) goes through Apple events, which macOS asks
the user to allow the first time.
"""

import asyncio
import difflib
import platform
import re
import shutil
import sys
import time
import urllib.parse
from pathlib import Path

from PySide6.QtCore import Property, QObject, QSettings, Signal, Slot

ON_KEY = "plugins/computer"  # the Mac control plugin is on
APP_FOLDERS = [Path("/Applications"), Path("/Applications/Utilities"), Path("/System/Applications"),
               Path("/System/Applications/Utilities"), Path.home() / "Applications",
               Path("/System/Library/CoreServices/Applications")]
FINDER = Path("/System/Library/CoreServices/Finder.app")
# What people call some apps
ALIASES = {
    "vs code": "Visual Studio Code", "vscode": "Visual Studio Code", "visual studio": "Visual Studio Code",
    "chrome": "Google Chrome", "google": "Google Chrome", "edge": "Microsoft Edge",
    "word": "Microsoft Word", "excel": "Microsoft Excel", "powerpoint": "Microsoft PowerPoint",
    "outlook": "Microsoft Outlook", "teams": "Microsoft Teams", "settings": "System Settings",
    "system preferences": "System Settings", "preferences": "System Settings",
    "files": "Finder", "file manager": "Finder", "itunes": "Music", "apple music": "Music",
    "appstore": "App Store", "facetime": "FaceTime", "quicktime": "QuickTime Player",
    "activity monitor": "Activity Monitor", "task manager": "Activity Monitor",
}
SEARCH_URL = "https://www.google.com/search?q="
SOUND = "/System/Library/Sounds/Glass.aiff"
TIMEOUT = 60  # seconds; macOS waits for the user to allow controlling an app
MAX_FOUND = 12

INSTRUCTIONS = (" You can do things on the user's Mac with your tools: open and quit apps, open websites, "
                "files and folders, find files, change the volume, control music, take screenshots, switch "
                "dark mode, set timers and check the time and battery. Use a tool only when the user asks "
                "for that, and never say you did something unless the tool says it worked. After using one, "
                "say in a short sentence what you did. Don't name the tools or show how you call them.")


def _tool(name: str, description: str, properties: dict | None = None, required: list | None = None) -> dict:
    return {"type": "function", "function": {
        "name": name, "description": description,
        "parameters": {"type": "object", "properties": properties or {}, "required": required or []}}}


TOOLS = [
    _tool("open_app", "Opens an app on the Mac, or brings it to the front if it is open.",
          {"name": {"type": "string", "description": "The app's name, such as Safari or Notes"}}, ["name"]),
    _tool("quit_app", "Quits an app that is open on the Mac.",
          {"name": {"type": "string", "description": "The app's name"}}, ["name"]),
    _tool("list_open_apps", "Lists the apps open on the Mac now."),
    _tool("open_website", "Opens a website in the web browser.",
          {"url": {"type": "string", "description": "The address, such as youtube.com"}}, ["url"]),
    _tool("search_web", "Searches the web in the browser.",
          {"query": {"type": "string", "description": "What to search for"}}, ["query"]),
    _tool("open_path", "Opens a file or folder on the Mac, such as ~/Downloads, ~/Documents or ~/Desktop.",
          {"path": {"type": "string", "description": "The file's or folder's path"}}, ["path"]),
    _tool("find_files", "Finds files and folders on the Mac by name. Gives their paths.",
          {"name": {"type": "string", "description": "All or part of the name"}}, ["name"]),
    _tool("set_volume", "Sets the Mac's sound volume.",
          {"percent": {"type": "integer", "description": "0 to 100"}}, ["percent"]),
    _tool("mute_sound", "Mutes the Mac's sound, or turns it back on.",
          {"mute": {"type": "boolean", "description": "true to mute, false to turn the sound back on"}},
          ["mute"]),
    _tool("control_music", "Plays, pauses or skips music in Music or Spotify.",
          {"action": {"type": "string", "enum": ["play", "pause", "next", "previous"]}}, ["action"]),
    _tool("mac_status", "Tells the time, date, battery, volume and free storage of the Mac."),
    _tool("take_screenshot", "Takes a screenshot of the whole screen and saves it on the Desktop."),
    _tool("set_dark_mode", "Turns the Mac's dark mode on or off.",
          {"on": {"type": "boolean", "description": "true for dark, false for light"}}, ["on"]),
    _tool("set_timer", "Sets a timer. LEVAx tells the user when the time is up.",
          {"minutes": {"type": "number", "description": "How long, in minutes"},
           "label": {"type": "string", "description": "What it is for, if the user said"}}, ["minutes"]),
    _tool("turn_screen_off", "Turns the screen off now, which also locks the Mac if it asks for a password "
                             "after sleep."),
]


def log(text: str) -> None:
    print(f"LEVAx Mac control: {text}", file=sys.stderr)


def _plain(name: str) -> str:
    """A name to compare: lower case, without "the", "app" or ".app"."""
    name = name.lower().strip().removesuffix(".app")
    name = re.sub(r"^(the )|( app)$|[\"'`]", "", name)
    return re.sub(r"\s+", " ", name).strip()


def installed_apps() -> dict[str, Path]:
    """The apps on the Mac, by name."""
    apps = {"Finder": FINDER}
    for folder in APP_FOLDERS:
        try:
            for path in folder.iterdir():
                if path.suffix == ".app":
                    apps.setdefault(path.stem, path)
                elif path.is_dir() and not path.name.startswith("."):
                    # Some apps are in a folder of their own, such as /Applications/Adobe Photoshop/
                    for inner in path.glob("*.app"):
                        apps.setdefault(inner.stem, inner)
        except OSError:
            continue
    return apps


def find_app(query: str, names: list[str]) -> str | None:
    """The name of the app among names that query means, or None."""
    wanted = _plain(query)
    if not wanted:
        return None
    plain = {_plain(name): name for name in names}
    alias = ALIASES.get(wanted)
    if alias and _plain(alias) in plain:
        return plain[_plain(alias)]
    if wanted in plain:
        return plain[wanted]
    starting = sorted((name for name in plain if name.startswith(wanted)), key=len)
    if starting:
        return plain[starting[0]]
    words = set(wanted.split())
    containing = sorted((name for name in plain if wanted in name or (len(name) > 3 and name in wanted)
                         or words <= set(name.split())), key=len)
    if containing:
        return plain[containing[0]]
    close = difflib.get_close_matches(wanted, list(plain), n=1, cutoff=0.75)
    return plain[close[0]] if close else None


async def _run(*command: str) -> tuple[int, str]:
    """Runs a program: its exit code, and what it printed (its errors, if
    it failed)."""
    process = await asyncio.create_subprocess_exec(
        *command, stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.PIPE)
    try:
        output, errors = await asyncio.wait_for(process.communicate(), TIMEOUT)
    except TimeoutError:
        process.kill()
        return 1, "it took too long"
    if process.returncode != 0 and errors.strip():
        output = errors
    return process.returncode, output.decode("utf-8", "replace").strip()


async def _apple_script(script: str) -> tuple[int, str]:
    return await _run("osascript", "-e", script)


def _quoted(text: str) -> str:
    return '"' + text.replace("\\", "\\\\").replace('"', '\\"') + '"'


def _not_allowed(output: str, app: str) -> str | None:
    if "-1743" in output or "not allowed" in output.lower() or "not authorized" in output.lower():
        return (f"macOS didn't allow LEVAx to control {app}. The user can allow it in System Settings > "
                f"Privacy & Security > Automation.")
    return None


class Computer(QObject):
    """For the interface: the plugin's switch, and the timers set."""

    changed = Signal()
    timerDone = Signal(str, str, float)  # the chat it was set in, its label, its minutes

    def __init__(self, parent=None):
        super().__init__(parent)
        self._on = QSettings().value(ON_KEY, False, bool)
        self._timers: set[asyncio.TimerHandle] = set()

    @Property(bool, notify=changed)
    def on(self):
        return self._on

    @Slot(bool)
    def setOn(self, on: bool) -> None:
        if on != self._on:
            self._on = on
            QSettings().setValue(ON_KEY, on)
            self.changed.emit()

    @property
    def tools(self) -> list[dict]:
        return TOOLS

    async def run(self, name: str, arguments: dict, chat_id: str) -> tuple[str, dict | None]:
        """Does what a tool call asks: what to tell the model, and what was
        done, for the chat ({"kind", "detail"}), or None if nothing was."""
        action = getattr(self, f"_{name}", None)
        if name not in {tool["function"]["name"] for tool in TOOLS} or action is None:
            return f"There is no tool called {name}.", None
        if not isinstance(arguments, dict):
            arguments = {}
        # Small models sometimes put the value in a copy of the tool's description
        arguments = {key: next((value[field] for field in ("value", "description", "default") if field in value), "")
                     if isinstance(value, dict) else value for key, value in arguments.items()}
        try:
            return await action(chat_id=chat_id, **{key: value for key, value in arguments.items()
                                                    if isinstance(key, str) and key.isidentifier()})
        except TypeError as error:
            return f"Wrong arguments for {name}: {error}", None
        except Exception as error:  # whatever it was, tell the model it didn't work
            log(f"{name} failed: {error!r}")
            return f"That didn't work: {error}", None

    # The tools

    async def _open_app(self, name="", chat_id=""):
        if not str(name).strip():
            return "Which app? The name is missing.", None
        apps = installed_apps()
        found = find_app(str(name), list(apps))
        if found is None:
            return f"There is no app called {name} on this Mac.", None
        code, output = await _run("open", "-a", str(apps[found]))
        if code != 0:
            return f"{found} didn't open: {output}", None
        return f"{found} is open.", {"kind": "opened", "detail": found}

    async def _quit_app(self, name="", chat_id=""):
        if not str(name).strip():
            return "Which app? The name is missing.", None
        running = self._running_apps()
        found = find_app(str(name), list(running))
        if found is None:
            return f"No app called {name} is open. Open apps: {', '.join(sorted(running)) or 'none'}.", None
        if found == "Finder":
            return "Finder can't be quit.", None
        code, output = await _apple_script(f"tell application {_quoted(str(running[found]))} to quit")
        if code != 0:
            return _not_allowed(output, found) or f"{found} didn't quit: {output}", None
        return f"{found} quit.", {"kind": "quit", "detail": found}

    async def _list_open_apps(self, chat_id=""):
        running = sorted(self._running_apps())
        return f"Open apps: {', '.join(running) or 'none'}.", {"kind": "apps", "detail": ""}

    async def _open_website(self, url="", chat_id=""):
        url = str(url).strip()
        if not url:
            return "No address given.", None
        if not re.match(r"^https?://", url, re.IGNORECASE):
            url = "https://" + url.removeprefix("//")
        host = urllib.parse.urlparse(url).hostname or ""
        if not host or " " in host:
            return f"{url} isn't a web address.", None
        code, output = await _run("open", url)
        if code != 0:
            return f"The website didn't open: {output}", None
        return f"{url} is open in the browser.", {"kind": "opened", "detail": host.removeprefix("www.")}

    async def _search_web(self, query="", chat_id=""):
        query = str(query).strip()
        if not query:
            return "Nothing to search for.", None
        code, output = await _run("open", SEARCH_URL + urllib.parse.quote_plus(query))
        if code != 0:
            return f"The search didn't open: {output}", None
        return f"The search for {query} is open in the browser.", {"kind": "searched", "detail": query}

    async def _open_path(self, path="", chat_id=""):
        target = Path(str(path).strip()).expanduser()
        if not str(path).strip() or not target.exists():
            return f"There is nothing at {path}.", None
        code, output = await _run("open", str(target))
        if code != 0:
            return f"{target.name} didn't open: {output}", None
        return f"{target} is open.", {"kind": "opened", "detail": target.name or str(target)}

    async def _find_files(self, name="", chat_id=""):
        name = str(name).strip()
        if not name:
            return "No name given.", None
        code, output = await _run("mdfind", "-onlyin", str(Path.home()), "-name", name)
        library = str(Path.home() / "Library")
        found = sorted((line for line in output.splitlines() if line.startswith("/")
                        and not line.startswith(library) and "/." not in line
                        and not re.search(r"/(site-packages|node_modules|build|dist|venv)/", line)),
                       key=lambda line: line.count("/"))[:MAX_FOUND]
        if code != 0 or not found:
            return f"No files named like {name} were found.", {"kind": "found", "detail": name}
        return "Found:\n" + "\n".join(found), {"kind": "found", "detail": name}

    async def _set_volume(self, percent=None, chat_id=""):
        if percent is None:
            return "The volume percent is missing.", None
        try:
            percent = max(0, min(100, round(float(percent))))
        except (TypeError, ValueError):
            return f"{percent} isn't a number.", None
        code, output = await _apple_script(f"set volume output volume {percent} without output muted")
        if code != 0:
            return f"The volume didn't change: {output}", None
        return f"The volume is {percent}%.", {"kind": "volume", "detail": str(percent)}

    async def _mute_sound(self, mute=True, chat_id=""):
        mute = mute not in (False, "false", "False", 0)
        code, output = await _apple_script(f"set volume {'with' if mute else 'without'} output muted")
        if code != 0:
            return f"That didn't work: {output}", None
        return ("The sound is muted." if mute else "The sound is on."), {"kind": "muted" if mute else "unmuted",
                                                                          "detail": ""}

    async def _control_music(self, action="", chat_id=""):
        verbs = {"play": "play", "pause": "pause", "next": "next track", "previous": "previous track"}
        if action not in verbs:
            return f"{action} isn't play, pause, next or previous.", None
        player = "Spotify" if "Spotify" in self._running_apps() else "Music"
        code, output = await _apple_script(f"tell application {_quoted(player)} to {verbs[action]}")
        if code != 0:
            return _not_allowed(output, player) or f"That didn't work: {output}", None
        return f"{player}: {action} done.", {"kind": action, "detail": player}

    async def _mac_status(self, chat_id=""):
        now = time.localtime()
        parts = [time.strftime("It is %A, %d %B %Y, %H:%M.", now)]
        code, battery = await _run("pmset", "-g", "batt")
        match = re.search(r"(\d+)%;\s*([^;]+);\s*([^\s]+)?", battery)
        if code == 0 and match:
            state = match.group(2).strip()
            remaining = match.group(3) or ""
            line = f"Battery: {match.group(1)}%, {state}"
            if re.match(r"\d+:\d+", remaining):
                line += f", {remaining} left"
            parts.append(line + ".")
        code, volume = await _apple_script("set s to get volume settings\n"
                                           "return (output volume of s as text) & \",\" & (output muted of s as text)")
        if code == 0 and "," in volume:
            level, muted = volume.split(",", 1)
            parts.append(f"Volume: {level}%{' (muted)' if muted.strip() == 'true' else ''}.")
        disk = shutil.disk_usage("/")
        parts.append(f"Free storage: {disk.free / 1e9:.0f} GB of {disk.total / 1e9:.0f} GB.")
        parts.append(f"macOS {platform.mac_ver()[0]}.")
        return " ".join(parts), {"kind": "status", "detail": ""}

    async def _take_screenshot(self, chat_id=""):
        path = Path.home() / "Desktop" / time.strftime("Screenshot %Y-%m-%d at %H.%M.%S.png")
        code, output = await _run("screencapture", "-x", str(path))
        if code != 0 or not path.exists():
            return f"The screenshot didn't work: {output}", None
        return f"The screenshot is saved at {path}.", {"kind": "screenshot", "detail": path.name}

    async def _set_dark_mode(self, on=True, chat_id=""):
        on = on not in (False, "false", "False", 0)
        code, output = await _apple_script('tell application "System Events" to tell appearance preferences '
                                           f'to set dark mode to {"true" if on else "false"}')
        if code != 0:
            return _not_allowed(output, "System Events") or f"That didn't work: {output}", None
        return f"Dark mode is {'on' if on else 'off'}.", {"kind": "dark-on" if on else "dark-off", "detail": ""}

    async def _set_timer(self, minutes=None, label="", chat_id=""):
        if minutes is None:
            return "How many minutes? The time is missing.", None
        try:
            minutes = float(minutes)
        except (TypeError, ValueError):
            return f"{minutes} isn't a number.", None
        if not 0 < minutes <= 24 * 60:
            return "A timer can be from a few seconds to 24 hours.", None
        label = str(label or "").strip()[:80]
        loop = asyncio.get_running_loop()

        def done():
            self._timers.discard(handle)
            asyncio.ensure_future(_run("afplay", SOUND))
            self.timerDone.emit(chat_id, label, minutes)

        handle = loop.call_later(minutes * 60, done)
        self._timers.add(handle)
        shown = f"{minutes:g}"
        return (f"A timer for {shown} minutes is set{f' ({label})' if label else ''}. LEVAx will tell the user "
                f"when it is up."), {"kind": "timer", "detail": shown}

    async def _turn_screen_off(self, chat_id=""):
        code, output = await _run("pmset", "displaysleepnow")
        if code != 0:
            return f"That didn't work: {output}", None
        return "The screen is off.", {"kind": "screen-off", "detail": ""}

    # Helpers

    def _running_apps(self) -> dict[str, Path]:
        """The apps open now, by name: the installed apps that have a
        process running."""
        import subprocess
        try:
            output = subprocess.run(["ps", "-axo", "comm="], capture_output=True, text=True, timeout=10).stdout
        except (OSError, subprocess.SubprocessError):
            return {}
        bundles = {match.group(1) for match in re.finditer(r"^(/.*?\.app)/Contents/MacOS/", output, re.MULTILINE)}
        own = next((parent for parent in Path(sys.executable).resolve().parents if parent.suffix == ".app"), None)
        return {name: path for name, path in installed_apps().items()
                if str(path) in bundles and path != own}

    def stop(self) -> None:
        """When LEVAx quits."""
        for handle in self._timers:
            handle.cancel()
        self._timers.clear()
