# Review guide

Every PR is reviewed before it is merged (rule in `RULES.md`, procedure in the skill
`pr-review`). The reviewer knows nothing of the session that wrote the change: it gets the
PR's intent, its diff and the repository, and this file. The owner does not read code; this
review is the second reader.

## What failure looks like here

- **No photo:** an empty, black or frozen widget, also after sleep, without network at login
  or with one broken photo.
- **Wrong photo:** archived, locked or trashed photos, or photos outside the chosen source.
- **Leaks the API key:** in a config file, a log, an error text or a URL.
- **Changes the library:** the widget only reads, unless a feature says otherwise.
- **Leaves the user alone:** an untranslated text, or an error that does not say in plain
  words what to do.
- **Loads the machine:** every photo of a large library in memory, retries without a pause.

## What to check in particular

- Bug fixes: a test that failed before the fix (`RULES.md`).
- Immich API: which server versions (v2, v3, v4) the call works with.
- New or changed texts: in `translate/translations.json` for every language.
- Say what is only verified in a Plasma session.

## Skip

- Generated: `translate/*.po`, `contents/locale/`.
- Synced: `RULES.md`, `tools/structure-check.py`.

## How to report

- Every finding names file and line and the concrete input or state that goes wrong. No
  guess without evidence; if unsure, say so.
- Each finding gets one label: **Wichtig** (a bug from the list above, must be fixed or
  answered before the merge), **Kleinigkeit** (optional, at most five) or **Bestand** (the
  bug was there before this PR; not blocking).
- The report starts with the count, e.g. "2 Wichtig, 1 Kleinigkeit". The count of
  **Wichtig** holds every one still open. Only when none is open it says plainly: "Nichts zu
  beheben."
- Findings in German, code names as they are.
