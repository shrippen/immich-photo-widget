import QtQuick

/**
 * Whether a PhotoFeed with nothing left to show asks for its list anew: once for the same photos,
 * so an answer that brings nothing new does not ask again without end.
 */
QtObject {
    id: once

    // The photos that last could be shown, and those the list was already asked anew for.
    property var _seen: []
    property var _askedFor: []

    function see(photos) {
        if (photos.length > 0) {
            _seen = photos.map(function(p) { return p.id; });
        }
    }

    // True at most once for the photos seen last.
    function take() {
        const isNew = _seen.some(function(id) { return !once._askedFor.includes(id); });
        if (isNew) {
            _askedFor = _askedFor.concat(_seen);
        }
        return isNew;
    }

    function reset() {
        _seen = [];
        _askedFor = [];
    }
}
