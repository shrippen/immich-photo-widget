import QtQuick
import QtTest
import "../../contents/ui"
import "../../contents/ui/ErrorKinds.js" as Errors
import "../../contents/ui/PhotoSource.js" as Source
import "../../contents/ui/SourceMix.js" as Mix

// Several sources at once: each gives as much, spread over each round.
FeedServerCase {
    id: test
    name: "Mix"

    Component { id: states; WidgetState {} }
    Component {
        id: days
        DailyPhotoView {
            widgetId: "mix"
            sourceId: "none"
            feed: FakeFeed {}
        }
    }
    Component {
        id: configs
        QtObject {
            property string serverUrl: ""
            property int keyRevision: 0
            property bool setupOpen: false
            property string contentSource: "recent"
            property string albumId: ""
            property string viewMode: "slideshow"
            property int photoCount: 4
            property bool useAllPhotos: false
            property bool shufflePhotos: false
            property int refreshInterval: 3600
            property var hiddenPhotos: []
        }
    }

    function source(kinds, changes, version = "v4") {
        const settings = Object.assign({ server: host + version, key: "key", kind: kinds, count: 4,
                                         shuffle: false, hidden: [], ids: [] }, changes);
        return Mix.open(settings);
    }

    function froms(photos) {
        return photos.map(function(p) { return p.from; });
    }

    function names(photos) {
        return photos.map(function(p) { return p.id; });
    }

    function test_kinds_data() {
        return [
            { tag: "old value", text: "album", kinds: ["album"] },
            { tag: "order of the table", text: "people recent", kinds: ["recent", "people"] },
            { tag: "unknown passed over", text: "moon favorites moon", kinds: ["favorites"] },
            { tag: "nothing known", text: "moon", kinds: ["recent"] },
            { tag: "empty", text: "", kinds: ["recent"] }
        ];
    }

    function test_kinds(data) {
        compare(Source.kinds(data.text), data.kinds);
    }

    function test_toggle() {
        compare(Source.toggle("album", "recent"), "recent album");
        compare(Source.toggle("recent album", "recent"), "album");
        // The last one stays.
        compare(Source.toggle("album", "album"), "album");
    }

    // One source is as ever: the same name, the same requests.
    function test_one() {
        const settings = createTemporaryObject(configs, test, { contentSource: "album", albumId: "shared" });
        const state = createTemporaryObject(states, test, { settings: settings });
        compare(state.feed.ids, ["shared"]);
        compare(state.feed.kind, "album");
        verify(!Mix.isMix(source("album", { ids: ["shared"] })));

        const before = searched();
        verify(!Mix.isMix(source("recent", {})));
        const got = batch(source("recent", {}));
        compare(searched() - before, 1);
        verify(got.photos.every(function(p) { return p.from === undefined; }));
    }

    function test_names_() {
        compare(Mix.ids("recent album themes", { albumId: "a,b", themes: "snow", themeWord: "Oma: 1" }),
                ["album:a", "album:b", "themes:snow", "themes:=Oma: 1"]);
        compare(Mix.wordOf(["themes:=Oma: 1"]), "Oma: 1");
        compare(Mix.wordOf(["album:a", "themes:=Oma: 1"]), "");
        compare(Mix.canonical("album recent"), "recent album");
    }

    // A large one goes on where it was, a small one begins again; both give as much.
    function test_rounds() {
        change("many=20");
        const mix = source("recent album", { ids: ["album:second"] });
        change("many=20&added=1");
        const first = batch(mix);
        compare(first.err, null);
        const recent = first.photos.filter(function(p) { return p.from === "recent"; });
        compare(names(recent), ["many-0000", "many-0001", "many-0002", "many-0003"]);
        const second = batch(mix);
        compare(names(second.photos.filter(function(p) { return p.from === "recent"; })),
                ["many-0004", "many-0005", "many-0006", "many-0007"]);
    }

    function test_spread() {
        // "shared" has the own photos of ASSETS, "second" only one.
        const mix = source("recent album", { ids: ["album:second"] });
        change("many=20");
        const got = batch(mix);
        compare(froms(got.photos), ["recent", "recent", "album", "recent", "recent"]);
        // The small one is there again in the next round, never twice in one.
        const next = batch(mix);
        compare(froms(next.photos), froms(got.photos));
        compare(new Set(names(next.photos)).size, next.photos.length);
    }

    function test_once() {
        // Every photo of the album is among the recent ones, too: once a round.
        const got = batch(source("recent album", { ids: ["album:shared"], count: 10 }, "v2"));
        compare(new Set(names(got.photos)).size, got.photos.length);
        verify(names(got.photos).includes("daughters"));
    }

    function test_trouble_data() {
        return [
            { tag: "album gone", ids: ["album:nothing-there"], kinds: "recent album", change: "" },
            { tag: "search off", ids: ["themes:snow"], kinds: "recent themes", change: "smart=off" },
            { tag: "nothing chosen", ids: [], kinds: "recent people", change: "" },
            { tag: "no memory today", ids: [], kinds: "recent memories", change: "memories=none" }
        ];
    }

    // One source in trouble does not stop the others.
    function test_trouble(data) {
        change(data.change);
        const got = batch(source(data.kinds, { ids: data.ids }));
        compare(got.err, null);
        verify(got.photos.length > 0);
        verify(got.photos.every(function(p) { return p.from === "recent"; }));
    }

    // The picture search away: the other sources go on, and the log says so once, not every round.
    function test_searchAway() {
        change("fail=500&only=smart");
        ignoreWarning("Immich Photo Widget: searchAway (HTTP 500)");
        const list = feed({ kind: "recent themes", ids: ["themes:snow"], count: 4 });
        tryVerify(function() { return list.photos.length > 0; });
        compare(list.error, Errors.ErrorKind.NONE);

        failOnWarning(/searchAway/);
        const before = searched();
        list.reachedEnd();
        tryVerify(function() { return !list.loading; });
        // A new round alone asks for nothing.
        compare(searched(), before);
        compare(list.error, Errors.ErrorKind.NONE);
    }

    function test_allInTrouble() {
        change("smart=off");
        const got = batch(source("album themes", { ids: ["album:nothing-there", "themes:snow"] }));
        verify([Errors.ErrorKind.GONE, Errors.ErrorKind.NO_SEARCH].includes(got.err.kind));
    }

    function test_away() {
        change("fail=503");
        compare(batch(source("recent favorites", {})).err.kind, Errors.ErrorKind.SERVER);
    }

    function test_remembered() {
        const mix = source("recent memories", {});
        const got = batch(mix);
        verify(mix.remembered.length > 0);
        verify(mix.day !== "");
        verify(!mix.remembered.includes("favorite-0000"));
        verify(got.photos.some(function(p) { return p.from === "memories"; }));
    }

    // Asked anew, new photos of a large source come with the next round.
    function test_renew() {
        change("many=20");
        const mix = source("recent album", { ids: ["album:second"] });
        batch(mix);
        change("many=20&new=fresh");
        Mix.renew(mix);
        const got = batch(mix);
        compare(got.err, null);
        verify(names(got.photos).includes("fresh"));
    }

    function test_feed() {
        change("many=12");
        const list = feed({ kind: "recent album", ids: ["album:second"], count: 4 });
        tryVerify(function() { return list.photos.length === 5; });
        compare(list.error, Errors.ErrorKind.NONE);
        const first = names(list.photos);
        list.reachedEnd();
        tryVerify(function() { return !list.loading; });
        // The next round in place of the last, with the photo on screen in front.
        compare(list.photos[0].id, first[first.length - 1]);
        verify(names(list.photos).includes("many-0004"));
        verify(names(list.photos).includes("other-album"));
    }

    // The photo of the day: first one of the sources, then one of its photos.
    function test_photoOfDay() {
        const view = createTemporaryObject(days, test);
        const photos = [{ id: "a", from: "album" }];
        for (let i = 0; i < 9; i++) {
            photos.push({ id: "r" + i, from: "recent" });
        }
        let small = 0;
        for (let i = 0; i < 400; i++) {
            small += view._draw(photos) === "a";
        }
        // Half of them, not a tenth
        verify(small > 140 && small < 260, small);
        compare(view._draw([{ id: "kept" }]), "kept");
    }

    function test_nothingChosen() {
        const list = feed({ kind: "album people", ids: [] });
        tryCompare(list, "error", Errors.ErrorKind.NO_ALBUM);
    }
}
