import QtQuick
import QtTest
import "../../contents/ui/ImmichApi.js" as API

// Which photos a source brings, against tests/fake_immich.py.
TestCase {
    name: "PhotoSources"

    readonly property string server: "http://127.0.0.1:18283"
    readonly property int answerTimeout: 5000

    function versions() {
        return [{ tag: "v2" }, { tag: "v3" }, { tag: "v4" }];
    }

    // Runs fetch(serverUrl, callback) and returns the ids it brought, sorted.
    function ids(version, fetch) {
        const answer = { done: false, error: null, assets: [] };
        fetch(server + "/" + version, function(err, assets) {
            answer.error = err;
            answer.assets = assets || [];
            answer.done = true;
        });
        tryVerify(function() { return answer.done; }, answerTimeout);
        compare(answer.error, null);
        return answer.assets.map(function(a) { return a.id; }).sort().join(" ");
    }

    // Someone shares an album: their photos count too, on every server version.
    function test_sharedAlbum_data() { return versions(); }
    function test_sharedAlbum(data) {
        compare(ids(data.tag, function(url, done) {
            API.fetchAlbum(url, "key", "shared", done);
        }), "daughters own");
    }

    function test_twoAlbums_data() { return versions(); }
    function test_twoAlbums(data) {
        compare(ids(data.tag, function(url, done) {
            API.fetchAlbum(url, "key", "shared,second", done);
        }), "daughters other-album own");
    }

    function test_recentWithoutArchive_data() { return versions(); }
    function test_recentWithoutArchive(data) {
        compare(ids(data.tag, function(url, done) {
            API.fetchRecent(url, "key", 30, done);
        }), "other-album own");
    }

    function test_randomWithoutArchive_data() { return versions(); }
    function test_randomWithoutArchive(data) {
        compare(ids(data.tag, function(url, done) {
            API.fetchRandom(url, "key", 30, done);
        }), "other-album own");
    }
}
