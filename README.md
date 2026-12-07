<p align="center">
  <img src="assets/LOVAxLOGO.png" alt="LEVAx logo" width="160">
</p>

<h1 align="center">LEVAx</h1>

## Development setup

Needs Python 3.11 or newer (developed on 3.15).

```sh
python3.15 -m venv .venv
.venv/bin/pip install -r requirements-dev.txt
```

## Run

```sh
.venv/bin/python main.py
```

To try changes without touching your own chats and settings, run it with
`LEVAX_TEST=1`: LEVAx then keeps its data and settings in Qt's test folder,
`~/.qttest`. `LEVAX_MODELS=<folder>` points it at another models folder.

## AI models

Settings > Models lists the models downloaded, and those LEVAx can run on this
Mac, marks the one that suits it best, and downloads a model only when you
press Download. The models downloaded appear in the picker next to the message
box; those that can't chat (such as an embedding model) show there dimmed.

Models marked "Sees images" read the pictures attached to a message (LEVAx
sends them at most 1024 pixels across). Text files attached (code, notes,
tables) go to every model as text.

So that a model doesn't slow the whole Mac down, LEVAx keeps one in memory at a
time and caps how much of a chat it reads at once: 8,192 tokens on a Mac with
8 GB, 16,384 with 16 GB, 32,768 with more. A model unloads after 2 minutes
without use on an 8 GB Mac (5 or 10 minutes with more memory).

The models run in Ollama, which comes inside LEVAx.app: there's nothing else to
install. LEVAx starts its own Ollama when it first needs it, on a port of its
own, and stops it when LEVAx quits. Models go in
`~/Library/Application Support/LEVAx/LEVAx/Models`, and Ollama's log in
`~/Library/Logs/LEVAx/ollama.log`. An Ollama installed separately is left alone.

Run from source, LEVAx uses the Ollama the build unpacked in `build/ollama`,
or else one installed on the Mac.

## Build the Mac app

```sh
.venv/bin/python tools/build_macos.py
```

This builds the version in `levax/__init__.py` as `build/LEVAx.app` and
`dist/LEVAx-<version>-macOS-arm64.dmg`, the disk image to share: open it and
drag LEVAx to Applications. The first build downloads its own Python and build
tools into `build/python`, and Ollama 0.40.21 into `build/ollama`, and needs
Xcode's command line tools (`xcode-select --install`).

The app runs on Macs with Apple silicon and macOS 26 or newer.

Versions go up one at a time: 0.1.0, then 0.1.1, then 0.1.2, and so on.
`--next` builds the next one and saves it in `levax/__init__.py`.
`--no-dmg` builds only the app.

## Release an update

Check for Updates in Settings reads the newest release of this repository on
GitHub, so the repository must be public for LEVAx to see it.

1. Build the next version: `.venv/bin/python tools/build_macos.py --next`
2. Publish it, with the tag `v` + the version and the disk image attached
   under the name the build gave it:

   ```sh
   gh release create v0.1.1 dist/LEVAx-0.1.1-macOS-arm64.dmg --title "LEVAx 0.1.1" --notes "What changed"
   ```

The notes show under "What's new" when LEVAx offers the update. LEVAx checks
that the download matches the release's SHA-256, that it is signed and that
it holds the version of the tag before it installs it, and installs the newest
release directly, whichever version it is on.

LEVAx is signed without an Apple Developer ID. So the first time someone opens
a LEVAx they downloaded in a browser, macOS stops it: they open System Settings
→ Privacy & Security and click Open Anyway. Updates LEVAx installs itself
don't ask again.
