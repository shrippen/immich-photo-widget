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

    function _pick() {
        const photos = feed.photos;
        const photo = photos[Math.floor(Math.random() * photos.length)].id;
        Store.save(widgetId, sourceId, _day, photo);
        fader.show(photo);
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
            return;
        }
        _pick();
    }

    Component.onCompleted: update()
    onResetHourChanged: update()
    onSourceIdChanged: Qt.callLater(update)

    Connections {
        target: dailyView.feed
        function onPhotosChanged() {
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

        // Deleted meanwhile: take another one.
        onFailed: function(id, kind) {
            dailyView._skips++;
            if (kind !== API.ErrorKind.GONE || dailyView._skips > dailyView.maxSkips
                    || dailyView.feed.photos.length === 0) {
                return;
            }
            dailyView._pick();
        }
    }
}
