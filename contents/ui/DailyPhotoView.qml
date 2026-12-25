import QtQuick

import "ErrorKinds.js" as Errors
import "DailyStore.js" as Store

/** One photo per day, the same until the reset hour, also over a restart. */
Item {
    id: dailyView

    required property var feed
    // Which widget and which source the photo belongs to.
    required property string widgetId
    required property string sourceId
    property int resetHour: 0
    readonly property string shownId: fader.shownId
    readonly property string shownSource: fader.shownSource
    readonly property var shownFaces: fader.shownFaces
    readonly property bool isCovering: fader.isCovering

    // One photo a day: nothing to browse or pause.
    readonly property bool canBrowse: false
    readonly property int checkInterval: 60000

    property string _day: ""
    property double _checkedAt: 0
    // An update() came while a photo was on its way: made up once that shows.
    property bool _isMissed: false
    // Shown while only kept photos are there, and not stored: { day, photo }
    property var _passing: ({ day: "", photo: "" })

    readonly property Lifetime _life: Lifetime {}

    // Shows this one as the photo of today, e.g. to undo hiding it.
    function showPhoto(id) {
        Store.save(widgetId, sourceId, _day, id);
        fader.resetSkips();
        fader.show(id);
    }

    // Brings back one which was hidden.
    function bringBack(id) {
        showPhoto(id);
    }

    // Any photo; in a mix first one of the sources, so a small one has its turn as often.
    function _draw(photos) {
        const any = function(list) { return list[Math.floor(Math.random() * list.length)]; };
        const from = any(Array.from(new Set(photos.map(function(p) { return p.from; }))));
        return any(photos.filter(function(p) { return p.from === from; })).id;
    }

    // A new photo of a shared album which has not had its day yet, else any.
    function _choose(photos, unusable) {
        const fresh = feed.newOnes().find(function(id) {
            return id !== unusable && !Store.wasHad(dailyView.widgetId, id);
        });
        if (fresh === undefined) {
            return _draw(photos);
        }
        Store.markHad(widgetId, fresh, _day);
        return fresh;
    }

    // Takes a photo for today, but not the unusable one.
    function _pick(unusable) {
        const others = feed.photos.filter(function(p) { return p.id !== unusable; });
        const photos = others.length > 0 ? others : feed.photos;
        if (feed.showsKept() || feed.isOutdated()) {
            _pickPassing(photos);
            return;
        }
        const photo = _choose(photos, unusable);
        Store.save(widgetId, sourceId, _day, photo);
        fader.show(photo);
        // Tomorrow's choice comes from a fresh list.
        feed.reachedEnd();
    }

    // One until the list is there, not stored: the same one at every look.
    function _pickPassing(photos) {
        const isStillGood = _passing.day === _day
            && photos.some(function(p) { return p.id === dailyView._passing.photo; });
        if (!isStillGood) {
            _passing = { day: _day, photo: _draw(photos) };
        }
        fader.show(_passing.photo);
    }

    // Archived or deleted during the day: take another one. That it left the list says nothing:
    // "recent" moves on with every new photo.
    function _check(id) {
        const now = Date.now();
        if (now - _checkedAt < feed.refreshSeconds * 1000) {
            return;
        }

        _checkedAt = now;
        feed.checkPhoto(id, _life.bind(function(err) {
            const isToday = Store.load(widgetId, sourceId, _day) === id;
            if (err && err.kind === Errors.ErrorKind.GONE && isToday) {
                _replaceGone(id);
            }
        }));
    }

    function _replaceGone(id) {
        // Not today's any more, also where no other one is stored, e.g. with yesterday's list.
        Store.forget(widgetId);
        feed.drop(id);
        // The changed list may have brought another one already.
        if (!fader.busy && feed.photos.length > 0) {
            _pick(id);
        }
    }

    // This one may not be seen any more: it leaves the screen at once, and is not waited for.
    function _discard(id) {
        // Also below or above a fade; then off the screen, where it stands there alone.
        fader.keep(function(other) { return other !== id; });
        if (fader.coming().includes(id)) {
            fader.cancel();
        }
        if (fader.shownId === id) {
            fader.vacate();
        }
    }

    // Shows the photo of today; the list may have changed since it was picked.
    function update() {
        // Hidden goes at once, also while another one is on its way.
        feed.hidden.forEach(function(id) { dailyView._discard(id); });
        _isMissed = fader.busy;
        if (feed.photos.length === 0 || fader.busy) {
            return;
        }
        // Still the list of the source before: its photo must not be stored for the new one.
        if (feed.listSource !== sourceId) {
            return;
        }

        fader.resetSkips();
        _day = Store.dayOf(new Date(), resetHour);
        const stored = Store.load(widgetId, sourceId, _day);
        // Today's one cannot be had, e.g. a new day began without the server: take a kept one.
        const isOutOfReach = stored === fader.failedId && !feed.photos.some(function(p) { return p.id === stored; });
        if (stored !== "" && !isOutOfReach && !feed.hidden.includes(stored)) {
            fader.show(stored);
            _check(stored);
            return;
        }
        // Yesterday's list does not replace what is on screen; an empty view takes one of it.
        if (fader.shownId !== "" && feed.isOutdated()) {
            return;
        }
        _pick(stored);
    }

    Component.onCompleted: update()
    onResetHourChanged: update()
    onSourceIdChanged: Qt.callLater(update)

    Connections {
        target: dailyView.feed
        // Deleted or archived: the same, and it is not today's any more.
        function onDropped(assetId) {
            if (Store.load(dailyView.widgetId, dailyView.sourceId, dailyView._day) === assetId) {
                Store.forget(dailyView.widgetId);
            }
            dailyView._discard(assetId);
        }
        function onPhotosChanged() {
            if (dailyView.feed.photos.length === 0) {
                fader.clear();
                // Whatever comes back is checked at once.
                dailyView._checkedAt = 0;
            }
            // Nothing left in the source, so the photo of today is archived or deleted, too.
            if (Errors.isNothing(dailyView.feed.error)) {
                Store.forget(dailyView.widgetId);
            }
            dailyView.update();
        }
        // The day may have changed while nobody looked.
        function onIsUnwatchedChanged() {
            if (!dailyView.feed.isUnwatched) {
                dailyView.update();
            }
        }
        // The photo of the day is stored already: showing it again is the retry.
        function onPhotoDue() {
            dailyView.update();
        }
    }

    // Looks at the clock instead of waiting for midnight: a long timer stands still in sleep.
    // It also tries again after a failed connection.
    Timer {
        interval: dailyView.checkInterval
        repeat: true
        running: !dailyView.feed.isUnwatched
        onTriggered: dailyView.update()
    }

    PhotoFader {
        id: fader
        anchors.fill: parent
        feed: dailyView.feed

        // E.g. a new list came while this one loaded. Not after every photo: one that stands in
        // for a failing photo of the day would give way to it at once, again and again.
        onShown: {
            if (dailyView._isMissed) {
                Qt.callLater(dailyView.update);
            }
        }

        // Deleted or damaged: take another one.
        onSkipped: function(id) {
            dailyView._pick(id);
        }
    }
}
