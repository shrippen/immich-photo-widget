import QtQuick
import QtTest
import "../../contents/ui"
import "../../contents/ui/ImmichApi.js" as API
import "../../contents/ui/SourceMix.js" as Mix

// Base of the tests of sources against the fake server.
TestCase {
    id: test

    readonly property string host: "http://127.0.0.1:18283/"
    readonly property string server: host + "v4"

    readonly property Component feeds: Component { PhotoFeed {} }

    function init() {
        change("");
    }

    function cleanupTestCase() {
        change("");
    }

    function ask(path) {
        const got = { done: false, data: null };
        API._json(server, "", path, null, function(err, data) {
            got.data = data;
            got.done = true;
        });
        tryVerify(function() { return got.done; });
        return got.data;
    }

    function change(query) {
        ask("change?" + query);
    }

    // All searches so far, each [path, body].
    function searches() {
        return ask("requests?bodies=1");
    }

    function searched() {
        return searches().length;
    }

    function batch(source) {
        const got = { done: false };
        Mix.nextBatch(source, function(err, photos) {
            got.err = err;
            got.photos = photos;
            got.done = true;
        });
        tryVerify(function() { return got.done; });
        return got;
    }

    function feed(changes) {
        return createTemporaryObject(feeds, test, Object.assign(
            { serverUrl: server, apiKey: "key" }, changes));
    }
}
