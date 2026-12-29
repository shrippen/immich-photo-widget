# Immich Photo Widget

A KDE Plasma 6 desktop widget that displays photos from your [Immich](https://immich.app) photo server.

**Website:** https://shrippen.github.io/immich-photo-widget/

## Features

- **Slideshow mode** — crossfade transitions, configurable interval, pause
- **Buttons and right-click menu** — back, pause, next, favorite, hide a photo in
  this widget; “Hidden photos…” shows them and brings single ones back
- **On the photo** — month, place and people, each can be switched off
- **Large view** — a click shows the whole photo on the full screen; Esc closes, arrows browse, Space pauses, H favorites, Del hides
- **Rests when nobody looks** — no new photos while the screen is locked or the active window is
  full screen on the widget’s screen; on battery, if you like, the slideshow holds its photo.
  Screen lock and battery need Plasma 6.4
- **Two portraits side by side** — on a wide widget the slideshow shows two instead of one above a
  blurred background; a click opens that one large. Heart and hiding are in the large view then
- **Daily photo mode** — one photo per calendar day, changes at an hour you choose (default midnight)
- **No cut off heads** — photos are cut around the faces Immich knows; one that does not fit is shown whole
- **Your edits** — a photo you cropped or turned in Immich shows that way
- **Any size** — small shows the photo, medium adds the date and buttons, large place and people; a small picture in a panel
- Photo sources: recent, favorites, random, on this day, albums, by person, or by theme
- **Mix sources** — choose several. They go in turns, and in each turn every source gives the same
  number of photos: as many as the smallest one has, at least five and at most the “Number of
  photos”. A source with fewer than five gives all it has. Hidden photos do not count. A photo of
  several sources is shown once and counts for one of them, so overlapping sources give fewer
- **Period and season** — only the last twelve months or five years, and under “In season” only photos
  from the weeks around today’s date, of any year (not for “On this day”)
- **Themes** — beach, snow, mountains, flowers, animals, food, celebrations or a word of your own;
  Immich searches what is in the pictures and the best matches are shown (needs Immich’s smart search;
  its usual model knows mostly English, so try the English word if yours finds the wrong photos)
- **On this day** — Immich’s memories of this day, with “6 years ago” on the photo; a day without any shows the newest photos
- Multi-select albums and people
- **New in a shared album** — the slideshow shows photos of the last week in between, with a
  “New” sticker (a chosen album that is shared; “new” is when the photo reached the server)
- Frames to choose: round corners, Plasma frame or passepartout; opacity and shuffle
- In your system's language: Chinese, Dutch, English, Finnish, French, German, Italian, Japanese,
  Norwegian, Polish, Portuguese (Brazil), Russian, Spanish, Swedish and Ukrainian

## Photo wallpaper

The same photos as the desktop's wallpaper, a second package: **Immich Photo Wallpaper**. Right-click
the desktop, **Desktop and Wallpaper**, and choose it as wallpaper type. Sources, faces, offline
store, pairs and resting are those of the widget; a new photo every minute, date and place off.
Switches for all photos (on) or only the newest few, and for pausing on battery. Right-click for the
next photo or to hide one, of two the left or the right. If a widget (0.2.0 or later) is set up already, the first
step offers **Same photos as in the widget**: server, key and photos in one go. Photos hidden in the
widget are not hidden here. The lock screen shows no photos.

Install it under **Desktop and Wallpaper → Get New Plugins** ([KDE Store](https://store.kde.org/p/2385736)),
or the `.zip` of the [release](https://github.com/shrippen/immich-photo-widget/releases) with
`kpackagetool6 --type Plasma/Wallpaper --install <file>`, or build it with
`scripts/package-wallpaper.py`.

## Requirements

- KDE Plasma 6.2 or later
- A running [Immich](https://immich.app) instance (v2 to v4) with an API key
- KWallet, which keeps the API key (part of KDE)
- Recommended: `qt6-imageformats` (Fedora `qt6-qtimageformats`, Debian and Ubuntu
  `qt6-image-formats-plugins`), for WebP pictures, which Immich sends for small sizes. Without it
  the widget skips WebP photos, and the settings load larger pictures instead.

## Installation

On the desktop choose **Add or Manage Widgets → Get New Widgets → Download New Plasma Widgets** and
search for “Immich Photo Widget” ([KDE Store](https://store.kde.org/p/2385226)).

From the source:

```bash
# Clone the repository
git clone https://github.com/shrippen/immich-photo-widget.git

# Install
cd immich-photo-widget/
kpackagetool6 --install ./ --type Plasma/Applet
```

`scripts/package-plasmoid.sh` packs it into one file, `dist/….plasmoid`, to pass on. Install that
file the same way, or on the desktop with **Add or Manage Widgets → Get New Widgets → Install Widget
From Local File**.

## Configuration

A new widget leads through it in three steps: address, key, photos. Later, the settings page
**Connection** asks for:

- **Address** — e.g. `https://immich.example.com`
- **Key** — an API key; generate one in Immich under Account Settings → API Keys, with
  `asset.read` and `asset.view`; optional are `asset.update` (heart), `album.read`, `person.read`,
  `memory.read` (on this day) and `face.read` (keeps faces in the picture; Immich 2 needs no right
  for that)

Press **Connect**. The key goes to KWallet, never into a file.

Then choose under **Photos** what to show and how often, and under **Look** frame and opacity.

## Without a connection

Some of the photos shown lately, with date, place and names, are kept on your computer and shown
while the photo server cannot be reached. Each widget keeps its own: at most 60 photos and 40 MB,
none longer than 90 days after it was last shown, so several widgets need that much more room.
They lie in `~/.local/share/plasmashell/QML/OfflineStorage/Databases/`
(file `dd3ddf038818a7e1de4d3bf82833de94.sqlite`); deleting that file removes them. Removing the
last widget leaves the file: delete it yourself.

## Development

`tests/run.sh` runs all tests (needs `qt6-declarative`). Texts are in `translate/translations.json`;
after a change run `python3 translate/gen.py && translate/build.sh` (needs `gettext`).

## Origin and license

Continues [Plasma-Immich-Gallery](https://github.com/NotDonnovan/Plasma-Immich-Gallery) by
NotDonnovan. GPL-2.0-or-later, see [LICENSE](LICENSE). Not affiliated with Immich.

Problems and wishes: the [issues](https://github.com/shrippen/immich-photo-widget/issues).

The plugin id changed: remove the old widget (`com.notd.immich-gallery`) and set up the new one.
The old widget kept the API key readable in a file and sent it in addresses. Delete that key in Immich
(Account Settings → API Keys) and create a new one.
