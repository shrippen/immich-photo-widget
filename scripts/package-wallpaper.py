#!/usr/bin/env python3
"""Packs the wallpaper into one file to install: dist/<id>-<version>.zip

wallpaper/ holds what is its own. What it shares with the widget is taken from the widget's package,
so only what is committed goes in, and Kante's search for updates stays out:

  widget's .plasmoid ─── contents/ui      the files the wallpaper reaches, i18n() from Texts.js
  translate/ ─────────── TextTables.js    every text in every language
  wallpaper/ ─────────── metadata.json, contents

--stage DIR lays out the same from the working folder, without packing, for the tests.
"""

import json
import re
import runpy
import shutil
import subprocess
import sys
import tarfile
import tempfile
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OWN = "wallpaper"
UI = Path("contents") / "ui"
COMMENT = re.compile(r"/\*.*?\*/|^\s*//[^\n]*", re.S | re.M)
# i18n("…") -> Texts.i18n("…"), with the import that brings Texts.
I18N = re.compile(r"(?<![\w.])(i18n[cp]*)\(")
IMPORT = re.compile(r"^import .*\n", re.M)
TEXTS_IMPORT = 'import "Texts.js" as Texts\n'


def refers(code, file):
    """Whether this code uses the file: by its name in quotes, or as a QML type."""
    if f'"{file.name}"' in code:
        return True
    return file.suffix == ".qml" and re.search(rf"(?<![\w.]){file.stem}\b", code) is not None


def reached(start, shared):
    """The files and folders of `shared` that the files of `start` use, directly or not."""
    candidates = sorted(shared.iterdir())
    found, open_files = set(), list(start)
    while open_files:
        code = COMMENT.sub("", open_files.pop().read_text(encoding="utf-8"))
        for file in candidates:
            if file in found or not refers(code, file):
                continue
            found.add(file)
            if file.is_file():
                open_files.append(file)
    return sorted(found)


def tables(translate):
    """TextTables.js: the texts and plural rules translate/gen.py knows, as JavaScript."""
    known = runpy.run_path(translate / "gen.py")
    texts = {code: {source: text["forms"] if isinstance(text, dict) else text
                    for source, text in language.items()}
             for code, language in known["LANGS"].items()}
    # gettext writes its plural rules as C expressions, which JavaScript reads the same way.
    rules = [f'    "{code}": function(n) {{ return Number({rule.split("plural=")[1].rstrip(";")}); }},'
             for code, (_, _, rule) in known["META"].items()]
    return "\n".join([".pragma library", "",
                      f"const TEXTS = {json.dumps(texts, ensure_ascii=False, indent=1)};", "",
                      "const PLURALS = {", *rules, "};", ""])


def redirect(file):
    """Points the i18n calls of a file to Texts.js."""
    code, calls = I18N.subn(r"Texts.\1(", file.read_text(encoding="utf-8"))
    if calls == 0:
        return
    after = list(IMPORT.finditer(code))[-1].end()
    file.write_text(code[:after] + TEXTS_IMPORT + code[after:], encoding="utf-8")


def assemble(shared_root, own_root, translate, stage):
    """Lays out the package in `stage`."""
    meta = json.loads((own_root / "metadata.json").read_text(encoding="utf-8"))
    shutil.copytree(own_root / "contents", stage / "contents")
    shutil.copy(own_root / "metadata.json", stage)
    shutil.copy(shared_root / "LICENSE", stage)

    for source in reached((stage / UI).glob("*.qml"), shared_root / UI):
        target = stage / UI / source.name
        if target.exists():
            sys.exit(f"package-wallpaper: {source.name} exists for the widget and the wallpaper")
        copy = shutil.copytree if source.is_dir() else shutil.copy
        copy(source, target)

    for file in (stage / UI).rglob("*.qml"):
        redirect(file)
    (stage / UI / "TextTables.js").write_text(tables(translate), encoding="utf-8")
    return meta["KPlugin"]


def pack():
    with tempfile.TemporaryDirectory() as folder:
        temp = Path(folder)
        widget = subprocess.run([ROOT / "scripts" / "package-plasmoid.sh"], check=True,
                                capture_output=True, text=True).stdout.strip()
        with zipfile.ZipFile(widget) as package:
            package.extractall(temp / "widget")
        archive = temp / "own.tar"
        subprocess.run(["git", "-C", ROOT, "archive", "-o", archive, "HEAD", OWN, "translate"], check=True)
        with tarfile.open(archive) as own:
            own.extractall(temp, filter="data")

        plugin = assemble(temp / "widget", temp / OWN, temp / "translate", temp / "stage")
        out = ROOT / "dist" / f"{plugin['Id']}-{plugin['Version']}.zip"
        with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as package:
            for file in sorted((temp / "stage").rglob("*")):
                package.write(file, file.relative_to(temp / "stage"))
        print(out)


if __name__ == "__main__":
    if sys.argv[1:2] == ["--stage"]:
        target = Path(sys.argv[2])
        shutil.rmtree(target / "contents", ignore_errors=True)
        assemble(ROOT, ROOT / OWN, ROOT / "translate", target)
    else:
        pack()
