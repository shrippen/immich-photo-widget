import QtQuick

import "ErrorKinds.js" as Errors

/**
 * What can be done with the photo on screen, for the bar and the context menu alike.
 *
 *   PhotoBar, PhotoMenu ─► PhotoActions ─┬► view (next, pause)
 *                                        ├► PhotoFeed (favorite)
 *                                        └► settings (hidden photos)
 */
QtObject {
    id: actions

    required property var feed
    // Has the properties of Plasmoid.configuration.
    required property var settings
    // SlideshowView or DailyPhotoView
    property var view: null

    enum Notice { HIDDEN, SHOWN, NOT_ALLOWED, NOT_OWN, FAILED }

    // Something to tell for a moment.
    signal noticed(int notice)
    signal settingsRequested()
    signal largeRequested(string photoId)
    signal hiddenRequested()

    readonly property string photoId: view ? view.shownId : ""
    // The setup has taken the widget: nothing is done with a photo then.
    property bool isSettingUp: false
    readonly property bool hasPhoto: photoId !== "" && !isSettingUp
    readonly property bool canBrowse: hasPhoto && view.canBrowse
    readonly property bool paused: canBrowse && view.paused
    // The photo beside it, "" while one is seen. With two, the heart and hiding wait for the large
    // view, where it is clear which one is meant.
    readonly property string partnerId: hasPhoto && view.partnerId || ""
    readonly property bool isPair: partnerId !== ""
    // See SlideshowView.anchorId
    readonly property string anchorId: hasPhoto && view.anchorId || ""
    readonly property var partnerInfo: feed.info(partnerId)
    readonly property bool isFavorite: feed.isFavorite(photoId)
    // Date, place and people of the photo on screen, or null.
    readonly property var info: feed.info(photoId)
    readonly property bool hasHidden: settings.hiddenPhotos.length > 0

    // The keyboard is at the buttons, see KeyWatch. Not for good: the focus stays where it was left.
    property int keyTime: 300000
    readonly property bool isKeyed: _isKeyed
    // Not the timer's running: a restart ends that for a moment, and a due turn slips through.
    property bool _isKeyed: false
    readonly property Timer _keyed: Timer {
        interval: actions.keyTime
        onTriggered: actions._isKeyed = false
    }

    property string _lastHidden: ""

    onPhotoIdChanged: feed.lookUp(photoId)
    onPartnerIdChanged: feed.askAbout(partnerId)
    // A new list forgets what was told of an edited photo, see PhotoRecords.
    onPartnerInfoChanged: {
        if (partnerInfo === null) {
            feed.askAbout(partnerId);
        }
    }

    function keysHere() {
        _isKeyed = true;
        _keyed.restart();
    }

    function keysGone() {
        _isKeyed = false;
        _keyed.stop();
    }

    function next() {
        view.advance();
    }

    function back() {
        view.goBack();
    }

    function togglePause() {
        view.togglePause();
        // Resumed by keyboard, the focus stays at the button; the photos go on all the same.
        if (!view.paused) {
            keysGone();
        }
    }

    // The slideshow gives the photo its whole time again.
    function stay() {
        if (canBrowse) {
            view.stay();
        }
    }

    // Jumps to this photo of the slideshow.
    function show(id) {
        view.showPhoto(id);
    }

    // id: one of the two on screen; without it the first
    function showLarge(id) {
        // The large window ends every hold: a turn that came due would change the photo under it.
        stay();
        largeRequested(id || photoId);
    }

    // id: without it the first on screen
    function toggleFavorite(id) {
        feed.toggleFavorite(id || photoId, function(err) {
            if (err) {
                actions.noticed(actions._refusal(err.kind));
            }
        });
    }

    function _refusal(kind) {
        switch (kind) {
        case Errors.ErrorKind.PERMISSION:
            return PhotoActions.Notice.NOT_ALLOWED;
        case Errors.ErrorKind.NOT_OWN:
            return PhotoActions.Notice.NOT_OWN;
        default:
            return PhotoActions.Notice.FAILED;
        }
    }

    function openSettings() {
        settingsRequested();
    }

    // id: one of the two on screen; without it the first
    function hide(id) {
        if (!hasPhoto) {
            return;
        }
        _lastHidden = id || photoId;
        settings.hiddenPhotos = Array.from(settings.hiddenPhotos).concat([_lastHidden]);
        noticed(PhotoActions.Notice.HIDDEN);
    }

    // Brings back the photo hidden last.
    function undo() {
        const id = _lastHidden;
        settings.hiddenPhotos = Array.from(settings.hiddenPhotos).filter(function(h) { return h !== id; });
        view.bringBack(id);
    }

    // To see them and bring single ones back
    function openHidden() {
        hiddenRequested();
    }

    function reveal(ids) {
        settings.hiddenPhotos = Array.from(settings.hiddenPhotos).filter(function(h) { return !ids.includes(h); });
    }

    // As hide(), for a photo that is not on screen
    function conceal(id) {
        settings.hiddenPhotos = Array.from(settings.hiddenPhotos).concat([id]);
    }

    function showHidden() {
        settings.hiddenPhotos = [];
        noticed(PhotoActions.Notice.SHOWN);
    }
}
