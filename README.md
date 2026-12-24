# Immich Photo Widget

A KDE Plasma 6 desktop widget that displays photos from your [Immich](https://immich.app) photo server.

## Features

- **Slideshow mode** — crossfade transitions, configurable interval, pause
- **Buttons and right-click menu** — back, pause, next, favorite, hide a photo in this widget
- **On the photo** — month, place and people, each can be switched off
- **Large view** — a click shows the whole photo on the full screen; Esc closes, arrows browse
- **Daily photo mode** — one photo per calendar day, resets at midnight
- **Any size** — small shows the photo, medium adds the date and buttons, large place and people; a small picture in a panel
- Photo sources: recent, favorites, random, albums, or by person
- Multi-select albums and people
- Frames to choose: round corners, Plasma frame or passepartout; opacity and shuffle

## Requirements

- KDE Plasma 6.2 or later
- A running [Immich](https://immich.app) instance (v2 to v4) with an API key
- KWallet, which keeps the API key (part of KDE)
- Recommended: `qt6-imageformats` (Fedora `qt6-qtimageformats`, Debian and Ubuntu
  `qt6-image-formats-plugins`), for WebP pictures, which Immich sends for small sizes. Without it
  the widget skips WebP photos, and the settings load larger pictures instead.

## Installation

```bash
# Clone the repository
git clone https://git.arianw.de/shrippen/immich-photo-widget.git

# Install
cd immich-photo-widget/
kpackagetool6 --install ./ --type Plasma/Applet
```

## Configuration

A new widget leads through it in three steps: address, key, photos. Later, the settings page
**Connection** asks for:

- **Address** — e.g. `https://immich.example.com`
- **Key** — an API key; generate one in Immich under Account Settings → API Keys, with
  `asset.read` and `asset.view`; optional are `asset.update` (heart), `album.read` and `person.read`

Press **Connect**. The key goes to KWallet, never into a file.

Then choose under **Photos** what to show and how often, and under **Look** frame and opacity.

## Without a connection

Some of the photos shown lately, with date, place and names, are kept on your computer and shown
while the photo server cannot be reached: at most 60 photos and 40 MB, none longer than 90 days. They lie in
`~/.local/share/plasmashell/QML/OfflineStorage/Databases/` (file `dd3ddf038818a7e1de4d3bf82833de94.sqlite`);
deleting that file removes them.

## Origin and license

Continues [Plasma-Immich-Gallery](https://github.com/NotDonnovan/Plasma-Immich-Gallery) by
NotDonnovan. GPL-2.0-or-later, see `LICENSE`. Not affiliated with Immich.

What comes next: the [issues](https://git.arianw.de/shrippen/immich-photo-widget/issues).

The plugin id changed: remove the old widget (`com.notd.immich-gallery`) and set up the new one.
The old widget kept the API key readable in a file and sent it in addresses. Delete that key in Immich
(Account Settings → API Keys) and create a new one.
