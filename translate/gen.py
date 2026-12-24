#!/usr/bin/env python3
"""Generate .po files from translations.json. Run: python3 gen.py"""
import json, os, re, sys

DIR = os.path.dirname(os.path.abspath(__file__))
JP = os.path.join(DIR, "translations.json")

with open(JP, "r", encoding="utf-8") as f:
    LANGS = json.load(f)

# A text with a number maps to its plural text and one form per plural rule, in gettext order:
#   "1 file": {"plural": "%1 files", "forms": ["1 Datei", "%1 Dateien"]}
PLURAL, FORMS = "plural", "forms"

# Plural rules: https://www.gnu.org/software/gettext/manual/html_node/Plural-forms.html
META = {
    "de": ("German", "de", "nplurals=2; plural=(n != 1);"),
    "fr": ("French", "fr", "nplurals=2; plural=(n > 1);"),
    "ja": ("Japanese", "ja", "nplurals=1; plural=0;"),
    "es": ("Spanish", "es", "nplurals=2; plural=(n != 1);"),
    "zh_CN": ("Chinese (Simplified)", "zh_CN", "nplurals=1; plural=0;"),
    "it": ("Italian", "it", "nplurals=2; plural=(n != 1);"),
    "nb": ("Norwegian Bokm\u00e5l", "nb", "nplurals=2; plural=(n != 1);"),
    "fi": ("Finnish", "fi", "nplurals=2; plural=(n != 1);"),
    "sv": ("Swedish", "sv", "nplurals=2; plural=(n != 1);"),
    "nl": ("Dutch", "nl", "nplurals=2; plural=(n != 1);"),
    "pl": ("Polish", "pl",
           "nplurals=3; plural=(n==1 ? 0 : n%10>=2 && n%10<=4 && (n%100<10 || n%100>=20) ? 1 : 2);"),
    "pt_BR": ("Portuguese (Brazil)", "pt_BR", "nplurals=2; plural=(n > 1);"),
    "ru": ("Russian", "ru",
           "nplurals=3; plural=(n%10==1 && n%100!=11 ? 0 : n%10>=2 && n%10<=4 && (n%100<10 || n%100>=20) ? 1 : 2);"),
    "uk": ("Ukrainian", "uk",
           "nplurals=3; plural=(n%10==1 && n%100!=11 ? 0 : n%10>=2 && n%10<=4 && (n%100<10 || n%100>=20) ? 1 : 2);"),
}

# Read STRINGS list directly from translations.json keys of the first language
first_lang = next(iter(LANGS.values()))
STRINGS = list(first_lang.keys())

def escape_po(s):
    return s.replace("\\", "\\\\").replace("\n", "\\n").replace('"', '\\"')

def check():
    """Stop before writing: a language without a rule, or a wrong number of forms."""
    for code, tr in LANGS.items():
        if code not in META:
            sys.exit(f"gen.py: no plural rule for '{code}', add it to META")

        wanted = int(re.match(r"nplurals=(\d+)", META[code][2]).group(1))
        for src, t in tr.items():
            if isinstance(t, dict) and len(t[FORMS]) != wanted:
                sys.exit(f"gen.py: '{code}' needs {wanted} forms for '{src}', has {len(t[FORMS])}")


def entry(src, t):
    """The .po lines of one text."""
    if not isinstance(t, dict):
        return [f"msgid \"{escape_po(src)}\"", f"msgstr \"{escape_po(t)}\"", ""]

    lines = [f"msgid \"{escape_po(src)}\"", f"msgid_plural \"{escape_po(t[PLURAL])}\""]
    lines += [f"msgstr[{n}] \"{escape_po(form)}\"" for n, form in enumerate(t[FORMS])]
    return lines + [""]


if __name__ == "__main__":
    check()
    for code, tr in LANGS.items():
        team, lang, plurals = META[code]
        lines = [
            f"# {team} translation for immich-photo-widget",
            'msgid ""',
            'msgstr ""',
            f'"Project-Id-Version: immich-photo-widget 1.0\\n"',
            f'"Language: {lang}\\n"',
            f'"Language-Team: {team}\\n"',
            '"MIME-Version: 1.0\\n"',
            '"Content-Type: text/plain; charset=UTF-8\\n"',
            '"Content-Transfer-Encoding: 8bit\\n"',
            f'"Plural-Forms: {plurals}\\n"',
            "",
        ]
        for src in STRINGS:
            lines += entry(src, tr.get(src, ""))
        po_path = os.path.join(DIR, f"{code}.po")
        with open(po_path, "w", encoding="utf-8") as f:
            f.write("\n".join(lines))
        print(f"  {code}.po ({len(STRINGS)} strings)")
    print(f"\nDone! {len(LANGS)} .po files")
