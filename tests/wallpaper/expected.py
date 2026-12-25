#!/usr/bin/env python3
"""Writes what gettext makes of every text, for tst_texts.qml to compare. Run: expected.py FILE"""

import gettext
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
# One of each plural form any of the languages has
NUMBERS = (0, 1, 2, 5, 21)


def expected(language, texts):
    """[text, plural or null, [gettext's answer for each number]] of every text"""
    mo = next((ROOT / "contents" / "locale" / language).rglob("*.mo"))
    with mo.open("rb") as file:
        catalog = gettext.GNUTranslations(file)
    for source, text in texts.items():
        if isinstance(text, dict):
            many = text["plural"]
            yield [source, many, [catalog.ngettext(source, many, n) for n in NUMBERS]]
        else:
            yield [source, None, [catalog.gettext(source)]]


if __name__ == "__main__":
    languages = json.loads((ROOT / "translate" / "translations.json").read_text(encoding="utf-8"))
    answers = {code: list(expected(code, texts)) for code, texts in languages.items()}
    Path(sys.argv[1]).write_text(
        f".pragma library\nconst NUMBERS = {list(NUMBERS)};\n"
        f"const LANGUAGES = {json.dumps(answers, ensure_ascii=False)};\n", encoding="utf-8")
