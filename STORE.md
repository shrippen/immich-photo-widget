# KDE Store entry

Entry: https://store.kde.org/p/2385226, category **Plasma 6 Applets** (Plasma 6 Extensions). The file is
the `.plasmoid` of the GitHub release, never a local build. The changelog is the English part of
`CHANGELOG.md`.

| Field | Value |
|---|---|
| Name | Immich Photo Widget |
| Version | 0.2.0 |
| License | GPL-2.0-or-later |
| Source | https://github.com/shrippen/immich-photo-widget |
| Bugs | https://github.com/shrippen/immich-photo-widget/issues |
| Tags | immich, photos, slideshow, picture frame |

**Summary**

> Shows photos from your own Immich server on the desktop, as a slideshow or one photo a day.

**Description**

> Your photos, from your own Immich server, right on the Plasma desktop.
>
> - Set up in three steps in the widget itself: address, key, photos
> - Slideshow with a soft fade, or one photo a day
> - Recent photos, favorites, random ones, on this day, albums, people or themes, also several
>   together; only the last year or the season, if you like
> - New photos in a shared album come in between, with a "New" sticker
> - Heads are not cut off; two upright photos side by side on a wide widget
> - Date and place, and the people, on the photo; both can be switched off
> - Buttons: back, pause, next, favorite, large view
> - "Don't show this photo again" in the right-click menu; hidden photos can be brought back
> - Keeps some photos for times without a connection
> - Rests while a window is full screen; from Plasma 6.4 on also while the screen is locked and,
>   if you like, on battery
> - A click shows the photo on the full screen
> - Round corners, Plasma frame or passepartout
> - Works by keyboard; named for screen readers
> - The API key is kept in KWallet, never in a file
>
> The same photos as your wallpaper: Immich Photo Wallpaper, https://store.kde.org/p/2385736
>
> In Chinese, Dutch, English, Finnish, French, German, Italian, Japanese, Norwegian, Polish,
> Portuguese (Brazil), Russian, Spanish, Swedish and Ukrainian.
>
> Needs Plasma 6.2 or later, KWallet and an API key from Immich with `asset.read` and
> `asset.view`; optional are `asset.update` (favorite), `album.read`, `person.read`,
> `memory.read` (on this day) and `face.read` (keeps faces in the picture).
> Made for Immich 2 to 4, so far tested only with a simulated server, not yet with a real one.
> For WebP pictures install
> qt6-imageformats (Fedora: qt6-qtimageformats, Debian and Ubuntu: qt6-image-formats-plugins).
>
> Continues Plasma-Immich-Gallery by NotDonnovan. Not affiliated with Immich.
