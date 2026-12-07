"""Check the translations in levax/translations against the interface.

Every id the QML uses must be in en.json, and every language must have
every id of en.json, with the same %1-style placeholders. Prints what is
wrong; exits with 1 if anything is.

    python check_translations.py
"""

import json
import re
import sys
from pathlib import Path

from levax.i18n import LANGUAGES, TRANSLATION_DIR

ROOT = Path(__file__).resolve().parent
QML_DIR = ROOT / "levax" / "qml" / "LEVAx"
# Ids the QML puts together while running, so a search for qsTrId("...") misses them
BUILT_IDS = {f"color-{name}" for name in
             ("blue", "green", "orange", "pink", "purple", "teal", "yellow", "gray")}


def placeholders(text: str) -> list[str]:
    return sorted(re.findall(r"%\d", text))


def main() -> int:
    problems = []
    english = json.loads((TRANSLATION_DIR / "en.json").read_text(encoding="utf-8"))
    used = BUILT_IDS.copy()
    for path in QML_DIR.glob("*.qml"):
        used.update(re.findall(r'qsTrId\("([^"]+)"\)', path.read_text(encoding="utf-8")))
    problems += [f"en.json: no text for {id_}, used in the QML" for id_ in sorted(used - english.keys())]
    problems += [f"en.json: {id_} is not used" for id_ in sorted(english.keys() - used)]

    for code, _, english_name in LANGUAGES:
        path = TRANSLATION_DIR / f"{code}.json"
        if not path.exists():
            problems.append(f"{path.name}: missing ({english_name})")
            continue
        try:
            texts = json.loads(path.read_text(encoding="utf-8"))
        except ValueError as error:
            problems.append(f"{path.name}: not valid JSON: {error}")
            continue
        for id_ in sorted(english.keys() - texts.keys()):
            problems.append(f"{path.name}: no text for {id_}")
        for id_ in sorted(texts.keys() - english.keys()):
            problems.append(f"{path.name}: {id_} is not in en.json")
        for id_, text in texts.items():
            if id_ in english and placeholders(text) != placeholders(english[id_]):
                problems.append(f"{path.name}: {id_} needs the placeholders "
                                f"{placeholders(english[id_])}: {text!r}")
            if not str(text).strip():
                problems.append(f"{path.name}: {id_} is empty")

    for problem in problems:
        print(problem)
    print(f"{len(LANGUAGES)} languages, {len(english)} texts each: "
          + ("all present" if not problems else f"{len(problems)} problems"))
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
