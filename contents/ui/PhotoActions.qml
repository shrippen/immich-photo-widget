import QtQuick

import "ErrorKinds.js" as Errors

/**
 * What can be done with the photo on screen, for the bar and the context menu alike.
 *
 *   PhotoBar, PhotoMenu ─► PhotoActions ─┬► view (next, pause)
 *                                        └► PhotoFeed (favorite)
 */
QtObject {
    id: actions

    required property var feed
    // SlideshowView or DailyPhotoView
    property var view: null

    enum Notice { NOT_ALLOWED, FAILED }

    // Something to tell for a moment.
    signal noticed(int notice)

    readonly property string photoId: view ? view.shownId : ""
    readonly property bool hasPhoto: photoId !== ""
    readonly property bool canBrowse: hasPhoto && view.canBrowse
    readonly property bool paused: canBrowse && view.paused
    readonly property bool isFavorite: feed.isFavorite(photoId)

    onPhotoIdChanged: feed.lookUpFavorite(photoId)

    function next() {
        view.advance();
    }

    function back() {
        view.goBack();
    }

    function togglePause() {
        view.togglePause();
    }

    function toggleFavorite() {
        feed.toggleFavorite(photoId, function(err) {
            if (!err) {
                return;
            }
            actions.noticed(err.kind === Errors.ErrorKind.PERMISSION
                            ? PhotoActions.Notice.NOT_ALLOWED : PhotoActions.Notice.FAILED);
        });
    }
}
