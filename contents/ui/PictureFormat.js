.pragma library

// Which picture the bytes are, and whether Qt here can show it. Qt writes the whole data URI,
// so the photo itself, into the log when it cannot read it: nothing unreadable goes to an Image.

var Format = { NONE: "", JPEG: "jpeg", PNG: "png", GIF: "gif", WEBP: "webp" };

// Whether Qt here reads WebP (package qt6-imageformats); null while nobody asked. Tests set it.
var webp = { isReadable: null, waiting: [] };

// One gray pixel.
const PIXEL = "data:image/webp;base64,"
    + "UklGRjIAAABXRUJQVlA4ICYAAACQAQCdASoBAAEAAsBMJaACdLoAA5gA/uns/61MjHyx+RSLF4AAAA==";

// Image.Ready and Image.Error, which a library script does not know by name
const IMAGE_READY = 1;
const IMAGE_ERROR = 3;

const JPEG_MARK = 0xff;
const JPEG_START = 0xd8;
const JPEG_SCAN = 0xda;

function _startsWith(bytes, text, at) {
    for (let i = 0; i < text.length; i++) {
        if (bytes[at + i] !== text.charCodeAt(i)) {
            return false;
        }
    }
    return true;
}

// Walks the segments to the start of the picture data: cut off before it, Qt reads nothing.
function _isJpeg(bytes) {
    if (bytes[0] !== JPEG_MARK || bytes[1] !== JPEG_START) {
        return false;
    }
    let at = 2;
    while (at + 3 < bytes.length && bytes[at] === JPEG_MARK) {
        const marker = bytes[at + 1];
        if (marker === JPEG_MARK) { // a fill byte
            at++;
            continue;
        }
        const end = at + 2 + bytes[at + 2] * 256 + bytes[at + 3];
        if (marker === JPEG_SCAN) {
            return end < bytes.length;
        }
        at = end;
    }
    return false;
}

// PNG, GIF and WebP say where they end, so a cut one shows.
function _isPng(bytes) {
    return _startsWith(bytes, "\x89PNG\r\n\x1a\n", 0) && _startsWith(bytes, "IEND", bytes.length - 8);
}

function _isGif(bytes) {
    return _startsWith(bytes, "GIF8", 0) && bytes[bytes.length - 1] === ";".charCodeAt(0);
}

function _isWebp(bytes) {
    const size = bytes[4] + bytes[5] * 0x100 + bytes[6] * 0x10000 + bytes[7] * 0x1000000;
    return _startsWith(bytes, "RIFF", 0) && _startsWith(bytes, "WEBP", 8) && bytes.length >= size + 8;
}

// bytes: Uint8Array -> Format; NONE for anything else, also a picture that is cut off.
function detect(bytes) {
    if (_isJpeg(bytes)) {
        return Format.JPEG;
    }
    if (_isPng(bytes)) {
        return Format.PNG;
    }
    if (_isGif(bytes)) {
        return Format.GIF;
    }
    return _isWebp(bytes) ? Format.WEBP : Format.NONE;
}

// callback(isReadable). WebP is tried once, with the pixel; without the package Qt logs that.
function whenKnown(format, callback) {
    if (format !== Format.WEBP || webp.isReadable !== null) {
        callback(format !== Format.WEBP || webp.isReadable);
        return;
    }
    webp.waiting.push(callback);
    if (webp.waiting.length > 1) {
        return;
    }

    const probe = Qt.createQmlObject("import QtQuick; Image {}", Qt.application, "webp");
    probe.statusChanged.connect(function() {
        if (probe.status !== IMAGE_READY && probe.status !== IMAGE_ERROR) {
            return;
        }
        webp.isReadable = probe.status === IMAGE_READY;
        webp.waiting.splice(0).forEach(function(waiting) { waiting(webp.isReadable); });
        probe.destroy();
    });
    probe.source = PIXEL;
}
