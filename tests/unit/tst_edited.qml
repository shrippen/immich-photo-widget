import QtQuick
import QtTest
import "../../contents/ui/ImmichApi.js" as API

// A photo cropped or turned in Immich shows as changed there.
TestCase {
    id: test
    name: "Edited"

    readonly property string server: "http://127.0.0.1:18283/"
    // The edited picture of "edited-…" of tests/fake_immich.py; as uploaded it is square or one
    // pixel.
    readonly property size edited: Qt.size(12, 4)

    Component { id: images; Image {} }

    function sizeOf(load) {
        const got = { uri: "" };
        load(function(err, uri) { got.uri = uri || "none"; });
        tryVerify(function() { return got.uri !== ""; });
        const image = createTemporaryObject(images, test, { source: got.uri });
        tryCompare(image, "status", Image.Ready);
        return Qt.size(image.implicitWidth, image.implicitHeight);
    }

    function test_editedPictures_data() {
        return [{ tag: "v2" }, { tag: "v3" }, { tag: "v4" }];
    }

    // Widget, large view, strip and kept photos.
    function test_editedPictures(data) {
        compare(sizeOf(function(done) {
            API.loadPhoto(server + data.tag, "key", "edited-photo", done);
        }), edited);
    }

    function test_editedCovers_data() {
        return test_editedPictures_data();
    }

    // Tiles of the settings.
    function test_editedCovers(data) {
        compare(sizeOf(function(done) {
            API.loadCover(server + data.tag, "key", "edited-cover", done);
        }), edited);
    }
}
