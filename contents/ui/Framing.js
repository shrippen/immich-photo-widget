.pragma library

// Where a photo lies in an area: it fills it, moved so the faces stay in, or it is shown whole.
//
//   photo 3:4, area 3:2          FILL: cut to the area       WHOLE: nothing cut
//   +---------+                  +------------------+        +----+--------+----+
//   |   (^^)  |  ─► face kept ─► |       (^^)       |   or   |    |  (^^)  |    |
//   |         |                  +------------------+        +----+--------+----+
//   +---------+
//
// Faces are boxes [left, top, right, bottom] in parts of the photo, e.g. [0.4, 0.1, 0.6, 0.3].

var Mode = {
    FILL: "fill",
    WHOLE: "whole"
};

// What a photo does that does not fit the area.
var Unfit = {
    WHOLE: "whole",
    CUT: "cut"
};

// Filling never costs more of the photo than this: above half, more is gone than is shown. So a
// portrait (3:4) is whole on a screen-shaped area (16:9), a landscape (3:2) on a square one is cut.
const MAX_CUT = 0.5;
// Room around a face, in parts of its own size; more above, where the box ends at the forehead.
const HEAD_ROOM = 0.4;
const FACE_ROOM = 0.2;
// Rounding, e.g. a face exactly as wide as the window.
const ROUNDING = 1e-6;
// Two portraits stand side by side only where that shows this many times the area of one. Two
// alike show up to twice as much; half as much again is worth that both are narrower.
const PAIR_GAIN = 1.5;

const LEFT = 0;
const TOP = 1;
const RIGHT = 2;
const BOTTOM = 3;

function _clamp(value, least, most) {
    return Math.min(Math.max(value, least), most);
}

// The box around all boxes.
function _around(boxes) {
    return boxes.reduce(function(all, box) {
        return [Math.min(all[LEFT], box[LEFT]), Math.min(all[TOP], box[TOP]),
                Math.max(all[RIGHT], box[RIGHT]), Math.max(all[BOTTOM], box[BOTTOM])];
    });
}

function _withRoom(face) {
    const width = face[RIGHT] - face[LEFT];
    const height = face[BOTTOM] - face[TOP];
    return [face[LEFT] - width * FACE_ROOM, face[TOP] - height * HEAD_ROOM,
            face[RIGHT] + width * FACE_ROOM, face[BOTTOM] + height * FACE_ROOM];
}

function _largest(faces) {
    const size = function(f) { return (f[RIGHT] - f[LEFT]) * (f[BOTTOM] - f[TOP]); };
    return faces.reduce(function(a, b) { return size(b) > size(a) ? b : a; });
}

// The start nearest to `start` of a window of this length that holds from..to; where none can,
// the window lies in the middle of it.
function _holding(start, length, from, to) {
    if (to - from > length) {
        return (from + to - length) / 2;
    }
    return _clamp(start, to - length, from);
}

// Where the window starts along one side, in parts of the photo: in the middle, moved as little
// as the faces with room need, and never off a face for the room alone.
function _start(length, face, roomy) {
    const middle = (1 - length) / 2;
    const withRoom = _holding(middle, length, roomy[0], roomy[1]);
    return _clamp(_holding(withRoom, length, face[0], face[1]), 0, 1 - length);
}

// The photo's place in the area: { mode, x, y, width, height }. photo and area: { width, height }
function place(photo, area, faces, unfit) {
    const whole = { mode: Mode.FILL, x: 0, y: 0, width: area.width, height: area.height };
    if (!(photo.width > 0 && photo.height > 0 && area.width > 0 && area.height > 0)) {
        return whole;
    }

    const fill = Math.max(area.width / photo.width, area.height / photo.height);
    // The part of the photo that shows when it fills the area; one of them is 1.
    const shownWidth = area.width / (photo.width * fill);
    const shownHeight = area.height / (photo.height * fill);
    const all = faces.length > 0 ? _around(faces) : null;
    const fits = all === null || (all[RIGHT] - all[LEFT] <= shownWidth + ROUNDING
                                  && all[BOTTOM] - all[TOP] <= shownHeight + ROUNDING);

    if (unfit === Unfit.WHOLE && (!fits || 1 - shownWidth * shownHeight > MAX_CUT + ROUNDING)) {
        const fit = Math.min(area.width / photo.width, area.height / photo.height);
        const width = photo.width * fit;
        const height = photo.height * fit;
        return { mode: Mode.WHOLE, x: (area.width - width) / 2, y: (area.height - height) / 2,
                 width: width, height: height };
    }

    // Not all can show: the largest face does.
    const chosen = fits ? faces : [_largest(faces)];
    const face = chosen.length > 0 ? _around(chosen) : [0.5, 0.5, 0.5, 0.5];
    const roomy = chosen.length > 0 ? _around(chosen.map(_withRoom)) : face;
    const x = _start(shownWidth, [face[LEFT], face[RIGHT]], [roomy[LEFT], roomy[RIGHT]]);
    const y = _start(shownHeight, [face[TOP], face[BOTTOM]], [roomy[TOP], roomy[BOTTOM]]);
    return { mode: Mode.FILL, x: -x * photo.width * fill, y: -y * photo.height * fill,
             width: photo.width * fill, height: photo.height * fill };
}

// The area the photo itself takes, cut to the area or whole inside it.
function _covered(photo, area, unfit) {
    const got = place(photo, area, [], unfit);
    return Math.min(got.width, area.width) * Math.min(got.height, area.height);
}

function _isPortrait(photo) {
    return photo.width > 0 && photo.height > photo.width;
}

// Whether two photos show side by side, a gap between them: only portraits, only where the first
// alone would be whole above its backdrop, and only when both fill clearly more.
//
//   +----+-----+----+            +--------+ +--------+
//   |    | (^) |    |    ─►      |  (^^)  | |  (^^)  |
//   +----+-----+----+            +--------+ +--------+
function isPairing(first, second, area, gap, unfit) {
    const half = { width: (area.width - gap) / 2, height: area.height };
    if (!_isPortrait(first) || !_isPortrait(second) || !(half.width > 0 && half.height > 0)) {
        return false;
    }
    if (place(first, area, [], unfit).mode !== Mode.WHOLE) {
        return false;
    }
    const both = _covered(first, half, unfit) + _covered(second, half, unfit);
    return both >= PAIR_GAIN * _covered(first, area, unfit);
}
