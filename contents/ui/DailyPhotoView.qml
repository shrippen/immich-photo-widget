import QtQuick

import "ImmichApi.js" as API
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

    readonly property int checkInterval: 60000
    readonly property int maxSkips: 10

    property string _day: ""
    property int _skips: 0
    property double _checkedAt: 0

    // Takes a photo for today, but not the unusable one.
    function _pick(unusable) {
        const others = feed.photos.filter(function(p) { return p.id !== unusable; });
        const photos = others.length > 0 ? others : feed.photos;
        const photo = photos[Math.floor(Math.random() * photos.length)].id;
        Store.save(widgetId, sourceId, _day, photo);
        fader.show(photo);
        // Tomorrow's choice comes from a fresh list.
        feed.reachedEnd();
    }

    // Archived or deleted during the day: take another one. That it left the list says nothing:
    // "recent" moves on with every new photo.
    function _check(id) {
        const now = Date.now();
        if (now - _checkedAt < feed.refreshSeconds * 1000) {
            return;
        }

        _checkedAt = now;
        feed.checkPhoto(id, function(err) {
            const isToday = Store.load(widgetId, sourceId, _day) === id;
            if (err && err.kind === API.ErrorKind.GONE && isToday && feed.photos.length > 0) {
                _pick(id);
            }
        });
    }

    // Shows the photo of today; the list may have changed since it was picked.
    function update() {
        if (feed.photos.length === 0 || fader.busy) {
            return;
        }

        _skips = 0;
        _day = Store.dayOf(new Date(), resetHour);
        const stored = Store.load(widgetId, sourceId, _day);
        if (stored !== "") {
            fader.show(stored);
            _check(stored);
            return;
        }
        _pick("");
    }

    Component.onCompleted: update()
    onResetHourChanged: update()
    onSourceIdChanged: Qt.callLater(update)

    Connections {
        target: dailyView.feed
        function onPhotosChanged() {
            if (dailyView.feed.photos.length === 0) {
                fader.clear();
                // Whatever comes back is checked at once.
                dailyView._checkedAt = 0;
            }
            // Nothing left in the source, so the photo of today is archived or deleted, too.
            if (dailyView.feed.error === API.ErrorKind.EMPTY) {
                Store.forget(dailyView.widgetId);
            }
            dailyView.update();
        }
    }

    // Looks at the clock instead of waiting for midnight: a long timer stands still in sleep.
    // It also tries again after a failed connection.
    Timer {
        interval: dailyView.checkInterval
        repeat: true
        running: true
        onTriggered: dailyView.update()
    }

    PhotoFader {
        id: fader
        anchors.fill: parent
        feed: dailyView.feed

        onShown: dailyView.feed.photoError = API.ErrorKind.NONE

        // Deleted or damaged: take another one.
        onFailed: function(id, kind) {
            dailyView._skips++;
            if (API.stopsAll(kind) || dailyView._skips > dailyView.maxSkips
                    || dailyView.feed.photos.length === 0) {
                dailyView.feed.photoError = API.stopsAll(kind) ? kind : API.ErrorKind.SERVER;
                return;
            }
            dailyView._pick(id);
        }
    }
}
