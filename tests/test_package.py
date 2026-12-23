"""Checks the package: plugin id, translation domain and complete translations."""

import gettext
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LOCALE = ROOT / "contents" / "locale"
PLUGIN = json.loads((ROOT / "metadata.json").read_text(encoding="utf-8"))["KPlugin"]
DOMAIN = f"plasma_applet_{PLUGIN['Id']}"
LANGS = sorted(po.stem for po in (ROOT / "translate").glob("*.po"))

# First argument of i18n("…"), e.g. i18n("Shuffle").
I18N = re.compile(r'\bi18n\(\s*("(?:[^"\\]|\\.)*")')


def source_texts():
    """All texts the QML files mark for translation."""
    files = (ROOT / "contents").rglob("*.qml")
    return {json.loads(m) for f in files for m in I18N.findall(f.read_text(encoding="utf-8"))}


class Package(unittest.TestCase):
    def test_german_exists(self):
        self.assertIn("de", LANGS)

    def test_catalogs_use_plugin_id(self):
        # Plasma looks for plasma_applet_<Id>.mo; another name shows English texts.
        found = {mo.relative_to(LOCALE).as_posix() for mo in LOCALE.rglob("*.mo")}
        self.assertEqual(found, {f"{lang}/LC_MESSAGES/{DOMAIN}.mo" for lang in LANGS})

    def test_every_text_is_translated(self):
        texts = source_texts()
        self.assertTrue(texts)

        for lang in LANGS:
            catalog = gettext.translation(DOMAIN, LOCALE, [lang])._catalog
            with self.subTest(lang=lang):
                self.assertEqual(sorted(t for t in texts if not catalog.get(t)), [])

    def test_name_is_translated(self):
        for lang in LANGS:
            with self.subTest(lang=lang):
                self.assertIn(f"Name[{lang}]", PLUGIN)
                self.assertIn(f"Description[{lang}]", PLUGIN)


if __name__ == "__main__":
    unittest.main()
