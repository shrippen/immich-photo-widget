"""Checks the wallpaper: it shares files and settings with the widget, and its package."""

import json
import re
import shutil
import subprocess
import tempfile
import unittest
import xml.etree.ElementTree as ET
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OWN = ROOT / "wallpaper"
KCFG = "{http://www.kde.org/standards/kcfg/1.0}"
# What the wallpaper starts with other than the widget: calmer, nothing written on it, and every
# photo, not the newest 30.
OWN_DEFAULTS = {"slideshowInterval": "60", "showDateAndPlace": "false", "useAllPhotos": "true"}
# Settings of the widget's look alone
WIDGET_ONLY = {"frameStyle", "widgetOpacity", "showPeople"}
# Fixed there, see FixedSettings.js: a setting nobody can reach would be a riddle.
NOT_CHOSEN = {"refreshInterval", "photoCount", "shufflePhotos", "dailyResetHour"}
# Written by the wallpaper itself: the settings page must not write it back.
NOT_ON_THE_PAGE = {"hiddenPhotos"}


def plugin(folder):
    return json.loads((folder / "metadata.json").read_text(encoding="utf-8"))["KPlugin"]


def settings(folder):
    """{ name: (type, default) } of a main.xml"""
    entries = ET.parse(folder / "contents" / "config" / "main.xml").iter(f"{KCFG}entry")
    return {e.get("name"): (e.get("type"), e.findtext(f"{KCFG}default")) for e in entries}


class Wallpaper(unittest.TestCase):
    def test_same_version(self):
        self.assertEqual(plugin(OWN)["Version"], plugin(ROOT)["Version"])

    def test_name_is_translated(self):
        widget = {key for key in plugin(ROOT) if "[" in key}
        self.assertEqual({key for key in plugin(OWN) if "[" in key}, widget)

    def test_settings_of_the_widget(self):
        widget, own = settings(ROOT), settings(OWN)
        self.assertEqual(set(own), set(widget) - WIDGET_ONLY - NOT_CHOSEN)
        for name, (kind, default) in own.items():
            with self.subTest(setting=name):
                self.assertEqual(kind, widget[name][0])
                self.assertEqual(default, OWN_DEFAULTS.get(name, widget[name][1]))

    def test_fixed_as_in_the_widget(self):
        code = (ROOT / "contents" / "ui" / "FixedSettings.js").read_text(encoding="utf-8")
        fixed = dict(re.findall(r"^    (\w+): (\w+)", code, re.M))
        self.assertEqual(fixed, {name: settings(ROOT)[name][1] for name in NOT_CHOSEN})

    def test_page_declares_all(self):
        code = (OWN / "contents" / "ui" / "config.qml").read_text(encoding="utf-8")
        declared = set(re.findall(r"\bproperty\s+\w+\s+cfg_(\w+)", code))
        wanted = set(settings(OWN)) - NOT_ON_THE_PAGE
        self.assertEqual(declared, wanted | {f"{name}Default" for name in wanted})


class PackageScript(unittest.TestCase):
    """scripts/package-wallpaper.py packs what is committed."""

    @classmethod
    def setUpClass(cls):
        folder = tempfile.TemporaryDirectory()
        cls.addClassCleanup(folder.cleanup)
        copy = Path(folder.name) / "copy"
        subprocess.run(["git", "clone", "-q", "--no-hardlinks", ROOT, copy], check=True)
        shutil.copy(ROOT / "scripts" / "package-wallpaper.py", copy / "scripts")
        (copy / "wallpaper" / "contents" / "stray.txt").touch()
        done = subprocess.run([copy / "scripts" / "package-wallpaper.py"], check=True,
                              capture_output=True, text=True)
        cls.path = Path(done.stdout.strip())
        with zipfile.ZipFile(cls.path) as package:
            cls.files = {name: package.read(name) for name in package.namelist() if not name.endswith("/")}

    def test_name(self):
        self.assertEqual(self.path.name, f"{plugin(OWN)['Id']}-{plugin(OWN)['Version']}.zip")

    def test_holds_what_it_needs_only(self):
        ui = {name.removeprefix("contents/ui/") for name in self.files if name.startswith("contents/ui/")}
        self.assertLessEqual({"main.qml", "config.qml", "PhotoFeed.qml", "KeyStore.qml", "LockWatch.qml",
                              "Database.js", "Kante/qmldir"}, ui)
        self.assertEqual({"PhotoWidget.qml", "LargeWindow.qml", "configConnection.qml",
                          "Kante/KanteUpdateCheck.qml"} & ui, set())
        self.assertNotIn("contents/stray.txt", self.files)

    def test_no_update_check(self):
        for name, data in self.files.items():
            with self.subTest(file=name):
                self.assertNotIn(b"KanteUpdateCheck", data)

    def code(self):
        """{ name: text } of the packed QML files"""
        return {name: data.decode() for name, data in self.files.items() if name.endswith(".qml")}

    def test_every_call_goes_to_the_texts(self):
        calls = 0
        for name, code in self.code().items():
            with self.subTest(file=name):
                self.assertNotRegex(code, r"(?<![\w.])i18n\w*\(")
                used = set(re.findall(r"\bTexts\.(\w+)\(", code))
                self.assertLessEqual(used, {"i18n", "i18nc", "i18np"})
                self.assertEqual(bool(used), 'import "Texts.js" as Texts\n' in code)
                calls += len(used)
        self.assertGreater(calls, 0)
        # Nothing reads a catalog.
        self.assertEqual([name for name in self.files if name.endswith(".mo")], [])

    def test_no_text_is_missing(self):
        literal = r'"((?:[^"\\]|\\.)*)"'
        wanted = set()
        for code in self.code().values():
            wanted.update(re.findall(rf"\bTexts\.i18np?\(\s*{literal}", code))
            wanted.update(re.findall(rf"\bTexts\.i18nc\(\s*{literal}\s*,\s*{literal}", code))
        wanted = {json.loads(f'"{w if isinstance(w, str) else w[1]}"') for w in wanted}
        tables = self.files["contents/ui/TextTables.js"].decode()
        texts = json.loads(tables.split("const TEXTS = ")[1].split(";\n\nconst PLURALS")[0])
        self.assertEqual(set(texts), {po.stem for po in (ROOT / "translate").glob("*.po")})
        for language, known in texts.items():
            with self.subTest(language=language):
                self.assertEqual(wanted - set(known), set())


if __name__ == "__main__":
    unittest.main()
