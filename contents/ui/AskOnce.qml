import QtQuick

/**
 * Whether a PhotoFeed with nothing left to show asks for its list anew: at most once for each
 * photo between two regular lists, so a server that goes on naming what it no longer shows is not
 * asked without end. A photo shown again after hiding may ask at once.
 */
QtObject {
    id: once

    // The photos that last could be shown, and those the list was already asked anew for.
    property var _seen: []
    property var _askedFor: []
    property var _hidden: []

    function see(photos) {
        if (photos.length > 0) {
            _seen = photos.map(function(p) { return p.id; });
        }
    }

    // True once for the photos seen last: they must show again before they count again. So a list
    // that only repeats what cannot be shown asks nothing.
    function take() {
        const isNew = _seen.some(function(id) { return !once._askedFor.includes(id); });
        if (isNew) {
            _askedFor = _askedFor.concat(_seen);
        }
        _seen = [];
        return isNew;
    }

    function hide(hidden) {
        _askedFor = _askedFor.filter(function(id) { return hidden.includes(id) || !once._hidden.includes(id); });
        _hidden = Array.from(hidden);
    }

    // A regular list has arrived.
    function renew() {
        _askedFor = [];
    }

    function reset() {
        _seen = [];
        _askedFor = [];
    }
}
