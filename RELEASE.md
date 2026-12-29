# Release steps

In this order. Before a release, load the skill `release-changelog`; the owner confirms the
release in words, because it publishes.

1. Code audit, if a PR was merged since the last report (skill `code-audit`).
2. Branch `release/X.Y.Z`: the version in `metadata.json` and `wallpaper/metadata.json`
   (`KPlugin.Version`), in `STORE.md` and `STORE-WALLPAPER.md`.
3. `CHANGELOG.md`: a section `## [X.Y.Z] — YYYY-MM-DD` below `## [Unreleased]`, with `### English`
   and `### Deutsch`, as the skill says. Check: `scripts/release-notes.sh --check`, read:
   `scripts/release-notes.sh X.Y.Z`.
4. PR, review, CI green, merge on Gitea.
5. Tag the merge commit and push the tag to Gitea only, the mirror carries it to GitHub:
   `git tag -a vX.Y.Z -m "X.Y.Z" <merge commit> && git push origin vX.Y.Z`.
6. GitHub: the tag starts `.github/workflows/release.yml`. It creates the release with these
   notes and attaches the `.plasmoid` (widget) and the `.zip` (wallpaper). Look at the run and at
   both files. A failed run: report it
   to the owner, fix through a PR.
7. Release on Gitea, notes only, no file: `scripts/release-notes.sh X.Y.Z > notes.md && gt release
   create vX.Y.Z --repo shrippen/immich-photo-widget --title "Immich Photo Widget X.Y.Z"
   --notes-file notes.md --no-input`.
8. KDE Store (https://store.kde.org/p/2385226): the owner uploads the `.plasmoid` of the GitHub release; texts: `STORE.md`.
   The wallpaper has its own entry (https://store.kde.org/p/2385736): the owner uploads the `.zip`; texts: `STORE-WALLPAPER.md`.

9. Landing page (`docs/index.html`): a new entry at the top of `#changes`, in both languages,
   and the version in the footer and in the terminal command. Then the overview, repo `shrippen.github.io`:
   `overview/tools/build-versions.py` writes `docs/versions.json`.
