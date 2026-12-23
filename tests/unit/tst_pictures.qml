import QtQuick
import QtTest
import "../../contents/ui/ImmichApi.js" as API
import "../../contents/ui/PictureFormat.js" as Pictures

// No picture reaches an Image that Qt cannot read: Qt would write the photo into the log.
TestCase {
    id: test
    name: "Pictures"

    readonly property string server: "http://127.0.0.1:18283/v4"
    readonly property string noWebp: "picture format webp not supported, install qt6-imageformats"

    function cleanup() {
        Pictures.webp.isReadable = null;
    }

    // Calls ask(callback) and waits for what comes back.
    function answerOf(ask) {
        const got = { count: 0, err: null, uri: null };
        ask(function(err, uri) {
            got.count++;
            got.err = err;
            got.uri = uri;
        });
        tryCompare(got, "count", 1);
        return got;
    }

    function cover(id) {
        return answerOf(function(done) { API.loadCover(server, "key", id, done); });
    }

    function photo(id) {
        return answerOf(function(done) { API.loadPhoto(server, "key", id, done); });
    }

    // The sizes asked for while load() ran.
    function sizes(load) {
        const asked = function() {
            const got = { paths: null };
            API._json(server, "", "requests", null, function(err, paths) { got.paths = paths; });
            tryVerify(function() { return got.paths !== null; });
            return got.paths;
        };
        const before = asked().length;
        load();
        return asked().slice(before).filter(function(p) { return p.includes("size="); })
            .map(function(p) { return p.split("size=")[1]; });
    }

    function test_cover_data() {
        return [
            { tag: "with WebP", isReadable: true, type: "webp", sizes: ["thumbnail"] },
            { tag: "without", isReadable: false, type: "png", sizes: ["thumbnail", "preview"] },
        ];
    }

    function test_cover(data) {
        Pictures.webp.isReadable = data.isReadable;
        let got = null;
        compare(sizes(function() { got = cover("own"); }), data.sizes);
        verify(got.uri.startsWith("data:image/" + data.type + ";base64,"), got.uri);
    }

    // No size that can be read: the tile keeps its icon.
    function test_coverOnlyWebp() {
        Pictures.webp.isReadable = false;
        const got = cover("webp-one");
        verify(got.err !== null);
        compare(got.uri, null);
    }

    function test_broken_data() {
        return [{ tag: "damaged-one" }, { tag: "truncated-one" }];
    }

    function test_broken(data) {
        for (const got of [photo(data.tag), cover(data.tag)]) {
            compare(got.err.detail, "unreadable picture");
            compare(got.uri, null);
        }
    }

    function test_photoWithoutWebp() {
        Pictures.webp.isReadable = false;
        const got = photo("webp-one");
        compare(got.err.detail, noWebp);
        compare(got.uri, null);
    }

    // Asked once, by reading one pixel: true with qt6-imageformats, false without.
    function test_findsOut() {
        const got = photo("webp-one");
        compare(typeof Pictures.webp.isReadable, "boolean");
        compare(got.uri !== null, Pictures.webp.isReadable);
    }
}
