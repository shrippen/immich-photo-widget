import QtQuick

/** One photo after the other; it can be paused. */
Item {
    id: slideshowView

    required property var feed
    property int intervalSeconds: 5
    readonly property string shownId: fader.shownId
    readonly property string shownSource: fader.shownSource
    readonly property bool isCovering: fader.isCovering

    readonly property bool canBrowse: feed.photos.length > 1
    property bool paused: false
    // The longest a pause leaves a missing photo missing, in seconds.
    readonly property int catchUpSeconds: 30

    property int _index: 0
    property int _step: 1
    // The list as it was, to find what follows a photo that was hidden.
    property var _before: []

    function togglePause() {
        paused = !paused;
    }

    // Shows this one now and goes on from there.
    function showPhoto(id) {
        const at = feed.photos.findIndex(function(p) { return p.id === id; });
        _index = at >= 0 ? at : _index;
        fader.resetSkips();
        fader.show(id);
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

    // Shows the photo an outage kept away, if it is still in the list.
    function _retryFailed() {
        const at = feed.photos.findIndex(function(p) { return p.id === fader.failedId; });
        if (at < 0 || fader.busy) {
            return;
        }
        _index = at;
        fader.show(fader.failedId);
    }

    // Fetches the photo that is missing on screen, without moving on otherwise.
    function _catchUp() {
        if (fader.busy) {
            return;
        }
        fader.resetSkips();
        if (feed.photos.some(function(p) { return p.id === fader.failedId; })) {
            _retryFailed();
            return;
        }
        fader.show(feed.photos[_index].id);
    }

    // A new list goes on from the photo on screen, or starts at the top when it is not in there.
    function _onPhotos() {
        const photos = feed.photos;
        const before = _before;
        _before = photos;
        if (photos.length === 0) {
            fader.clear();
            return;
        }
        if (feed.hidden.includes(fader.shownId)) {
            _leaveHidden(before);
            return;
        }

        const current = photos.findIndex(function(p) { return p.id === fader.shownId; });
        _index = Math.max(current, 0);
        if (current < 0) {
            fader.resetSkips();
            fader.show(photos[0].id);
        }
    }

    // The hidden photo goes at once, and the one that followed it comes.
    function _leaveHidden(before) {
        const photos = feed.photos;
        const from = before.findIndex(function(p) { return p.id === fader.shownId; });
        const order = before.slice(from + 1).concat(before.slice(0, from + 1));
        const ids = photos.map(function(p) { return p.id; });
        const next = order.find(function(p) { return ids.includes(p.id); });

        _index = next ? ids.indexOf(next.id) : 0;
        fader.clear();
        fader.resetSkips();
        fader.show(ids[_index]);
        if (_index === ids.length - 1) {
            feed.reachedEnd();
        }
    }

    Component.onCompleted: _onPhotos()

    Connections {
        target: slideshowView.feed
        function onPhotosChanged() {
            slideshowView._onPhotos();
        }
        function onPhotoDue() {
            slideshowView._retryFailed();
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

    // A pause holds the change of photos only: one that could not be shown is still fetched.
    Timer {
        interval: Math.min(slideshowView.intervalSeconds, slideshowView.catchUpSeconds) * 1000
        repeat: true
        running: slideshowView.paused && slideshowView.feed.photos.length > 0
                 && (fader.shownId === "" || fader.failedId !== "")
        onTriggered: slideshowView._catchUp()
    }
}
