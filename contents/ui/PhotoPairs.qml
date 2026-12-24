import QtQuick

import "Framing.js" as Framing

/**
 * Which two portraits of a slideshow stand side by side. The partner of a photo is one of the few
 * that follow it; it keeps that place, so going back shows the same two, and it has had its turn.
 *
 *   list    1  2  3  4  5       2 and 4 are portraits, the area is wide
 *   turns   1  2+4  3  5
 *
 * Where the area no longer takes the two, the partner comes at its own place again.
 */
QtObject {
    id: pairs

    // Whether a photo without a partner is given one, e.g. not when going back.
    enum Booking { NEW, KEPT }

    // The area of the photos, the gap between two, and what a photo does that does not fit.
    property size area
    property real gap: 0
    property string unfit: Framing.Unfit.WHOLE

    // How far ahead a partner may be.
    readonly property int reach: 4

    // The partner of each first one, e.g. { "1a2b": "3c4d" }
    property var _booked: ({})

    // Kept photos carry their shape with what is known of them.
    function _shape(photo) {
        return photo.shape || (photo.info && photo.info.shape) || null;
    }

    function _fits(first, second) {
        const one = _shape(first);
        const other = _shape(second);
        return one !== null && other !== null && Framing.isPairing(one, other, area, gap, unfit);
    }

    // The place of the photo that has taken the one at `at` beside itself, -1 for none. One that
    // is taken itself takes none, else pairs of several lists would leave photos without a turn.
    function holder(photos, at) {
        // Who has asked for whom so far, e.g. { "3c4d": 0 }
        const askedBy = {};
        for (let n = 0; n <= at; n++) {
            const id = photos[n].id;
            const by = askedBy[id];
            const isTaken = by !== undefined && _fits(photos[by], photos[n]);
            if (n === at) {
                return isTaken ? by : -1;
            }
            const wanted = _booked[id];
            if (!isTaken && wanted !== undefined && askedBy[wanted] === undefined) {
                askedBy[wanted] = n;
            }
        }
        return -1;
    }

    // The photo to show beside the one at `at`, "" for none.
    function partner(photos, at, booking) {
        if (at < 0 || holder(photos, at) >= 0) {
            return "";
        }
        const first = photos[at];
        const booked = photos.slice(at + 1).find(function(p) { return p.id === pairs._booked[first.id]; });
        if (booked) {
            return _fits(first, booked) ? booked.id : "";
        }
        forget(first.id);
        if (booking === PhotoPairs.Booking.KEPT) {
            return "";
        }

        for (let n = at + 1; n < Math.min(photos.length, at + 1 + reach); n++) {
            const next = photos[n];
            if (!_booked[next.id] && _fits(first, next) && holder(photos, n) < 0) {
                _booked[first.id] = next.id;
                return next.id;
            }
        }
        return "";
    }

    function forget(firstId) {
        delete _booked[firstId];
    }
}
