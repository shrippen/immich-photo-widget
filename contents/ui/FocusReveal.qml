import QtQuick
import org.kde.kirigami as Kirigami

/**
 * Scrolls a page along with the keyboard focus, so what has it is in view as a whole. Plasma's
 * settings pages do not do this by themselves. A message can be kept in view, too.
 */
Item {
    id: reveal

    required property Flickable flickable

    // KEYBOARD: with a margin around it. A click focuses too, but must not move the page under
    // the pointer.
    // EVERY_FOCUS: for a small view which is all there is, e.g. the setup. Clicks count as well,
    // there is no room for a margin, and the focus stays in view when the view is resized.
    enum Follow { KEYBOARD, EVERY_FOCUS }
    property int follow: FocusReveal.Follow.KEYBOARD

    // A message of the page to keep in view, the item that shows it and the field it is about.
    // "" and null: none.
    property string message
    property Item notice: null
    property Item field: null

    // How long the layout has to rest before a new message is scrolled to, in ms
    readonly property int _settleTime: 50
    // For Qt.callLater: by then the page may be gone.
    readonly property Lifetime _life: Lifetime {}
    readonly property var _followLater: _life.bind(function() { reveal._follow(); })

    function show(item) {
        const isKeyboard = follow === FocusReveal.Follow.KEYBOARD;
        const margin = isKeyboard ? Kirigami.Units.largeSpacing : 0;
        const top = _top(item) - margin;
        _scrollTo(top, top + item.height + 2 * margin);
    }

    // Shows the message once the layout rests, e.g. on a page that opens with one.
    function settle() {
        settling.restart();
    }

    function _top(item) {
        return item.mapToItem(flickable.contentItem, 0, 0).y;
    }

    // As little as needed; of what is higher than the view, the top shows.
    function _scrollTo(top, bottom) {
        const end = Math.max(0, flickable.contentHeight - flickable.height);
        const wanted = Math.min(top, Math.max(flickable.contentY, bottom - flickable.height));
        flickable.contentY = Math.max(0, Math.min(wanted, end));
    }

    // The focused item, if it is part of the page
    function _focused() {
        const item = reveal.Window.activeFocusItem;
        for (let p = item ? item.parent : null; p; p = p.parent) {
            if (p === flickable.contentItem) {
                return item;
            }
        }
        return null;
    }

    function _follow() {
        const isEvery = follow === FocusReveal.Follow.EVERY_FOCUS;
        // Before the first layout there is nothing to scroll by; it would push the page's first
        // words out of view.
        if (isEvery && flickable.height <= 0) {
            return;
        }
        // visualFocus is false after a click. Fields have none.
        const item = _focused();
        if (!item || !isEvery && item.visualFocus === false) {
            return;
        }

        // The field a message is about: the message must not leave the view.
        if (item === field && message !== "") {
            _showMessage();
            return;
        }
        show(item);
    }

    // The message, and with it what has the focus, if both fit.
    function _showMessage() {
        if (flickable.height <= 0 || message === "" || !notice) {
            return;
        }

        const top = _top(notice);
        let bottom = top + notice.height;
        const item = _focused();
        if (item && _top(item) + item.height - top <= flickable.height) {
            bottom = Math.max(bottom, _top(item) + item.height);
        }
        _scrollTo(top, bottom);
    }

    onMessageChanged: settle()

    // A timer goes with the page; a queued call would outlive a page that closes.
    Timer {
        id: resized
        interval: 0
        onTriggered: reveal._follow()
    }

    // A new message has its place only after the layout: wait until the page rests.
    Timer {
        id: settling
        interval: reveal._settleTime
        onTriggered: reveal._showMessage()
    }

    Connections {
        target: reveal.flickable

        // The first layout, or a resized window
        function onHeightChanged() {
            if (reveal.follow === FocusReveal.Follow.EVERY_FOCUS) {
                resized.restart();
            }
        }

        // The layout moved while a new message waits.
        function onContentHeightChanged() {
            if (settling.running) {
                settling.restart();
            }
        }
    }

    Connections {
        target: reveal.Window.window
        function onActiveFocusItemChanged() {
            Qt.callLater(reveal._followLater);
        }
    }
}
