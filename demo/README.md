# Demo (internal)

Made-up photos for the screenshots. Nothing of this folder goes into the package;
`tests/test_package.py` checks that.

- `demo/start.sh [de|en]` opens a copy of the widget in `plasmoidviewer`. `server.py` plays Immich,
  `draw_photos.py` draws the pictures. The installed widget and KWallet are not touched.
- `demo/shots.sh [de|en]` takes the shots of `shots.json` unseen, in a KWin of its own, with the
  colours of your Plasma. Without `SHOT_DIR` they go to `dist/shots`.
- `world.json` is a copy from `shrippen.github.io` (`demo/tools/sync-demo.py`); do not edit it here.

Needs `plasmoidviewer` (Fedora: `plasma-sdk`) and `rsvg-convert` (`librsvg2-tools`).
