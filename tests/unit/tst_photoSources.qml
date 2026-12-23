import QtQuick
import QtTest
import "../../contents/ui/ErrorKinds.js" as Errors
import "../../contents/ui/ImmichApi.js" as API
import "../../contents/ui/PhotoSource.js" as Source

// Which photos a source brings, against tests/fake_immich.py.
TestCase {
    name: "PhotoSources"

    readonly property string server: "http://127.0.0.1:18283"
    readonly property int answerTimeout: 5000

    function versions() {
        return [{ tag: "v2" }, { tag: "v3" }, { tag: "v4" }];
    }

    function open(version, changes) {
        return Source.open(Object.assign({
            server: server + "/" + version, key: "key", kind: "recent", ids: [], count: 30, shuffle: false
        }, changes));
    }

    // Calls start(callback) and waits for { error, result }.
    function answer(start) {
        const got = { done: false, error: null, result: null };
        start(function(error, result) {
            got.error = error;
            got.result = result;
            got.done = true;
        });
        tryVerify(function() { return got.done; }, answerTimeout);
        return got;
    }

    function batch(source) {
        const got = answer(function(done) { Source.nextBatch(source, done); });
        compare(got.error, null);
        return got.result.map(function(a) { return a.id; });
    }

    function ids(version, changes) {
        return batch(open(version, changes)).sort().join(" ");
    }

    // Someone shares an album: their photos count too, on every server version.
    function test_sharedAlbum_data() { return versions(); }
    function test_sharedAlbum(data) {
        compare(ids(data.tag, { kind: "album", ids: ["shared"] }), "daughters own");
    }

    function test_twoAlbums_data() { return versions(); }
    function test_twoAlbums(data) {
        compare(ids(data.tag, { kind: "album", ids: ["shared", "second"] }), "daughters other-album own");
    }

    function test_goneAlbumKeepsOthers_data() { return versions(); }
    function test_goneAlbumKeepsOthers(data) {
        compare(ids(data.tag, { kind: "album", ids: ["gone", "second"] }), "other-album");
    }

    function test_onlyGoneAlbum() {
        const source = open("v4", { kind: "album", ids: ["gone"] });
        compare(answer(function(done) { Source.nextBatch(source, done); }).error.kind, Errors.ErrorKind.GONE);
    }

    // A server whose ping leads elsewhere by now: a deleted album is still skipped.
    function test_goneAlbumRedirected() {
        change("redirect=http://localhost:18283");
        const source = open("v4", { kind: "album", ids: ["gone", "second"] });
        const got = answer(function(done) { Source.nextBatch(source, done); });
        change("");
        compare(got.error, null);
        compare(got.result.map(function(a) { return a.id; }), ["other-album"]);
    }

    // Fails every search for that person until the next call with "".
    function change(query) {
        answer(function(done) { API._json(server + "/v4", "", "change?" + query, null, done); });
    }

    function test_gonePersonKeepsOthers() {
        change("fail=404&only=p1");
        compare(ids("v4", { kind: "people", ids: ["p1", "p2"] }), "other-album own");

        const source = open("v4", { kind: "people", ids: ["p1"] });
        const got = answer(function(done) { Source.nextBatch(source, done); });
        change("");
        compare(got.error.kind, Errors.ErrorKind.GONE);
    }

    function test_recentWithoutArchive_data() { return versions(); }
    function test_recentWithoutArchive(data) {
        compare(ids(data.tag, {}), "other-album own");
    }

    function test_randomWithoutArchive_data() { return versions(); }
    function test_randomWithoutArchive(data) {
        compare(ids(data.tag, { kind: "random" }), "other-album own");
    }

    // 600 favorites come in batches of 250, each photo once, by page or by cursor.
    function test_allInBatches_data() { return versions(); }
    function test_allInBatches(data) {
        const source = open(data.tag, { kind: "favorites", count: null });
        const sizes = [];
        const seen = new Set();
        while (Source.hasMore(source)) {
            const got = batch(source);
            sizes.push(got.length);
            got.forEach(function(id) { seen.add(id); });
        }
        compare(sizes, [250, 250, 100]);
        compare(seen.size, 600);
    }

    function test_countIsOneBatch() {
        const source = open("v4", { kind: "favorites", count: 40 });
        compare(batch(source).length, 40);
        verify(!Source.hasMore(source));
    }

    // The ping answers without a key; the check must not.
    function test_checkKey_data() {
        return [
            { tag: "right", key: "key", kind: undefined },
            { tag: "wrong", key: "typo", kind: Errors.ErrorKind.KEY },
            { tag: "web page", server: "/web", key: "key", kind: Errors.ErrorKind.SERVER },
            { tag: "nothing there", server: "/nothing", key: "key", kind: Errors.ErrorKind.SERVER }
        ];
    }
    function test_checkKey(data) {
        const got = answer(function(done) { API.checkKey(server + (data.server || "/v4"), data.key, done); });
        compare(got.error?.kind, data.kind);
    }

    function test_cleanUrl_data() {
        return [
            { tag: "slash", typed: " https://photos.example.org/ ", url: "https://photos.example.org" },
            { tag: "no scheme", typed: "photos.example.org", url: "https://photos.example.org" },
            { tag: "port", typed: "nas:2283", url: "https://nas:2283" },
            { tag: "http", typed: "http://nas:2283", url: "http://nas:2283" },
            { tag: "empty", typed: " ", url: "" }
        ];
    }
    function test_cleanUrl(data) {
        compare(API.cleanUrl(data.typed), data.url);
    }

    function test_errorKinds_data() {
        return [
            { tag: "no server", server: "http://127.0.0.1:9", key: "key", kind: Errors.ErrorKind.UNREACHABLE },
            { tag: "wrong key", server: server + "/v4", key: "typo", kind: Errors.ErrorKind.KEY },
            { tag: "no rights", server: server + "/v4", key: "key-without-rights", kind: Errors.ErrorKind.PERMISSION }
        ];
    }
    function test_errorKinds(data) {
        const source = open("v4", { server: data.server, key: data.key });
        compare(answer(function(done) { Source.nextBatch(source, done); }).error.kind, data.kind);
    }

    function test_peopleOfAllPages() {
        const got = answer(function(done) { API.fetchPeople(server + "/v4", "key", done); });
        compare(got.result.map(function(p) { return p.id; }), ["p0", "p1", "p2", "p3", "p4"]);
    }

    function test_base64Fallback() {
        compare(API.encodeBase64(new Uint8Array([0, 239, 222, 205])), "AO/ezQ==");
        compare(API.encodeBase64(new Uint8Array([0, 239, 222])), "AO/e");
    }
}
