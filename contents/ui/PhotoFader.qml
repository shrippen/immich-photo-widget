import QtQuick

import "ImmichApi.js" as API

/**
 * Shows one photo and fades to the next one, but only once that is loaded and decoded.
 *
 *   show(id) ─► feed ─► back image ─► ready: fades in above the old one, shown(id)
 *                                 └─► broken: failed(id, kind), the old photo stays
 */
Item {
    id: fader

    required property var feed
    property string shownId: ""
    readonly property bool busy: _pendingId !== ""

    property int timeout: 30000
    property int fadeDuration: 800

    signal shown(string id)
    signal failed(string id, string kind)

    property string _pendingId: ""
    property int _request: 0
    property bool _frontIsA: true
    readonly property Image _back: _frontIsA ? imageB : imageA

    function show(id) {
        if (id === shownId && !busy) {
            return;
        }

        _request++;
        const request = _request;
        _pendingId = id;
        watchdog.restart();
        fader.feed.loadPhoto(id, function(err, dataUri) {
            if (request !== fader._request) {
                return;
            }
            if (err) {
                fader._fail(err.kind);
                return;
            }
            // A fade still running would show the image that loads now.
            fade.complete();
            // Emptied first: the same address again would not load again.
            fader._back.source = "";
            fader._back.source = dataUri;
        });
    }

    // Takes the photo away, e.g. when it was archived and nothing follows.
    function clear() {
        _request++;
        _pendingId = "";
        shownId = "";
        watchdog.stop();
        fade.stop();
        imageA.source = "";
        imageB.source = "";
    }

    function _fail(kind) {
        const id = _pendingId;
        _request++;
        _pendingId = "";
        watchdog.stop();
        failed(id, kind);
    }

    function _onStatus(image) {
        if (!busy || image !== _back) {
            return;
        }
        if (image.status === Image.Error) {
            _fail(API.ErrorKind.GONE);
            return;
        }
        if (image.status !== Image.Ready) {
            return;
        }

        watchdog.stop();
        _frontIsA = !_frontIsA;
        fade.target = image;
        fade.restart();
        shownId = _pendingId;
        _pendingId = "";
        shown(shownId);
    }

    // A connection that broke while the computer slept never answers.
    Timer {
        id: watchdog
        interval: fader.timeout
        onTriggered: fader._fail(API.ErrorKind.UNREACHABLE)
    }

    // The old photo stays below at full strength: two half transparent ones would let the desktop
    // shine through. Afterwards it leaves the memory.
    NumberAnimation {
        id: fade
        property: "opacity"
        from: 0
        to: 1
        duration: fader.fadeDuration
        easing.type: Easing.InOutQuad
        onFinished: fader._back.source = ""
    }

    component Photo: Image {
        id: photo
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
        onStatusChanged: fader._onStatus(photo)
    }

    // The new photo lies above while it fades in.
    Photo {
        id: imageA
        z: fader._frontIsA ? 1 : 0
    }

    Photo {
        id: imageB
        z: fader._frontIsA ? 0 : 1
    }
}
