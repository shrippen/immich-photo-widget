import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

/** One photo after the other, with arrows on hover. */
Item {
    id: slideshowView

    required property var feed
    property int intervalSeconds: 5
    readonly property string shownId: fader.shownId

    property int _index: 0
    property int _step: 1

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
            slideshowTimer.restart();
        }

        // A failure starts the turn anew, too.
        onSkipped: {
            slideshowTimer.restart();
            slideshowView._go(slideshowView._step);
        }

        onGaveUp: slideshowTimer.restart()
    }

    Timer {
        id: slideshowTimer
        interval: slideshowView.intervalSeconds * 1000
        repeat: true
        running: slideshowView.feed.photos.length > 0
        onTriggered: slideshowView.advance()
    }

    // ------------------------------------------------------------------
    // Navigation buttons (appear on hover)
    // ------------------------------------------------------------------
    MouseArea {
        id: hoverArea
        anchors.fill: parent
        hoverEnabled: true
        // Do not eat clicks so the overlay buttons work
        propagateComposedEvents: true

        QQC2.RoundButton {
            id: prevBtn
            anchors {
                left:           parent.left
                leftMargin:     Kirigami.Units.largeSpacing
                verticalCenter: parent.verticalCenter
            }
            visible: hoverArea.containsMouse && slideshowView.feed.photos.length > 1
            icon.name: "arrow-left"
            background: null
            onClicked: {
                slideshowTimer.restart();
                slideshowView.goBack();
            }
        }

        QQC2.RoundButton {
            id: nextBtn
            anchors {
                right:          parent.right
                rightMargin:    Kirigami.Units.largeSpacing
                verticalCenter: parent.verticalCenter
            }
            visible: hoverArea.containsMouse && slideshowView.feed.photos.length > 1
            icon.name: "arrow-right"
            background: null
            onClicked: {
                slideshowTimer.restart();
                slideshowView.advance();
            }
        }
    }
}
