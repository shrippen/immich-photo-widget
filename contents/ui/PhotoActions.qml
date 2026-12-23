import QtQuick

/**
 * What can be done with the photo on screen, for the bar.
 *
 *   PhotoBar ─► PhotoActions ─► view (next, pause)
 */
QtObject {
    id: actions

    // SlideshowView or DailyPhotoView
    property var view: null

    readonly property string photoId: view ? view.shownId : ""
    readonly property bool hasPhoto: photoId !== ""
    readonly property bool canBrowse: hasPhoto && view.canBrowse
    readonly property bool paused: canBrowse && view.paused

    function next() {
        view.advance();
    }

    function back() {
        view.goBack();
    }

    function togglePause() {
        view.togglePause();
    }
}
