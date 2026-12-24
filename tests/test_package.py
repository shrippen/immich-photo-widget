"""Checks the package: plugin id, translation domain and complete translations."""

import gettext
import json
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
import xml.etree.ElementTree as ET
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LOCALE = ROOT / "contents" / "locale"
UI = ROOT / "contents" / "ui"
# Unchanged copies of the design system (scripts/sync-kante.sh), with their own texts and colours.
COPIES = {"Kante", "KantePlasma"}
# Colours of the widget's own: only from KanteStyle or the theme.
# Also shades mixed by hand, line widths and fonts that KanteStyle has.
OWN_STYLE = re.compile(r'"#[0-9a-fA-F]{3,8}"|\bQt\.rgba\b|\bfont\.family\b'
                       r'|\bQt\.(?:alpha|darker|lighter)\(Kirigami\.|\bborder\.width:\s*\d'
                       r'|\bKirigami\.Theme\.(?:smallFont|focusColor)\b')
PLUGIN = json.loads((ROOT / "metadata.json").read_text(encoding="utf-8"))["KPlugin"]
DOMAIN = f"plasma_applet_{PLUGIN['Id']}"
LANGS = sorted(po.stem for po in (ROOT / "translate").glob("*.po"))

# The texts of i18n("…"), i18nc (context first), i18np (singular, plural) and i18ncp.
QUOTED = r'\s*"(?:[^"\\]|\\.)*"\s*'
I18N = re.compile(rf'\bi18n(?:cp\({QUOTED},{QUOTED},{QUOTED}|[cp]\({QUOTED},{QUOTED}|\({QUOTED})')

# A text of several words, e.g. "\n  • Asset — Read".
LITERAL = re.compile(r'"(?:[^"\\\n]|\\.)*"')
WORDS = re.compile(r"[A-Za-z]{2,}\W* \W*[A-Za-z]{2,}")

# A text given to the person or the screen reader as it is, e.g. text: "Close". Addresses are
# the same in every language.
SHOWN = re.compile(r'(?:(?<![\w.])(?:text|title|heading|placeholderText)|\bAccessible\.(?:name|description))'
                   r':\s*"(?![^"]*://)[^"]*[A-Za-z]')
# Marks between two texts that another language writes its own way, e.g. ", " or "%".
OWN_MARKS = re.compile(r'\.join\("[^"]*[,.][^"]*"\)|\+\s*"(?:\. |, |%)"')

# A setting declared by a page, e.g. property int cfg_photoCount: 30
SETTING = re.compile(r"\bproperty\s+(\w+)\s+(cfg_\w+)")
KCFG = "{http://www.kde.org/standards/kcfg/1.0}"
QML_TYPES = {"String": "string", "StringList": "var", "Int": "int", "Bool": "bool", "Double": "double"}


def js_values(file, name):
    """The strings of an enum in a script, e.g. var View = { DAILY: "daily" }."""
    code = (ROOT / "contents" / "ui" / file).read_text(encoding="utf-8")
    body = re.search(rf"var {name} = \{{(.*?)\}};", code, re.S).group(1)
    return set(re.findall(r'"(\w+)"', body))


def own_files(pattern):
    """The files of the widget's and the wallpaper's contents/ that are not copies."""
    folders = (ROOT / "contents", ROOT / "wallpaper" / "contents")
    return [f for folder in folders for f in folder.rglob(pattern) if not COPIES & set(f.parts)]


def source_texts():
    """All texts the QML files mark for translation: (key in the catalog, has a plural)."""
    texts = set()
    for page in own_files("*.qml"):
        for call in I18N.findall(page.read_text(encoding="utf-8")):
            function = call.split("(")[0]
            parts = [json.loads(m) for m in LITERAL.findall(call)]
            # gettext joins context and text with \x04
            key = "\x04".join(parts[:2]) if "c" in function[4:] else parts[0]
            texts.add((key, function.endswith("p")))
    return texts


def translations():
    return json.loads((ROOT / "translate" / "translations.json").read_text(encoding="utf-8"))


def placeholders(text):
    return sorted(re.findall(r"%\d", text))


def only_one(catalog, form):
    """Whether this plural form of the language is used for the number 1 alone."""
    return [n for n in range(200) if catalog.plural(n) == form] == [1]


def missing(catalog, texts):
    """Texts without a translation, or without every plural form of the language."""
    count = int(re.match(r"nplurals=(\d+)", catalog.info()["plural-forms"]).group(1))
    found = catalog._catalog
    bad = []
    for key, has_plural in texts:
        if not has_plural:
            if not found.get(key):
                bad.append(key)
            continue

        forms = [found.get((key, n)) for n in range(count)]
        if not all(forms) or (key, count) in found:
            bad.append(key)
    return sorted(bad)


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
            catalog = gettext.translation(DOMAIN, LOCALE, [lang])
            with self.subTest(lang=lang):
                self.assertEqual(missing(catalog, texts), [])

    def test_source_is_in_the_json(self):
        # Every language has every text, and no text that nothing uses.
        keys = {key.split("\x04")[-1] for key, _ in source_texts()}
        for lang, texts in translations().items():
            with self.subTest(lang=lang):
                self.assertEqual(set(texts) ^ keys, set())

    def test_no_hidden_call(self):
        # A text built at run time would not be found above.
        for page in own_files("*.qml"):
            with self.subTest(page=page.name):
                code = re.sub(r"(?m)^\s*//.*", "", page.read_text(encoding="utf-8"))
                self.assertEqual(len(re.findall(r"\bi18n[cp]*\(", code)), len(I18N.findall(code)))

    def test_placeholders_match(self):
        for lang, texts in translations().items():
            catalog = gettext.translation(DOMAIN, LOCALE, [lang])
            for source, text in texts.items():
                with self.subTest(lang=lang, text=source):
                    self.check_placeholders(catalog, source, text)

    def check_placeholders(self, catalog, source, text):
        if not isinstance(text, dict):
            self.assertEqual(placeholders(text), placeholders(source))
            return

        wanted = placeholders(text["plural"])
        for n, form in enumerate(text["forms"]):
            found = placeholders(form)
            # "1 album" may leave the number out, unless the form also stands for 0 or 21.
            if only_one(catalog, n) and "%1" not in found:
                found = sorted(found + ["%1"])
            self.assertEqual(found, wanted, form)

    def test_catalogs_are_built(self):
        # gen.py and build.sh ran after the last change of the JSON.
        for lang, texts in translations().items():
            catalog = gettext.translation(DOMAIN, LOCALE, [lang])
            for source, text in texts.items():
                with self.subTest(lang=lang, text=source):
                    if isinstance(text, dict):
                        built = [catalog._catalog.get((source, n)) for n in range(len(text["forms"]))]
                        self.assertEqual(built, text["forms"])
                        continue
                    self.assertEqual(catalog._catalog.get(source), text)

    def test_german_plurals(self):
        german = gettext.translation(DOMAIN, LOCALE, ["de"])
        for one, many, words in (("1 album", "%1 albums selected", ("1 Album", "%1 Alben ausgewählt")),
                                 ("1 person", "%1 people selected", ("1 Mensch", "%1 Menschen ausgewählt"))):
            with self.subTest(text=one):
                found = [german.ngettext(one, many, n) for n in (1, 2, 5)]
                self.assertEqual(found, [words[0], words[1], words[1]])

    def test_years_ago(self):
        for lang, texts in (("en", ("%1 year ago", "%1 years ago")),
                            ("de", ("vor %1 Jahr", "vor %1 Jahren"))):
            catalog = gettext.translation(DOMAIN, LOCALE, [lang], fallback=True)
            found = [catalog.ngettext("%1 year ago", "%1 years ago", n) for n in (1, 6)]
            self.assertEqual(tuple(found), texts)

    def generate(self, translations):
        """Runs gen.py on other translations, away from the real ones."""
        with tempfile.TemporaryDirectory() as folder:
            shutil.copy(ROOT / "translate" / "gen.py", folder)
            source = Path(folder) / "translations.json"
            source.write_text(json.dumps(translations), encoding="utf-8")
            run = subprocess.run([sys.executable, "-B", "gen.py"], cwd=folder, capture_output=True, text=True)
            return run, list(Path(folder).glob("*.po"))

    def test_unknown_language_stops(self):
        run, written = self.generate({"de": {"Load": "Laden"}, "xx": {"Load": "Wczytaj"}})
        self.assertNotEqual(run.returncode, 0)
        self.assertIn("no plural rule for 'xx'", run.stderr)
        self.assertEqual(written, [])

    def test_wrong_form_count_stops(self):
        text = {"1 album": {"plural": "%1 albums", "forms": ["1 Album"]}}
        run, written = self.generate({"de": text})
        self.assertNotEqual(run.returncode, 0)
        self.assertIn("'de' needs 2 forms for '1 album', has 1", run.stderr)
        self.assertEqual(written, [])

    def test_key_stays_in_the_wallet(self):
        # Neither in the configuration file nor on a command line.
        settings = (ROOT / "contents" / "config" / "main.xml").read_text(encoding="utf-8")
        self.assertNotIn("apiKey", settings)
        for page in (ROOT / "contents").rglob("*.qml"):
            with self.subTest(page=page.name):
                self.assertNotIn('"executable"', page.read_text(encoding="utf-8"))

    def test_settings_page_declares_all(self):
        # Once each, on the base page only: the pages inherit them.
        ui = ROOT / "contents" / "ui"
        wanted = {}
        for entry in ET.parse(ROOT / "contents" / "config" / "main.xml").iter(f"{KCFG}entry"):
            name = f"cfg_{entry.get('name')}"
            wanted[name] = wanted[f"{name}Default"] = QML_TYPES[entry.get("type")]

        declared = SETTING.findall((ui / "SettingsPage.qml").read_text(encoding="utf-8"))
        self.assertEqual({name: kind for kind, name in declared}, wanted)

        for page in ui.glob("config*.qml"):
            with self.subTest(page=page.name):
                code = page.read_text(encoding="utf-8")
                self.assertIn("\nSettingsPage {", code)
                self.assertEqual(SETTING.findall(code), [])

    def test_defaults_are_known(self):
        entries = ET.parse(ROOT / "contents" / "config" / "main.xml").iter(f"{KCFG}entry")
        defaults = {e.get("name"): e.findtext(f"{KCFG}default") for e in entries}
        self.assertIn(defaults["contentSource"], js_values("PhotoSource.js", "Kind"))
        self.assertIn(defaults["viewMode"], js_values("ViewModes.js", "View"))
        self.assertIn(defaults["frameStyle"], js_values("FrameStyles.js", "Frame"))

    def test_no_self_binding(self):
        # "actions: actions" reads the property itself, not the id of the same name.
        for page in (ROOT / "contents" / "ui").glob("*.qml"):
            with self.subTest(page=page.name):
                code = page.read_text(encoding="utf-8")
                ids = set(re.findall(r"\bid: (\w+)", code))
                selves = re.findall(r"^\s*(\w+):[ \t]*\1[ \t]*$", code, re.M)
                self.assertEqual([name for name in selves if name in ids], [])

    def test_pages_have_no_bare_text(self):
        for page in (ROOT / "contents" / "ui").glob("*.qml"):
            code = re.sub(r"(?m)^\s*//.*", "", page.read_text(encoding="utf-8"))
            texts = [json.loads(m) for m in LITERAL.findall(I18N.sub("", code))]
            # The name also names the entry in the wallet, the same in every language.
            bare = [text for text in texts if WORDS.search(text) and text != PLUGIN["Name"]]
            with self.subTest(page=page.name):
                self.assertEqual(bare, [])

    def test_no_fixed_english(self):
        # One word is a text too, and marks between texts belong to the language.
        for page in own_files("*.qml"):
            with self.subTest(page=page.name):
                code = page.read_text(encoding="utf-8")
                self.assertEqual(SHOWN.findall(code) + OWN_MARKS.findall(code), [])

    def test_no_own_colours_or_fonts(self):
        offending = {f.name for f in own_files("*") if f.suffix in (".qml", ".js")
                     and OWN_STYLE.search(f.read_text(encoding="utf-8"))}
        self.assertEqual(offending, set())

    def test_kante_stays_system(self):
        # System is the default: nothing chooses another kind. Its update check asks GitHub.
        for page in own_files("*.qml"):
            with self.subTest(page=page.name):
                code = page.read_text(encoding="utf-8")
                self.assertNotRegex(code, r"KanteStyle\.kind\b|target:\s*KanteStyle\b|KanteUpdateCheck")
                # Imported as a folder only, or KanteStyle would exist twice.
                self.assertNotRegex(code, r"(?m)^\s*import\s+Kante")

    def test_name_is_translated(self):
        for lang in LANGS:
            with self.subTest(lang=lang):
                self.assertIn(f"Name[{lang}]", PLUGIN)
                self.assertIn(f"Description[{lang}]", PLUGIN)


class PackageScript(unittest.TestCase):
    """scripts/package-plasmoid.sh packs what is committed, whatever lies in the working folder."""

    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.copy = Path(folder.name) / "copy"
        subprocess.run(["git", "clone", "-q", "--no-hardlinks", ROOT, self.copy], check=True)
        shutil.copy(ROOT / "scripts" / "package-plasmoid.sh", self.copy / "scripts")

    def pack(self):
        done = subprocess.run([self.copy / "scripts" / "package-plasmoid.sh"], check=True,
                              capture_output=True, text=True)
        return Path(done.stdout.strip())

    def test_no_stray_file(self):
        (self.copy / "contents" / "stray.txt").touch()
        with zipfile.ZipFile(self.pack()) as package:
            self.assertNotIn("contents/stray.txt", package.namelist())

    def test_no_demo(self):
        """The demo for the screenshots is internal: no file of demo/ and none of its code."""
        with zipfile.ZipFile(self.pack()) as package:
            names = package.namelist()
            code = b"".join(package.read(n) for n in names if n.endswith((".qml", ".js", ".json", ".xml")))
        own = {f.name for f in (ROOT / "demo").iterdir()} - {"KeyStore.qml"}
        self.assertEqual(own & {Path(n).name for n in names}, set())
        self.assertNotIn(b"DemoShots", code)
        self.assertNotIn(b'callback(true, "demo")', code)

    def test_holds_its_icon(self):
        # Plasma reads "/icons/x.svg" as a file below contents/ of the package.
        self.assertTrue(PLUGIN["Icon"].startswith("/"), PLUGIN["Icon"])
        with zipfile.ZipFile(self.pack()) as package:
            ET.fromstring(package.read("contents" + PLUGIN["Icon"]))

    def test_name_tells_the_version_inside(self):
        meta = self.copy / "metadata.json"
        text = meta.read_text(encoding="utf-8")
        meta.write_text(text.replace(f'"{PLUGIN["Version"]}"', '"99.0.0"'), encoding="utf-8")
        path = self.pack()
        with zipfile.ZipFile(path) as package:
            version = json.loads(package.read("metadata.json"))["KPlugin"]["Version"]
        self.assertTrue(path.name.endswith(f"-{version}.plasmoid"), path.name)


if __name__ == "__main__":
    unittest.main()
