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
# What the wallpaper starts with other than the widget: calmer, and nothing written on it.
OWN_DEFAULTS = {"slideshowInterval": "60", "showDateAndPlace": "false"}
# Settings of the widget's look alone
WIDGET_ONLY = {"frameStyle", "widgetOpacity", "showPeople"}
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
        self.assertEqual(set(own), set(widget) - WIDGET_ONLY)
        for name, (kind, default) in own.items():
            with self.subTest(setting=name):
                self.assertEqual(kind, widget[name][0])
                self.assertEqual(default, OWN_DEFAULTS.get(name, widget[name][1]))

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

    def test_texts_of_its_own_catalog(self):
        # Without the domain the settings page would be English: it lives in Plasma's window.
        domain = f"plasma_wallpaper_{plugin(OWN)['Id']}"
        code = b"".join(data for name, data in self.files.items() if name.endswith(".qml"))
        self.assertNotRegex(code, rb"\bi18nc?p?\(")
        self.assertIn(f'i18nd("{domain}", '.encode(), code)
        catalogs = {name for name in self.files if name.endswith(".mo")}
        langs = {po.stem for po in (ROOT / "translate").glob("*.po")}
        self.assertEqual(catalogs, {f"contents/locale/{lang}/LC_MESSAGES/{domain}.mo" for lang in langs})


if __name__ == "__main__":
    unittest.main()
