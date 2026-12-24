import QtQuick
import org.kde.kirigami as Kirigami

import "Kante"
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
 *
 * show(id, second) brings two portraits, which fade in together and stand side by side while the
 * area is wide enough, see Framing; else the first stands alone. Where one of them does not come,
 * the other is shown alone.
 */
Item {
    id: fader

    required property var feed
    property string shownId: ""
    // The photo beside it, "" while one is seen.
    readonly property string partnerId: shownId !== "" && _front.isPair ? _ids[1] : ""
    // The second of the two that are loaded, seen or not.
    readonly property string secondId: _ids[1]
    // One photo at a time, e.g. while the large view is open.
    property bool isSingle: false
    readonly property bool busy: _pendingId !== ""
    // The picture on screen, e.g. for the small one in the panel.
    readonly property string shownSource: shownId === "" ? "" : _lead.source
    // The photo the view gave up on, "" after one that worked.
    readonly property alias failedId: fader._failedId
    // A photo is there in full, not only fading in.
    readonly property alias isCovering: fader._isCovering
    // The faces the photo on screen is cut around, see Framing.
    readonly property var shownFaces: shownId === "" ? [] : _lead.faces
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
    // The photos on their way: { id, slot, isRead, isBroken, kind, faces (null while unknown),
    // thumbhash (of the picture as it was asked for, see PhotoFeed.loadPhoto) }
    property var _coming: []
    // The two loaded ones on screen, "" for none.
    property var _ids: ["", ""]
    // Those of the photo before, which lies below while fading.
    property var _below: []
    readonly property Lifetime _life: Lifetime {}
    readonly property Item _back: _frontIsA ? imageB : imageA
    readonly property Item _front: _frontIsA ? imageA : imageB
    readonly property Item _lead: _front.isSecondAlone ? _front.other : _front

    // second: the photo to stand beside it, "" for none
    function show(id, second = "") {
        if (id === shownId && second === secondId && !busy) {
            return;
        }

        _request++;
        const request = _request;
        _pendingId = id;
        // A picture asked for before and still being read must not pass for this one. While
        // fading, the back one is the old photo.
        if (!fade.running) {
            _empty(_back);
        }
        watchdog.restart();
        patience.stop();
        _coming = [id, second].filter(Boolean).map(function(photo, slot) {
            return {
                id: photo, slot: slot, isRead: false, isBroken: false, kind: "", faces: null, thumbhash: ""
            };
        });
        _coming.forEach(function(photo) { fader._fetch(photo, request); });
    }

    function _fetch(photo, request) {
        fader.feed.askFaces(photo.id, _life.bind(function(faces) {
            if (request === fader._request && photo.faces === null) {
                photo.faces = faces;
                fader._reveal();
            }
        }));
        fader.feed.loadPhoto(photo.id, _life.bind(function(err, dataUri, thumbhash) {
            // Given up on meanwhile, the other one is on screen.
            if (request !== fader._request || photo.isBroken) {
                return;
            }
            if (err) {
                fader._miss(photo, err.kind);
                return;
            }
            // A fade still running would show the image that loads now.
            fade.complete();
            // Unseen until it fades in: with no photo above it, it would show before its cut is set.
            fader._back.opacity = 0;
            const image = fader._imageOf(photo);
            // Emptied first: the same address again would not load again.
            image.source = "";
            photo.thumbhash = thumbhash || "";
            image.source = dataUri;
        }));
    }

    function _imageOf(photo) {
        return photo.slot === 0 ? _back : _back.other;
    }

    // One of the photos on their way does not come.
    function _miss(photo, kind) {
        // It must not stand beside the other after all. While fading, the back one is the old
        // photo, and nothing of this one is read yet.
        if (!fade.running) {
            _imageOf(photo).source = "";
        }
        photo.isBroken = true;
        photo.kind = kind;
        if (_coming.every(function(p) { return p.isBroken; })) {
            _fail(_coming[0].kind);
            return;
        }
        _reveal();
    }

    // Shows this one of the two loaded alone, without a fade.
    function pick(id) {
        if (id === "" || !_ids.includes(id)) {
            return;
        }
        _front.isSecondAlone = id === _ids[1];
        shownId = id;
    }

    // Back to both, as they were loaded.
    function unpick() {
        pick(_ids[0]);
    }

    // Whether this is one of the photos on screen, see loaded().
    function holds(id) {
        return loaded().includes(id);
    }

    // What it holds for the screen, seen or not, also one which only stands there still, see
    // keep(). Whether a photo is on screen is asked here; those on their way are coming().
    function loaded() {
        const alone = shownId !== "" && !_ids.includes(shownId) ? [shownId] : [];
        return _ids.filter(Boolean).concat(alone);
    }

    function coming() {
        return busy ? _coming.filter(function(p) { return !p.isBroken; }).map(function(p) { return p.id; }) : [];
    }

    // Of the loaded ones only those stay for which stays(id) is true, the others leave the memory
    // at once. The one on screen, where it is none of them and none takes over (isSingle), stays
    // there alone and no longer loaded until another one comes; vacate() takes it off.
    function keep(stays) {
        // The one fading in or out has to go: the fade ends, nothing is left below.
        if (fade.running && !loaded().concat(_below).every(stays)) {
            fade.stop();
            _front.opacity = 1;
            _isCovering = true;
            _empty(_back);
        }
        const left = _ids.map(function(id) { return id !== "" && stays(id) ? id : ""; });
        const next = left.includes(shownId) ? shownId : !isSingle && left.find(Boolean);
        _ids = next ? left : ["", ""];
        if (next) {
            pick(next);
        }
        [_front, _front.other].forEach(function(image, slot) {
            if (_ids[slot] === "" && (next || image !== fader._lead)) {
                image.source = "";
            }
        });
    }

    // These are not waited for, as long as another one is on its way.
    function giveUp(ids) {
        _coming.filter(function(p) { return ids.includes(p.id); }).forEach(function(photo) {
            if (fader.coming().some(function(id) { return id !== photo.id; })) {
                fader._miss(photo, Errors.ErrorKind.GONE);
            }
        });
    }

    // Nothing is on its way any more; what is on screen stays.
    function cancel() {
        _request++;
        _pendingId = "";
        watchdog.stop();
        patience.stop();
        // While fading, the back one is the old photo.
        if (!fade.running) {
            _empty(_back);
        }
    }

    // Takes the photo off the screen at once; one on its way still comes.
    function vacate() {
        shownId = "";
        _ids = ["", ""];
        _isCovering = false;
        fade.stop();
        _empty(_front);
    }

    function _empty(image) {
        image.source = "";
        image.other.source = "";
    }

    // The view decides when broken photos count anew.
    function resetSkips() {
        _skips = 0;
    }

    // Takes all away, e.g. when it was archived and nothing follows.
    function clear() {
        cancel();
        vacate();
        _failedId = "";
        _empty(_back);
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
        patience.stop();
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
        if (!busy) {
            return;
        }
        const photo = _coming.find(function(p) { return fader._imageOf(p) === image; });
        if (!photo) {
            return;
        }
        if (image.status === Image.Error) {
            feed.reportPhoto({ kind: Errors.ErrorKind.SERVER, detail: Errors.LogDetail.UNREADABLE_PICTURE });
            _miss(photo, Errors.ErrorKind.GONE);
            return;
        }
        if (image.status !== Image.Ready) {
            return;
        }

        photo.isRead = true;
        _reveal();
    }

    // Fades the photos in once they are read and their faces are known or no longer waited for.
    // From here on they stay as they are cut.
    function _reveal() {
        const usable = _coming.filter(function(p) { return !p.isBroken; });
        if (!busy || usable.some(function(p) { return !p.isRead; })) {
            return;
        }
        watchdog.stop();
        if (usable.some(function(p) { return p.faces === null; })) {
            if (!patience.running) {
                patience.restart();
            }
            return;
        }

        const image = _back;
        usable.forEach(function(p) { fader._imageOf(p).faces = p.faces; });
        const ids = ["", ""];
        usable.forEach(function(p) { ids[p.slot] = p.id; });
        image.isSecondAlone = ids[0] === "";
        patience.stop();
        _frontIsA = !_frontIsA;
        fade.target = image;
        fade.restart();
        _below = loaded();
        _ids = ids;
        shownId = usable[0].id;
        _pendingId = "";
        _failedId = "";
        // The first one last: it is the one the feed goes by.
        usable.reverse().forEach(function(p) {
            const source = p.slot === 0 ? image.source : image.other.source;
            fader.feed.photoArrived(p.id, String(source), p.thumbhash);
        });
        shown(shownId);
    }

    Timer {
        id: patience
        interval: fader.framingWait
        onTriggered: {
            fader._coming.forEach(function(p) { p.faces = p.faces || []; });
            fader._reveal();
        }
    }

    // A connection that broke while the computer slept never answers.
    Timer {
        id: watchdog
        interval: fader.timeout
        onTriggered: {
            fader.feed.reportPhoto({ kind: Errors.ErrorKind.UNREACHABLE, detail: Errors.LogDetail.TIMEOUT });
            // The one that is there is shown; without any this counts as a failure.
            fader._coming.filter(function(p) { return !p.isRead && !p.isBroken; })
                .forEach(function(p) { fader._miss(p, Errors.ErrorKind.UNREACHABLE); });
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
            fader._empty(fader._back);
        }
    }

    // As wide as the area, or its half beside another one.
    readonly property real _half: (width - Kirigami.Units.smallSpacing) / 2

    component Photo: FramedPhoto {
        id: photo

        // The one beside it, and the gap between them.
        required property Item other
        property bool isSecondAlone: false
        readonly property bool isPair: !fader.isSingle && !isSecondAlone && status === Image.Ready
            && other.status === Image.Ready
            && Framing.isPairing(shape, other.shape, Qt.size(fader.width, fader.height),
                                 Kirigami.Units.smallSpacing, fader.unfit)

        anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
        width: isPair ? fader._half : parent.width
        visible: !isSecondAlone
        unfit: fader.unfit
        // A photo with its backdrop fades as one picture.
        layer.enabled: opacity < 1 && isWhole && GraphicsInfo.api !== GraphicsInfo.Software
        onStatusChanged: fader._onStatus(photo)
    }

    // They fade with the first one. Nothing of one lies on another, so each may fade for itself.
    component Second: FramedPhoto {
        id: beside

        required property Item lead

        anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
        width: lead.isPair ? fader._half : parent.width
        visible: lead.isPair || lead.isSecondAlone
        z: lead.z
        opacity: lead.opacity
        unfit: fader.unfit
        layer.enabled: opacity < 1 && isWhole && GraphicsInfo.api !== GraphicsInfo.Software
        onStatusChanged: fader._onStatus(beside)
    }

    // The gap between two, so the old photo does not stay in it.
    component Gap: Rectangle {
        required property Item lead

        x: fader._half
        width: Kirigami.Units.smallSpacing
        height: fader.height
        visible: lead.isPair
        z: lead.z
        opacity: lead.opacity
        color: KanteStyle.stageColor
    }

    // The new photo lies above while it fades in.
    Photo {
        id: imageA
        z: fader._frontIsA ? 1 : 0
        other: secondA
    }

    Photo {
        id: imageB
        z: fader._frontIsA ? 0 : 1
        other: secondB
    }

    Second {
        id: secondA
        lead: imageA
    }

    Second {
        id: secondB
        lead: imageB
    }

    Gap {
        lead: imageA
    }

    Gap {
        lead: imageB
    }
}
