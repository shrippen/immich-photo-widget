import QtQuick
import org.kde.kirigami as Kirigami

import "ErrorKinds.js" as Errors
import "Framing.js" as Framing
import "Sizes.js" as Sizes

/**
 * Shows one photo and fades to the next one, but only once that is loaded and decoded.
 *
 *   show(id) ─► feed ─┬► back image ─► ready ─┬► fades in above the old one, shown(id)
 *                     │              └► broken: the old photo stays
 *                     └► faces ───────────────┘ not waited for long: then cut in the middle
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
    // The faces the photo on screen is cut around, see Framing.
    readonly property var shownFaces: shownId === "" ? [] : (_frontIsA ? imageA : imageB).faces
    // A small widget has no room beside a whole photo.
    readonly property string unfit: Sizes.detailFor(width, height, Kirigami.Units.gridUnit) === Sizes.Detail.PHOTO
        ? Framing.Unfit.CUT : Framing.Unfit.WHOLE

    property int timeout: 30000
    property int fadeDuration: 800
    // How long a read photo waits for its faces.
    property int framingWait: 1000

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
    // Of the photo on its way: whether it is read, and its faces, null while unknown.
    property bool _isRead: false
    property var _faces: null
    readonly property Lifetime _life: Lifetime {}
    readonly property Item _back: _frontIsA ? imageB : imageA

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
        _awaitAnew();
        fader.feed.askFaces(id, _life.bind(function(faces) {
            if (request === fader._request && fader._faces === null) {
                fader._faces = faces;
                fader._reveal();
            }
        }));
        fader.feed.loadPhoto(id, _life.bind(function(err, dataUri, thumbhash) {
            if (request !== fader._request) {
                return;
            }
            if (err) {
                fader._fail(err.kind);
                return;
            }
            // A fade still running would show the image that loads now.
            fade.complete();
            // Unseen until it fades in: with no photo above it, it would show before its cut is set.
            fader._back.opacity = 0;
            // Emptied first: the same address again would not load again.
            fader._back.source = "";
            fader._back.thumbhash = thumbhash || "";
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
        _awaitAnew();
        fade.stop();
        imageA.source = "";
        imageB.source = "";
    }

    // This one may not be seen any more: it leaves the screen at once, and is not waited for.
    function discard(id) {
        if (busy && id === _pendingId) {
            _request++;
            _pendingId = "";
            watchdog.stop();
            _awaitAnew();
            // While fading, the back one is the old photo.
            if (!fade.running) {
                _back.source = "";
            }
        }
        if (id === shownId) {
            shownId = "";
            _isCovering = false;
            // While fading, the old photo lies below; nothing of one on its way is there.
            if (fade.running) {
                fade.stop();
                _back.source = "";
            }
            (_frontIsA ? imageA : imageB).source = "";
        }
    }

    function _fail(kind) {
        const id = _pendingId;
        _request++;
        _pendingId = "";
        watchdog.stop();
        _awaitAnew();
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

    function _awaitAnew() {
        _isRead = false;
        _faces = null;
        patience.stop();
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
        _isRead = true;
        if (_faces === null) {
            patience.restart();
            return;
        }
        _reveal();
    }

    // Fades the photo in once it is read and its faces are known or no longer waited for. From
    // here on it stays as it is cut.
    function _reveal() {
        if (!_isRead || _faces === null) {
            return;
        }

        const image = _back;
        image.faces = _faces;
        _awaitAnew();
        _frontIsA = !_frontIsA;
        fade.target = image;
        fade.restart();
        shownId = _pendingId;
        _pendingId = "";
        _failedId = "";
        feed.photoArrived(shownId, String(image.source), image.thumbhash);
        shown(shownId);
    }

    Timer {
        id: patience
        interval: fader.framingWait
        onTriggered: {
            fader._faces = [];
            fader._reveal();
        }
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

    component Photo: FramedPhoto {
        id: photo
        // Of the picture as it was asked for, see PhotoFeed.loadPhoto.
        property string thumbhash: ""
        anchors.fill: parent
        unfit: fader.unfit
        // A photo with its backdrop fades as one picture.
        layer.enabled: opacity < 1 && isWhole && GraphicsInfo.api !== GraphicsInfo.Software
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
