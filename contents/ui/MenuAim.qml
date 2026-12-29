import QtQuick

/**
 * The photo a context menu is about: the one on screen when it opened. The slideshow may go on under
 * an open menu, and the entries must not reach another one.
 *
 *   about to show ─► open() ─► the photo is kept, and the slideshow holds
 *   entry chosen ──► act() ──► done with that photo, which then has its whole time again
 */
QtObject {
    id: aim

    // PhotoActions
    required property var actions

    // Plasma does not tell when a menu closes unused, so the slideshow goes on after this long.
    property int holdTime: 30000
    readonly property bool isHolding: _isHolding

    readonly property string photoId: _isAimed ? _photoId : actions?.photoId ?? ""
    // The photo beside it, "" while one is seen.
    readonly property string partnerId: _isAimed ? _partnerId : actions?.partnerId ?? ""
    readonly property bool isPair: partnerId !== ""
    readonly property bool isFavorite: actions?.feed.isFavorite(photoId) ?? false

    // Not the timer's running: a restart ends that for a moment, and a due turn slips through.
    property bool _isHolding: false
    property bool _isAimed: false
    property string _photoId: ""
    property string _partnerId: ""

    readonly property Timer _hold: Timer {
        interval: aim.holdTime
        onTriggered: aim._isHolding = false
    }

    function open() {
        _photoId = actions.photoId;
        _partnerId = actions.partnerId;
        // No photo yet: the entries are about the one that comes.
        _isAimed = _photoId !== "";
        _isHolding = true;
        _hold.restart();
    }

    // Does what an entry says: what(photoId, partnerId). A turn that came due meanwhile is dropped,
    // else the photo would leave before the heart on it is seen.
    function act(what) {
        what(photoId, partnerId);
        _isAimed = false;
        actions.stay();
        _isHolding = false;
        _hold.stop();
    }
}
