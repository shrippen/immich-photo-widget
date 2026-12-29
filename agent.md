# Working rules for this repository

The rules for all shrippen repositories are in `RULES.md` (synced copy, do not edit here).
This file holds only what is particular to this repository.

## Project

- KDE Plasma 6 desktop widget (QML, JavaScript, no compiled code) that shows photos from an
  Immich server. Continues `NotDonnovan/Plasma-Immich-Gallery` (GPL-2.0-or-later); keep the
  original author in `metadata.json` and `README.md`.
- Made for people without technical knowledge: every text is plain and translated, no error
  shows codes, URLs or setting names first.
- German is complete at all times; a new text comes with all languages.
- The look is Kante, always in its System kind: Kante's parts and layout with the colours, fonts
  and controls of the Plasma theme. There is no style to choose.

## Translations

- Texts: `translate/translations.json`. Then `python3 translate/gen.py && translate/build.sh`
  writes `translate/*.po` and `contents/locale/` (needs `gettext`).
- The catalog name holds the plugin id (`plasma_applet_<Id>.mo`).

## Tests

- `tests/run.sh` runs everything (needs `qt6-declarative`). `tests/fake_immich.py` plays
  Immich v2, v3 and v4; a new API call gets its answer there.

## Demo

- `demo/` starts the widget with made-up photos and takes the screenshots: `demo/README.md`.
  Internal, never in the package or in a text for users.

## QA rounds

- `scripts/qa-session.sh` runs a real Plasma desktop unseen, for testing persons (skill
  `qa-personas`): `planung/PERSONAS.md`, `planung/QA.md`, reports in `planung/qa/`. Internal, too.
- `tests/test_qa.py` starts such a session; it is skipped where Plasma is missing, as in CI.

## Repository (this project)

- CI runs on the GitHub mirror (`.github/workflows/ci.yml`) and reports back to Gitea as the
  commit status `github / test`. The merge waits for it to show success on the latest commit.
- Releases come out on GitHub only (`.github/workflows/release.yml`); steps: `RELEASE.md`.
- `ARCHITECTURE.md` is still missing (skill `architektur`).
- Not covered by CI: the widget in a running Plasma session.
