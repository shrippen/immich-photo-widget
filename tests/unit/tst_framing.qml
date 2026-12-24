import QtQuick
import QtTest
import "../../contents/ui/Framing.js" as Framing

TestCase {
    name: "Framing"

    readonly property var portrait: ({ width: 300, height: 400 })
    readonly property var landscape: ({ width: 600, height: 400 })
    readonly property var square: ({ width: 100, height: 100 })

    function place(photo, width, height, faces, unfit) {
        return Framing.place(photo, { width: width, height: height }, faces || [], unfit || Framing.Unfit.WHOLE);
    }

    function compareRect(got, x, y, width, height) {
        fuzzyCompare(got.x, x, 0.01);
        fuzzyCompare(got.y, y, 0.01);
        fuzzyCompare(got.width, width, 0.01);
        fuzzyCompare(got.height, height, 0.01);
    }

    // Where a face lies in the area, in pixels.
    function inArea(got, face) {
        return [got.x + face[0] * got.width, got.y + face[1] * got.height,
                got.x + face[2] * got.width, got.y + face[3] * got.height];
    }

    function verifyInside(got, face, width, height) {
        const box = inArea(got, face);
        verify(box[0] >= -0.01 && box[1] >= -0.01 && box[2] <= width + 0.01 && box[3] <= height + 0.01,
               JSON.stringify(box));
    }

    function test_unknownSizeFillsTheArea() {
        const got = place({ width: 0, height: 0 }, 200, 100);
        compare(got.mode, Framing.Mode.FILL);
        compareRect(got, 0, 0, 200, 100);
    }

    function test_noAreaNoNumbersLost() {
        compareRect(place(landscape, 0, 0), 0, 0, 0, 0);
    }

    function test_withoutFacesInTheMiddle() {
        const got = place(landscape, 100, 100);
        compare(got.mode, Framing.Mode.FILL);
        compareRect(got, -25, 0, 150, 100);
    }

    // Faces in the middle leave the cut as it is.
    function test_faceInTheMiddleMovesNothing() {
        compareRect(place(landscape, 100, 100, [[0.45, 0.4, 0.55, 0.6]]), -25, 0, 150, 100);
    }

    function test_faceAtTheEdge_data() {
        return [
            { tag: "left", photo: landscape, face: [0.02, 0.3, 0.12, 0.5] },
            { tag: "right", photo: landscape, face: [0.88, 0.3, 0.98, 0.5] },
            { tag: "top", photo: portrait, face: [0.4, 0.02, 0.6, 0.18] },
            { tag: "bottom", photo: portrait, face: [0.4, 0.82, 0.6, 0.98] }
        ];
    }

    function test_faceAtTheEdge(data) {
        const got = place(data.photo, 100, 100, [data.face]);
        compare(got.mode, Framing.Mode.FILL);
        verifyInside(got, data.face, 100, 100);
        // Still no empty strip.
        verify(got.x <= 0.01 && got.y <= 0.01);
        verify(got.x + got.width >= 99.99 && got.y + got.height >= 99.99);
    }

    // As little as needed: the face with its room ends at the edge of the area.
    function test_movesAsLittleAsNeeded() {
        const got = place(landscape, 100, 100, [[0.8, 0.4, 0.9, 0.5]]);
        fuzzyCompare(inArea(got, [0, 0, 0.92, 1])[2], 100, 0.01);
    }

    function test_hairHasRoom() {
        const face = [0.4, 0.2, 0.6, 0.4];
        const got = place(portrait, 300, 200, [face], Framing.Unfit.CUT);
        verify(inArea(got, face)[1] >= 0.4 * 0.2 * got.height - 0.01);
    }

    // The room gives way, the face does not.
    function test_roomGivesWay() {
        const face = [0.02, 0.0, 0.66, 0.5];
        const got = place(landscape, 100, 100, [face]);
        compare(got.mode, Framing.Mode.FILL);
        verifyInside(got, face, 100, 100);
    }

    function test_severalFaces() {
        const faces = [[0.2, 0.3, 0.3, 0.4], [0.7, 0.3, 0.8, 0.4]];
        const got = place(landscape, 100, 100, faces);
        compare(got.mode, Framing.Mode.FILL);
        faces.forEach(function(face) { verifyInside(got, face, 100, 100); });
    }

    function test_facesTooFarApartShowTheWhole() {
        const got = place(landscape, 100, 100, [[0.0, 0.3, 0.1, 0.4], [0.9, 0.3, 1.0, 0.4]]);
        compare(got.mode, Framing.Mode.WHOLE);
        compareRect(got, 0, 100 / 6, 100, 200 / 3);
    }

    function test_cutOfMoreThanHalfShowsTheWhole_data() {
        return [
            { tag: "portrait on a wide area", photo: portrait, width: 160, height: 90, mode: Framing.Mode.WHOLE },
            { tag: "landscape on a tall area", photo: landscape, width: 90, height: 160, mode: Framing.Mode.WHOLE },
            { tag: "just half", photo: square, width: 200, height: 100, mode: Framing.Mode.FILL },
            { tag: "just over half", photo: square, width: 201, height: 100, mode: Framing.Mode.WHOLE },
            { tag: "landscape on a square", photo: landscape, width: 100, height: 100, mode: Framing.Mode.FILL }
        ];
    }

    function test_cutOfMoreThanHalfShowsTheWhole(data) {
        compare(place(data.photo, data.width, data.height).mode, data.mode);
    }

    function test_wholePhotoInTheMiddle() {
        compareRect(place(portrait, 160, 90), (160 - 67.5) / 2, 0, 67.5, 90);
    }

    // No room for a backdrop: cut, with the faces kept as far as they fit.
    function test_smallAreaNeverShowsTheWhole() {
        const got = place(portrait, 160, 90, [], Framing.Unfit.CUT);
        compare(got.mode, Framing.Mode.FILL);
        compareRect(got, 0, -(400 * 160 / 300 - 90) / 2, 160, 400 * 160 / 300);
    }

    function test_smallAreaKeepsTheLargestFace() {
        const large = [0.75, 0.2, 0.95, 0.5];
        const got = place(landscape, 100, 100, [[0.0, 0.3, 0.1, 0.4], large], Framing.Unfit.CUT);
        verifyInside(got, large, 100, 100);
    }

    function test_faceLargerThanTheAreaIsCentred() {
        const got = place(square, 100, 50, [[0.2, 0.1, 0.8, 0.9]], Framing.Unfit.CUT);
        compareRect(got, 0, -25, 100, 100);
    }
}
