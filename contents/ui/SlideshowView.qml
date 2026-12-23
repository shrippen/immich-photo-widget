import QtQuick

/** One photo after the other; it can be paused. */
Item {
    id: slideshowView

    required property var feed
    property int intervalSeconds: 5
    readonly property string shownId: fader.shownId

    readonly property bool canBrowse: feed.photos.length > 1
    property bool paused: false

    property int _index: 0
    property int _step: 1

    function togglePause() {
        paused = !paused;
    }

    // The next turn counts from now; restart() alone would end a pause.
    function _awaitTurn() {
        if (!paused) {
            slideshowTimer.restart();
        }
    }

    function advance() {
        fader.resetSkips();
        _go(1);
    }

    function goBack() {
        fader.resetSkips();
        _go(-1);
    }

    function _go(step) {
        const count = feed.photos.length;
        if (count === 0 || fader.busy) {
            return;
        }
        _step = step;
        _index = (_index + step + count) % count;
        fader.show(feed.photos[_index].id);
        if (_index === count - 1) {
            feed.reachedEnd();
        }
    }

    // A new list goes on from the photo on screen, or starts at the top when it is not in there.
    function _onPhotos() {
        const photos = feed.photos;
        if (photos.length === 0) {
            fader.clear();
            return;
        }

        const current = photos.findIndex(function(p) { return p.id === fader.shownId; });
        _index = Math.max(current, 0);
        if (current < 0) {
            fader.resetSkips();
            fader.show(photos[0].id);
        }
    }

    Component.onCompleted: _onPhotos()

    Connections {
        target: slideshowView.feed
        function onPhotosChanged() {
            slideshowView._onPhotos();
        }
    }

    PhotoFader {
        id: fader
        anchors.fill: parent
        feed: slideshowView.feed

        onShown: {
            fader.resetSkips();
            slideshowView._awaitTurn();
        }

        // A failure starts the turn anew, too.
        onSkipped: {
            slideshowView._awaitTurn();
            slideshowView._go(slideshowView._step);
        }

        onGaveUp: slideshowView._awaitTurn()
    }

    Timer {
        id: slideshowTimer
        interval: slideshowView.intervalSeconds * 1000
        repeat: true
        running: !slideshowView.paused && slideshowView.feed.photos.length > 0
        onTriggered: slideshowView.advance()
    }
}
