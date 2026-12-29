import QtQuick

/** The tiles of the albums. */
TilePicker {
    // The ServerLink that asks
    required property var link

    noneText: i18n("No albums selected")
    countText: i18np("1 album", "%1 albums selected", chosenCount)
    emptyText: i18n("There are no albums here yet.")
    iconName: "folder-pictures"
    fetch: link.fetchAlbums
    loadPicture: link.loadCover
    note: _all.some(function(album) { return album.isTogether === true; })
          ? i18n("New photos in a shared album you choose come sooner. For a week they are marked “New”.") : ""
    entryOf: function(album) {
        return { entryId: album.id, entryName: album.albumName || i18n("Unnamed Album"),
                 count: album.assetCount, pictureId: album.albumThumbnailAssetId || "",
                 isTogether: album.isTogether };
    }
}
