import QtQuick
import QtQuick.Window

/**
 * Somebody goes through the buttons on the photo with the keyboard, perhaps without seeing it.
 *
 *   focus moves within the area ─► actions.keysHere(): the slideshow holds, so that a button
 *                                  meets the photo it was read for
 *   another photo meanwhile     ─► its caption is told
 */
Item {
    id: watch

    // PhotoActions
    required property var actions
    // What the buttons lie on
    required property Item area
    // The photo itself: with the focus there nothing is about to be pressed.
    required property Item photo
    // What a screen reader says of the photo
    property string spoken: ""

    readonly property Item _focused: Window.activeFocusItem
    // The photo and its caption told last
    property string _toldId: ""
    property string _told: ""
    property bool _isExpected: false
    readonly property Lifetime _life: Lifetime {}
    readonly property var _tellLater: _life.bind(function() { watch._tell(); })

    signal told(string text)

    // Asked when the focus moves: bindings would follow only later.
    function _isAtButton() {
        return _focused !== photo && _isInside();
    }

    function _isInside() {
        for (let at = _focused; at; at = at.parent) {
            if (at === area) {
                return true;
            }
        }
        return false;
    }

    // The next photo was asked for with a key.
    function expect() {
        _isExpected = true;
    }

    function _tell() {
        // Not each turn of a slideshow that is merely left with the focus.
        const isDue = _isExpected || actions.isKeyed || _told === "";
        const isKnown = actions.photoId === _toldId && spoken === _told;
        if (!_isInside() && _focused !== photo || !isDue || spoken === "" || isKnown) {
            return;
        }
        _isExpected = false;
        _toldId = actions.photoId;
        _told = spoken;
        told(spoken);
        // Qt before 6.8 cannot.
        if (typeof Accessible.announce === "function") {
            Accessible.announce(spoken);
        }
    }

    // Two photos may have the same caption. Later: it follows the photo.
    Connections {
        target: watch.actions
        function onPhotoIdChanged() {
            Qt.callLater(watch._tellLater);
        }
    }

    onSpokenChanged: Qt.callLater(_tellLater)
    on_FocusedChanged: {
        if (_isAtButton()) {
            actions.keysHere();
        } else {
            actions.keysGone();
        }
        // The focus itself tells the photo's name.
        if (_focused === photo && spoken !== "") {
            _toldId = actions.photoId;
            _told = spoken;
        }
        Qt.callLater(_tellLater);
    }

    Component.onDestruction: {
        if (_isAtButton()) {
            actions.keysGone();
        }
    }
}
