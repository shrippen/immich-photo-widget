import QtQuick
import QtTest
import "../../contents/ui"
import "../../contents/ui/ErrorKinds.js" as Errors
import "../../contents/ui/ImmichApi.js" as API
import "../../contents/ui/PhotoSource.js" as Source
import "../../contents/ui/Themes.js" as Themes

// "Themes": Immich searches the photos by what is in them.
TestCase {
    id: test
    name: "Themes"

    readonly property string server: "http://127.0.0.1:18283/v4"

    Component { id: feeds; PhotoFeed {} }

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

    // The bodies of the smart searches since `before`, a number of all searches.
    function searches(before) {
        return ask("requests?bodies=1").slice(before).filter(function(search) {
            return search[0].includes("search/smart");
        }).map(function(search) { return search[1]; });
    }

    function searched() {
        return ask("requests?bodies=1").length;
    }

    function source(changes, version = "v4") {
        return Source.open(Object.assign({
            server: "http://127.0.0.1:18283/" + version, key: "key", kind: Source.Kind.THEMES,
            ids: ["beach", "snow"], count: 3, shuffle: false, hidden: []
        }, changes));
    }

    function batch(open) {
        const got = { done: false };
        Source.nextBatch(open, function(err, photos) {
            got.err = err;
            got.ids = photos ? photos.map(function(p) { return p.id; }) : null;
            got.done = true;
        });
        tryVerify(function() { return got.done; });
        return got;
    }

    function feed(changes) {
        return createTemporaryObject(feeds, test, Object.assign(
            { serverUrl: server, apiKey: "key", kind: Source.Kind.THEMES, ids: ["beach"] }, changes));
    }

    function test_chosen_data() {
        return [
            { tag: "nothing", themes: "", word: "", ids: [] },
            { tag: "two", themes: "beach snow", word: "", ids: ["beach", "snow"] },
            { tag: "unknown and twice", themes: " beach  moon beach", word: "  ", ids: ["beach"] },
            { tag: "word too", themes: "food", word: " vintage car ", ids: ["food", "=vintage car"] },
            { tag: "word as a name", themes: "", word: "snow", ids: ["=snow"] }
        ];
    }

    function test_chosen(data) {
        compare(Source.chosen(Source.Kind.THEMES, { themes: data.themes, themeWord: data.word }), data.ids);
    }

    function test_toggle() {
        compare(Themes.toggle("", "snow"), "snow");
        // In the order of the tiles, unknown names go.
        compare(Themes.toggle("snow moon", "beach"), "beach snow");
        compare(Themes.toggle("beach snow", "beach"), "snow");
    }

    function test_versions_data() {
        return ["v2", "v3", "v4"].map(function(v) { return { tag: v, version: v }; });
    }

    // One search per theme, the best first, photos only, nothing archived.
    function test_versions(data) {
        const before = searched();
        const open = source({}, data.version);
        const got = batch(open);

        compare(got.err, null);
        // Each photo once, in the order in which the answers came.
        compare(got.ids.sort(), ["other-album", "own"]);
        compare(batch(source({ ids: ["snow"] }, data.version)).ids, ["other-album", "own"]);
        const bodies = searches(before).slice(0, 2).sort(function(a, b) { return a.query.localeCompare(b.query); });
        compare(bodies.map(function(b) { return b.query; }), ["a beach by the sea", "snow"]);
        for (const body of bodies) {
            compare(body.size, 3);
            compare(body.language, "en");
            compare(body.type, "IMAGE");
            compare(body.visibility, "timeline");
        }
        // Only the best: never a second page.
        verify(!Source.hasMore(open));
    }

    function test_ownWord() {
        const before = searched();
        batch(source({ ids: ["=vintage car"] }));
        const body = searches(before)[0];
        compare(body.query, "vintage car");
        compare(body.language, Qt.locale().name.replace("_", "-"));
    }

    // Immich sets no limit of its own to what it ranks.
    function test_onlyBest_data() {
        return [
            { tag: "all photos", count: null, size: 100 },
            { tag: "many", count: 500, size: 100 },
            { tag: "few", count: 30, size: 30 }
        ];
    }

    function test_onlyBest(data) {
        const before = searched();
        const open = source({ ids: ["=many"], count: data.count, shuffle: true });
        compare(batch(open).ids.length, data.size);
        compare(searches(before)[0].size, data.size);
        verify(!Source.hasMore(open));
        verify(!Source.isComplete(open));
    }

    function test_off_data() {
        const rows = [];
        for (const version of ["v2", "v3", "v4"]) {
            rows.push({ tag: version + " off", version: version, smart: "off" });
            rows.push({ tag: version + " none", version: version, smart: "none" });
        }
        return rows;
    }

    function test_off(data) {
        change("smart=" + data.smart);
        compare(batch(source({}, data.version)).err.kind, Errors.ErrorKind.NO_SEARCH);
    }

    // A proxy says 404 about everything while Immich starts; that is no missing search.
    function test_away() {
        change("fail=404");
        compare(batch(source({})).err.kind, Errors.ErrorKind.SERVER);
    }

    function test_otherRefusal() {
        change("fail=400");
        compare(batch(source({})).err.kind, Errors.ErrorKind.SERVER);
    }

    // Immich answers 500 while its machine learning is away: that is no broken server, and passes.
    function test_searchAway() {
        change("fail=500&only=smart");
        compare(batch(source({})).err.kind, "searchAway");
        const list = feed({ ids: ["snow"], firstRetry: 100 });
        tryCompare(list, "error", "searchAway");
        verify(Errors.isOutage(list.error));
        change("");
        tryVerify(function() { return list.photos.length > 0; });
    }

    // The word is named only where it is all that was searched for.
    function test_wordAmongTiles() {
        compare(feed({ ids: ["snow", "=Oldtimer"] }).word, "");
        compare(feed({ ids: ["=Oldtimer"] }).word, "Oldtimer");
    }

    function test_feedNothingChosen() {
        const list = feed({ ids: [] });
        tryCompare(list, "error", Errors.ErrorKind.NO_THEME);
    }

    function test_feedNothingFound() {
        const list = feed({ ids: ["=nothing"] });
        tryCompare(list, "error", Errors.ErrorKind.NO_MATCH);
        compare(list.word, "nothing");
    }

    function test_feedHidden() {
        const list = feed({ hidden: ["own"] });
        tryVerify(function() { return list.photos.length > 0; });
        verify(list.photos.every(function(p) { return p.id !== "own"; }));
        compare(list.word, "");
    }
}
