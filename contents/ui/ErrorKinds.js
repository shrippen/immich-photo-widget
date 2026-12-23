.pragma library

// What can go wrong, from the server to the wallet and the settings.

var ErrorKind = {
    NONE: "",
    UNREACHABLE: "unreachable",
    KEY: "key",
    PERMISSION: "permission",
    NOT_OWN: "notOwn",
    GONE: "gone",
    SERVER: "server",
    NOT_CONNECTED: "notConnected",
    NO_ALBUM: "noAlbum",
    NO_PERSON: "noPerson",
    EMPTY: "empty",
    ALL_HIDDEN: "allHidden",
    LOCKED: "locked",
    NOT_STORED: "notStored",
    // Only http answers, away from home: the key would travel readable.
    PLAIN_ONLY: "plainOnly",
    // Immich answers, but at another computer than the address says.
    MOVED: "moved",
    // The same, at an http address away from home: the key would travel readable there.
    MOVED_PLAIN: "movedPlain"
};

// True when every other request would fail the same way.
function stopsAll(kind) {
    return [ErrorKind.UNREACHABLE, ErrorKind.KEY, ErrorKind.PERMISSION].includes(kind);
}

// True when the connection or the server failed, which passes by itself.
function isOutage(kind) {
    return [ErrorKind.UNREACHABLE, ErrorKind.SERVER].includes(kind);
}

// Words for the system log where no server answer gives them.
var LogDetail = {
    TIMEOUT: "timeout",
    NO_HTTPS: "no answer over https",
    UNREADABLE_PICTURE: "unreadable picture",
    NO_WEBP: "picture format webp not supported, install qt6-imageformats"
};
