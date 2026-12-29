import QtQuick
import org.kde.kirigami as Kirigami

import "ErrorKinds.js" as Errors

/**
 * One photo after the other, two portraits side by side where the area is wide, see PhotoPairs; it
 * can be paused, and it can rest, e.g. on battery. shownId is the first of two.
 *
 * Going on, a new photo of a shared album comes in between now and then, see NewPhotos. The walk
 * stays where it was: _place is the last photo of the list, and it goes on behind that.
 */
Item {
    id: slideshowView

    required property var feed
    property int intervalSeconds: 5
    readonly property string shownId: fader.shownId
    readonly property string partnerId: fader.partnerId
    // While one in between is on screen: the photo the walk stands on, "" else.
    readonly property string anchorId: _anchor
    property string _anchor: ""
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

    // Where the walk stands: at `index` of the list, on the photo asked for last. Lost: that one
    // has left the list, and the walk stands before the one that followed it, now at `index`.
    property var _place: ({ id: "", index: 0, isLost: false })
    // The place of the two that are loaded, to go on from after one was looked at large.
    property var _home: null
    property int _step: 1
    // The list as it was, to find what follows a photo that left it.
    property var _before: []
    // Photos the server no longer shows, until the list without them has come.
    property var _gone: []
    readonly property string _askedId: _place.id
    // The photo asked for to stand beside it, "" for none.
    property string _askedSecond: ""
    // The photo asked for in between, "" for one of the list.
    property string _extra: ""
    // The last one asked for in between, also after the walk has gone on, e.g. to fetch it later.
    property string _lastExtra: ""
    // The one in between hidden last and the photo the walk stood on then, null if the one hidden
    // last was of the list: { id, anchor }.
    property var _hidden: null
    // What is new, to see one in between stop being so.
    readonly property var _fresh: feed.newOnes()
    // A turn came due while resting; it is made once afterwards.
    property bool _isDue: false

    readonly property Lifetime _life: Lifetime {}

    function togglePause() {
        paused = !paused;
        _isDue = false;
    }

    function _at(id) {
        return feed.photos.findIndex(function(p) { return p.id === id; });
    }

    // Shows this one now and goes on from there.
    function showPhoto(id) {
        const at = _at(id);
        // From a jump it goes on forward, from there.
        _step = 1;
        _extra = "";
        // One that stands beside an earlier photo comes with that one.
        const holder = at >= 0 && !_isSingle ? pairs.holder(feed.photos, at) : -1;
        fader.resetSkips();
        _show(holder >= 0 ? feed.photos[holder].id : id);
        // A jump to the end asks for more, as a turn does.
        _askAtEnd();
    }

    // Brings back one which was hidden: it comes as it stood there, in between or in the list.
    function bringBack(id) {
        const hidden = _hidden;
        _hidden = null;
        if (!hidden || hidden.id !== id) {
            showPhoto(id);
            return;
        }
        // Nothing came since: the one that was to follow is still to come.
        const at = _at(hidden.anchor);
        if (_anchor === hidden.anchor && at >= 0) {
            _place = { id: hidden.anchor, index: at, isLost: false };
        }
        _step = 1;
        _extra = _lastExtra = id;
        fader.resetSkips();
        _show(id);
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
        if (_ownPlace(_place.index + 1, 1) >= feed.photos.length) {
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

    // The photo on screen has its whole time again.
    function stay() {
        _awaitTurn();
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
        const at = _at(id);
        if (id !== _extra) {
            _extra = "";
            _lastExtra = id === _lastExtra ? "" : _lastExtra;
            _place = at >= 0 ? { id: id, index: at, isLost: false }
                             : { id: id, index: _place.index, isLost: _place.isLost };
        }
        // Loaded already, as one of the two: nothing to fetch or to fade.
        if (isEnlarged && !fader.busy && fader.holds(id)) {
            fader.pick(id);
            feed.sawPhotos([id]);
            _awaitTurn();
            return;
        }
        const booking = _step > 0 ? PhotoPairs.Booking.NEW : PhotoPairs.Booking.KEPT;
        // One in between stands alone.
        _askedSecond = _isSingle || _extra !== "" ? "" : pairs.partner(feed.photos, at, booking);
        feed.sawPhotos([id, _askedSecond].filter(Boolean));
        fader.show(id, _askedSecond);
        if (fader.busy) {
            _home = null;
        }
    }

    function _go(step) {
        const count = feed.photos.length;
        if (count === 0 || fader.busy) {
            return;
        }
        _step = step;
        const isBetween = _extra !== "";
        if (step > 0 && !isBetween && _showInterlude()) {
            return;
        }
        _extra = "";
        // Back from one in between: the photo before it.
        if (step < 0 && isBetween && !_place.isLost) {
            _show(_place.id);
            return;
        }
        // Forward from a lost photo, its follower is next, unless that one is on screen already,
        // alone or beside another.
        const at = _place.index;
        const onScreen = [fader.shownId, fader.partnerId];
        const isNext = _place.isLost && step > 0 && !onScreen.includes(feed.photos[at].id);
        const next = _ownPlace((at + (isNext ? 0 : step) + count) % count, step) % count;
        _show(feed.photos[next].id);
        _askAtEnd();
    }

    // Shows a new photo in between, if one is due.
    function _showInterlude() {
        // On screen, or coming soon anyway, also as a partner a few places early
        const from = _place.index + (_place.isLost ? 0 : 1);
        const soon = feed.apart + (_isSingle ? 0 : pairs.reach);
        const ahead = feed.photos.slice(from).concat(feed.photos.slice(0, from)).slice(0, soon);
        const next = ahead.map(function(p) { return p.id; });
        const extra = feed.interlude(next.concat([fader.shownId, fader.partnerId]));
        if (extra === "") {
            return false;
        }
        _extra = _lastExtra = extra;
        _show(extra);
        return true;
    }

    // Whether the photo an outage kept away may still be shown. One in between stays one.
    function _isFetchable(id) {
        return id !== "" && id === _lastExtra ? feed.newOnes().includes(id) : _at(id) >= 0;
    }

    // Shows the photo an outage kept away, if it is still there.
    function _retryFailed() {
        const id = fader.failedId;
        if (!_isFetchable(id) || fader.busy) {
            return;
        }
        if (id === _lastExtra) {
            _extra = id;
        }
        _show(id);
    }

    // Fetches the photo that is missing on screen, without moving on otherwise.
    function _catchUp() {
        if (fader.busy) {
            return;
        }
        fader.resetSkips();
        if (_isFetchable(fader.failedId)) {
            _retryFailed();
            return;
        }
        _show(feed.photos[_place.index].id);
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

    // Where the list and the fader are brought together, after a new list, a removed or a hidden
    // photo, and nowhere else. For each photo it holds, loaded or on its way, it is asked whether
    // it stays, and what does not leaves the fader at once; then one thing follows: nothing, the
    // rest stands alone, or another photo comes.
    function _onPhotos() {
        const before = _before;
        const gone = _gone;
        _before = feed.photos;
        _gone = [];
        if (feed.photos.length === 0) {
            _extra = _lastExtra = "";
            fader.clear();
            return;
        }
        _place = _moved(_place, before);
        _home = _home && _moved(_home, before);

        // Gone or hidden goes at once; merely no longer listed, it stays while it is held.
        const isOut = function(id) { return gone.includes(id) || slideshowView.feed.hidden.includes(id); };
        // One in between need not be in the list.
        const isListed = function(id) {
            return slideshowView._at(id) >= 0
                   || id === slideshowView._extra && slideshowView.feed.newOnes().includes(id);
        };
        const stays = function(id) { return !isOut(id) && (slideshowView._isHeld || isListed(id)); };
        const loaded = fader.loaded();
        const coming = fader.coming();
        const kept = loaded.filter(stays);
        // Seen alone, it is followed by the list, not by the one loaded beside it.
        const isScreenLeft = kept.length === 0 || _isSingle && !kept.includes(fader.shownId);
        const isToVanish = isScreenLeft && loaded.some(isOut);
        if (loaded.some(function(id) { return slideshowView.feed.hidden.includes(id); })) {
            // Also while the next one loads: the anchor is that of the photo on screen.
            const isBetween = _anchor !== "" && feed.hidden.includes(fader.shownId);
            _hidden = isBetween ? { id: fader.shownId, anchor: _anchor } : null;
        }
        fader.keep(stays);
        if (coming.length > 0) {
            _onTheWay(coming, stays, isToVanish);
            return;
        }
        if (!isScreenLeft) {
            return;
        }

        fader.resetSkips();
        if (isToVanish) {
            fader.clear();
            _go(1);
            return;
        }
        // One in between which is not new any more: on behind the walk's place.
        if (_extra !== "") {
            _go(1);
            return;
        }
        // Not there any more, or nothing there yet: from the top.
        _show(feed.photos[0].id);
    }

    // One in between which is neither new nor listed any more leaves, also where the list stays
    // as it is, e.g. with a period.
    function _leaveStale() {
        if (_extra !== "" && _at(_extra) < 0 && !feed.newOnes().includes(_extra)) {
            _onPhotos();
        }
    }

    // After whatever changed the news has changed the list too.
    on_FreshChanged: Qt.callLater(_leaveStale)

    // The same for the photos on their way. isToVanish: what is on screen may not stay.
    function _onTheWay(coming, stays, isToVanish) {
        const waited = coming.filter(stays);
        // Gone or hidden leaves the screen without waiting for the next one. First: the next one
        // may stand there as soon as the others are given up.
        if (isToVanish) {
            fader.vacate();
        }
        if (waited.length > 0) {
            fader.giveUp(coming.filter(function(id) { return !waited.includes(id); }));
            return;
        }
        fader.cancel();
        _go(_step);
    }

    // A place in the list before, as it is in the list now.
    function _moved(place, before) {
        const own = _at(place.id);
        if (own >= 0) {
            return { id: place.id, index: own, isLost: false };
        }
        const stood = before[place.index];
        if (!stood) {
            return { id: place.id, index: 0, isLost: false };
        }
        const still = _at(stood.id);
        return { id: place.id, index: still >= 0 ? still : _following(before, stood.id), isLost: true };
    }

    // Where in the list the photo is that followed `left` in the list before.
    function _following(before, left) {
        const at = before.findIndex(function(p) { return p.id === left; });
        const order = before.slice(at + 1).concat(before.slice(0, at + 1));
        const next = order.find(function(p) { return slideshowView._at(p.id) >= 0; });
        return next ? _at(next.id) : 0;
    }

    // Both again, if they are still loaded, and on from their place, also where one of them was
    // looked at large; a photo on its way keeps the place it was asked for.
    on_IsSingleChanged: {
        if (_isSingle) {
            return;
        }
        fader.unpick();
        if (_home && !fader.busy) {
            _place = _home;
        }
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
        // Whoever found out, the view or the strip: the list without it follows.
        function onDropped(assetId) {
            slideshowView._gone.push(assetId);
        }
        function onPhotosChanged() {
            slideshowView._onPhotos();
        }
        function onPhotoDue() {
            slideshowView._retryFailed();
        }
        // Where the photo would stand for long: held, or with no other to turn to.
        function onRefreshed() {
            // A new one also ages out without anything telling.
            slideshowView._leaveStale();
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
            slideshowView._anchor = fader.shownId === slideshowView._extra ? slideshowView._place.id : "";
            fader.resetSkips();
            // A partner that did not come has its own turn again.
            if (slideshowView._askedSecond !== "" && fader.secondId === "") {
                pairs.forget(slideshowView._askedId);
            }
            slideshowView._home = fader.loaded().length > 1 ? slideshowView._place : null;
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
