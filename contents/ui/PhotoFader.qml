import QtQuick

import "ErrorKinds.js" as Errors

/**
 * Shows one photo and fades to the next one, but only once that is loaded and decoded.
 *
 *   show(id) ─► feed ─► back image ─► ready: fades in above the old one, shown(id)
 *                                 └─► broken: the old photo stays
 *
 * A broken photo is skipped: skipped(id) asks for another one. gaveUp() sets feed.photoError and
 * waits, when the next one would fail, too (no connection, wrong key) or too many failed in a row.
 */
Item {
    id: fader

    required property var feed
    property string shownId: ""
    readonly property bool busy: _pendingId !== ""
    // The picture on screen, e.g. for the small one in the panel.
    readonly property string shownSource: shownId === "" ? "" : (_frontIsA ? imageA : imageB).source
    // The photo the view gave up on, "" after one that worked.
    readonly property alias failedId: fader._failedId
    // A photo is there in full, not only fading in.
    readonly property alias isCovering: fader._isCovering

    property int timeout: 30000
    property int fadeDuration: 800

    // Broken photos in a row before the view waits for its next turn.
    readonly property int maxSkips: 10

    signal shown(string id)
    signal skipped(string id)
    signal gaveUp()

    property string _pendingId: ""
    property string _failedId: ""
    property int _request: 0
    property bool _frontIsA: true
    property bool _isCovering: false
    property int _skips: 0
    readonly property Lifetime _life: Lifetime {}
    readonly property Image _back: _frontIsA ? imageB : imageA

    function show(id) {
        if (id === shownId && !busy) {
            return;
        }

        _request++;
        const request = _request;
        _pendingId = id;
        // A picture asked for before and still being read must not pass for this one. While
        // fading, the back one is the old photo.
        if (!fade.running) {
            _back.source = "";
        }
        watchdog.restart();
        fader.feed.loadPhoto(id, _life.bind(function(err, dataUri) {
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
        }));
    }

    // The view decides when broken photos count anew.
    function resetSkips() {
        _skips = 0;
    }

    // Takes the photo away, e.g. when it was archived and nothing follows.
    function clear() {
        _request++;
        _pendingId = "";
        _failedId = "";
        shownId = "";
        _isCovering = false;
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
        _skips++;

        if (Errors.stopsAll(kind)) {
            _failedId = id;
            feed.photoError = kind;
            gaveUp();
            return;
        }
        if (_skips > maxSkips || feed.photos.length === 0) {
            _failedId = id;
            feed.photoError = Errors.ErrorKind.SERVER;
            gaveUp();
            return;
        }
        skipped(id);
    }

    function _onStatus(image) {
        if (!busy || image !== _back) {
            return;
        }
        if (image.status === Image.Error) {
            feed.reportPhoto({ kind: Errors.ErrorKind.SERVER, detail: Errors.LogDetail.UNREADABLE_PICTURE });
            _fail(Errors.ErrorKind.GONE);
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
        _failedId = "";
        feed.photoArrived(shownId, String(image.source));
        shown(shownId);
    }

    // A connection that broke while the computer slept never answers.
    Timer {
        id: watchdog
        interval: fader.timeout
        onTriggered: {
            fader.feed.reportPhoto({ kind: Errors.ErrorKind.UNREACHABLE, detail: Errors.LogDetail.TIMEOUT });
            fader._fail(Errors.ErrorKind.UNREACHABLE);
        }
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
        onFinished: {
            fader._isCovering = true;
            fader._back.source = "";
        }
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
