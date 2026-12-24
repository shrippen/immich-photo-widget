import QtQuick
import org.kde.kirigami as Kirigami

import "ErrorKinds.js" as Errors

/**
 * One photo after the other, two portraits side by side where the area is wide, see PhotoPairs; it
 * can be paused, and it can rest, e.g. on battery. shownId is the first of two.
 */
Item {
    id: slideshowView

    required property var feed
    property int intervalSeconds: 5
    readonly property string shownId: fader.shownId
    readonly property string partnerId: fader.partnerId
    // The large view is open: one photo at a time, through the list.
    property bool isEnlarged: false
    // Whether somebody can see the area, e.g. not behind a closed popup in a panel.
    property bool isAreaSeen: true
    // Two only side by side where both are seen.
    readonly property bool _isSingle: isEnlarged || !isAreaSeen
    readonly property string shownSource: fader.shownSource
    readonly property var shownFaces: fader.shownFaces
    readonly property bool isCovering: fader.isCovering

    // There is another photo to go to; the one on screen need not be in the list any more.
    readonly property bool canBrowse: feed.photos.some(function(p) {
        return p.id !== fader.shownId && p.id !== fader.partnerId;
    })
    property bool paused: false
    // No change of photos for now; the user's pause is another matter.
    property bool isResting: false
    // The photo on screen may stay for long.
    readonly property bool _isHeld: paused || isResting
    // The longest a pause leaves a missing photo missing, in seconds.
    readonly property int catchUpSeconds: 30

    property int _index: 0
    property int _step: 1
    // The list as it was, to find what follows a photo that left it.
    property var _before: []
    // A pause holds a photo the list has lost; _index is then the one that follows it.
    property bool _isLost: false
    // The photo on screen that the server no longer shows.
    property string _goneId: ""
    // The photo last asked for: the one on its way while the fader is busy.
    property string _askedId: ""
    // The photo asked for to stand beside it, "" for none.
    property string _askedSecond: ""
    // A turn came due while resting; it is made once afterwards.
    property bool _isDue: false

    readonly property Lifetime _life: Lifetime {}

    function togglePause() {
        paused = !paused;
        _isDue = false;
    }

    // Shows this one now and goes on from there.
    function showPhoto(id) {
        const at = feed.photos.findIndex(function(p) { return p.id === id; });
        _index = at >= 0 ? at : _index;
        // From a jump it goes on forward.
        _step = 1;
        _isLost = false;
        // One that stands beside an earlier photo comes with that one.
        const holder = at >= 0 && !_isSingle ? pairs.holder(feed.photos, at) : -1;
        _index = holder >= 0 ? holder : _index;
        fader.resetSkips();
        _show(holder >= 0 ? feed.photos[holder].id : id);
        // A jump to the end asks for more, as a turn does.
        _askAtEnd();
    }

    // The first place from `at` on, going `step`, with a turn of its own: a photo beside an
    // earlier one has had it. Past the end where none follows; the first always has its own.
    function _ownPlace(at, step) {
        while (!_isSingle && at >= 0 && at < feed.photos.length && pairs.holder(feed.photos, at) >= 0) {
            at += step;
        }
        return at;
    }

    function _askAtEnd() {
        if (_ownPlace(_index + 1, 1) >= feed.photos.length) {
            // What is on screen or on its way stays, should the list begin anew.
            feed.reachedEnd([_askedId, _askedSecond].filter(Boolean));
        }
    }

    // The next turn counts from now; restart() alone would end a pause.
    function _awaitTurn() {
        _isDue = false;
        if (!paused) {
            slideshowTimer.restart();
        }
    }

    // The time of a photo goes on in a rest, or rests shorter than it would put off every turn.
    function _takeTurn() {
        if (isResting) {
            _isDue = true;
            return;
        }
        advance();
    }

    onIsRestingChanged: {
        if (!isResting && _isDue) {
            _isDue = false;
            advance();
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

    function _show(id) {
        _askedId = id;
        // Loaded already, as one of the two: nothing to fetch or to fade.
        if (isEnlarged && !fader.busy && fader.holds(id)) {
            fader.pick(id);
            _awaitTurn();
            return;
        }
        const at = feed.photos.findIndex(function(p) { return p.id === id; });
        const booking = _step > 0 ? PhotoPairs.Booking.NEW : PhotoPairs.Booking.KEPT;
        _askedSecond = _isSingle ? "" : pairs.partner(feed.photos, at, booking);
        fader.show(id, _askedSecond);
    }

    function _go(step) {
        const count = feed.photos.length;
        if (count === 0 || fader.busy) {
            return;
        }
        _step = step;
        // Forward from a lost photo, the follower is already at _index.
        const move = _isLost && step > 0 ? 0 : step;
        _isLost = false;
        _index = _ownPlace((_index + move + count) % count, step) % count;
        _show(feed.photos[_index].id);
        _askAtEnd();
    }

    // Shows the photo an outage kept away, if it is still in the list.
    function _retryFailed() {
        const at = feed.photos.findIndex(function(p) { return p.id === fader.failedId; });
        if (at < 0 || fader.busy) {
            return;
        }
        _index = at;
        _show(fader.failedId);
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
        _show(feed.photos[_index].id);
    }

    // Asks whether the photo on screen may still be shown: it may have left the newest or the
    // choice only, or be gone for good. Then the next one comes, also in a pause. Without a
    // clear answer it stays until asked again.
    function _checkShown() {
        _check(fader.partnerId);
        _check(fader.shownId);
    }

    function _check(id) {
        if (id === "") {
            return;
        }
        feed.checkPhoto(id, _life.bind(function(err) {
            // Too late: the user has gone on.
            const isStale = !fader.holds(id) || fader.busy;
            if (!err || err.kind !== Errors.ErrorKind.GONE || isStale) {
                return;
            }
            slideshowView.feed.drop(id);
        }));
    }

    // A new list goes on from the photo on screen, or starts at the top when it is not in there.
    function _onPhotos() {
        const photos = feed.photos;
        const before = _before;
        _before = photos;
        if (photos.length === 0) {
            _goneId = "";
            fader.clear();
            return;
        }
        const first = fader.shownId;
        _loseGone();
        if (fader.shownId === _goneId || feed.hidden.includes(fader.shownId)) {
            _goneId = "";
            _leaveHidden(before);
            return;
        }
        // Gone on its way here: the one on screen stays until the follower is there.
        if (fader.busy && _askedId === _goneId) {
            _goneId = "";
            _goOn(before, _askedId, _step);
            return;
        }

        // The first of two has left and the other stays: the walk goes on behind the first, so
        // that none between the two is passed over.
        if (!fader.busy && fader.shownId !== first) {
            _index = _following(before, first, 1);
            _isLost = photos[_index].id !== fader.shownId;
            return;
        }

        const current = photos.findIndex(function(p) { return p.id === fader.shownId; });
        // A held photo stays until the user or the next turn goes on.
        _isLost = current < 0 && _isHeld && fader.shownId !== "";
        if (_isLost) {
            _index = _following(before, fader.shownId, 1);
            return;
        }
        _index = Math.max(current, 0);
        if (current < 0) {
            fader.resetSkips();
            _show(photos[0].id);
        }
    }

    // Gone, hidden or no longer listed. A held photo that is merely not listed stays.
    function _hasLeft(id) {
        const isListed = feed.photos.some(function(p) { return p.id === id; });
        return id === _goneId || feed.hidden.includes(id) || !isListed && !_isHeld;
    }

    // Of two photos, on screen or on their way, one that has left goes and the other stays.
    function _loseGone() {
        [fader.shownId, fader.secondId, _askedSecond].forEach(function(id) {
            if (id === "" || !slideshowView._hasLeft(id)) {
                return;
            }
            // Alone on screen, it is followed by the next of the list, not by the one beside it.
            if (slideshowView._isSingle && id === fader.shownId) {
                return;
            }
            fader.lose(id);
            if (id === slideshowView._goneId && !fader.holds(id)) {
                slideshowView._goneId = "";
            }
        });
    }

    // Where in the list the photo is that followed `left` in the list before; with step -1 the one
    // that preceded it.
    function _following(before, left, step) {
        const way = step < 0 ? before.slice().reverse() : before;
        const at = way.findIndex(function(p) { return p.id === left; });
        // A new list may have lost `left` before: then the one on screen tells the place.
        const from = at >= 0 ? at : way.findIndex(function(p) { return p.id === fader.shownId; });
        // Without either, _index is the follower of `left` already, so with step -1 the one
        // before _index is next. That is counted from the other end in the reversed list.
        const lost = step < 0 ? before.length - 1 - _index : _index - 1;
        const start = from >= 0 ? from : lost;
        const order = way.slice(start + 1).concat(way.slice(0, start + 1));
        const ids = feed.photos.map(function(p) { return p.id; });
        const next = order.find(function(p) { return ids.includes(p.id); });
        return next ? ids.indexOf(next.id) : 0;
    }

    // A hidden or gone photo goes at once, and the one that followed it comes.
    function _leaveHidden(before) {
        const left = fader.shownId;
        fader.clear();
        _goOn(before, left, 1);
    }

    function _goOn(before, left, step) {
        const ids = feed.photos.map(function(p) { return p.id; });
        // A failure on the way there goes on the same way.
        _step = step;
        _index = _ownPlace(_following(before, left, step), step) % ids.length;
        _isLost = false;
        fader.resetSkips();
        _show(ids[_index]);
        _askAtEnd();
    }

    // A photo has appeared: a list that lost the one before it in a pause no longer counts, the
    // way goes on from the one that is there now.
    function _foundAgain() {
        // The one asked for: its partner stands in where it did not come.
        const at = feed.photos.findIndex(function(p) { return p.id === slideshowView._askedId; });
        if (at < 0) {
            return;
        }
        _index = at;
        _isLost = false;
    }

    // Both again, if they are still loaded. Where the second was looked at large, the place goes
    // back to the first; a photo on its way keeps the place it was asked for.
    on_IsSingleChanged: {
        if (_isSingle) {
            return;
        }
        const seen = fader.shownId;
        fader.unpick();
        if (fader.shownId === seen || fader.busy) {
            return;
        }
        _askedId = fader.shownId;
        _foundAgain();
    }

    PhotoPairs {
        id: pairs
        area: Qt.size(fader.width, fader.height)
        gap: Kirigami.Units.smallSpacing
        unfit: fader.unfit
    }

    Component.onCompleted: _onPhotos()

    Connections {
        target: slideshowView.feed
        // Whoever found out, the view or the strip: the one on screen goes, unless the user is
        // on the way to another already; the one on the way there, too.
        function onDropped(assetId) {
            if (fader.busy ? assetId === _askedId || assetId === _askedSecond : fader.holds(assetId)) {
                slideshowView._goneId = assetId;
            }
        }
        function onPhotosChanged() {
            slideshowView._onPhotos();
        }
        function onPhotoDue() {
            slideshowView._retryFailed();
        }
        // Where the photo would stand for long: held, or with no other to turn to.
        function onRefreshed() {
            if (slideshowView._isHeld || !slideshowView.canBrowse) {
                slideshowView._checkShown();
            }
        }
    }

    PhotoFader {
        id: fader
        anchors.fill: parent
        feed: slideshowView.feed
        isSingle: slideshowView._isSingle

        onShown: {
            fader.resetSkips();
            slideshowView._foundAgain();
            // A partner that did not come has its own turn again.
            if (slideshowView._askedSecond !== "" && fader.secondId === "") {
                pairs.forget(slideshowView._askedId);
            }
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
        onTriggered: slideshowView._takeTurn()
    }

    // A held change holds that only: a photo that could not be shown is still fetched.
    Timer {
        interval: Math.min(slideshowView.intervalSeconds, slideshowView.catchUpSeconds) * 1000
        repeat: true
        running: slideshowView._isHeld && !slideshowView.feed.isUnwatched
                 && slideshowView.feed.photos.length > 0
                 && (fader.shownId === "" || fader.failedId !== "")
        onTriggered: slideshowView._catchUp()
    }
}
