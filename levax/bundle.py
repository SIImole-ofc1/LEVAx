"""The installed app: where LEVAx.app is, and whether it may change itself
there (for updates, and for Delete LEVAx)."""

import os
import sys
from pathlib import Path

# tools/build_macos.py gives the app this identifier
BUNDLE_ID = "com.levax.LEVAx"


def installed_bundle() -> Path | None:
    """The LEVAx.app this copy runs from, or None when it runs from source
    (or on another system than macOS)."""
    if sys.platform != "darwin":
        return None
    from Foundation import NSBundle

    bundle = NSBundle.mainBundle()
    if bundle is None or bundle.bundleIdentifier() != BUNDLE_ID:
        return None
    return Path(bundle.bundlePath())


def can_change(bundle: Path) -> bool:
    """Whether LEVAx can replace or remove itself where it is. Not when it
    runs from its disk image, nor from the hidden copy macOS runs a
    downloaded app from until it is moved (App Translocation), nor from a
    folder the user may not change."""
    if "/AppTranslocation/" in str(bundle):
        return False
    return os.access(bundle.parent, os.W_OK) and os.access(bundle, os.W_OK)
