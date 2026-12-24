import QtQuick
import QtTest
import "../../contents/ui"
import "../../contents/ui/ImmichApi.js" as API
import "../../contents/ui/PhotoSource.js" as Source
import "../../contents/ui/SourceMix.js" as Mix

// The rounds of a mix: one answer each, nothing skipped, small sources known as such.
FeedServerCase {
    id: test
    name: "MixRounds"
    when: windowShown
    width: 400
    height: 300
    visible: true

    Component { id: slideshows; SlideshowView { width: 200; height: 150; intervalSeconds: 3600 } }

    function i18n(text) {
        const args = Array.from(arguments).slice(1);
        return text.replace(/%(\d)/g, function(all, n) { return args[n - 1]; });
    }

    function ago(years) {
        const date = new Date();
        date.setFullYear(date.getFullYear() - years);
        date.setDate(date.getDate() - 1);
        return Qt.formatDate(date, "yyyy-MM-dd");
    }

    // e.g. "many-0003:2023-12-24,…": one photo of each of `count` years
    function yearly(name, count) {
        const days = [];
        for (let years = 0; years < count; years++) {
            days.push(name + "-" + String(years).padStart(4, "0") + ":" + ago(years));
        }
        return days.join();
    }

    function ids(photos) {
        return photos.map(function(p) { return p.id; });
    }

    function given(photos, kind) {
        return photos.filter(function(p) { return p.from === kind; }).length;
    }

    function mix(kinds, changes) {
        return Mix.open(Object.assign({ server: server, key: "key", kind: kinds, count: 30,
                                        shuffle: false, hidden: [], ids: [] }, changes));
    }

    // tryVerify looks every 50 ms only, too slow for thousands of rounds.
    function soon(isDone) {
        const end = Date.now() + 5000;
        while (!isDone() && Date.now() < end) {
            wait(1);
        }
        verify(isDone());
    }

    function asked() {
        let count = -1;
        API._json(server, "", "requests?bodies=1", null, function(err, all) { count = all.length; });
        soon(function() { return count >= 0; });
        return count;
    }

    // A round, which must come once.
    function round(open, hidden = []) {
        const got = [];
        Mix.nextBatch(open, function(err, photos) { got.push(photos); }, hidden);
        soon(function() { return got.length > 0; });
        compare(got.length, 1);
        return got[0];
    }

    // Both sources under way through more than one batch: a refresh answers at once.
    function test_refreshUnderWay() {
        change("many=600");
        const open = mix("recent favorites", { count: null });
        const seen = {};
        for (let turn = 0; turn < 40; turn++) {
            Mix.renew(open);
            round(open).forEach(function(p) { seen[p.id] = true; });
        }
        // 600 many-… and 600 favorites
        const found = Object.keys(seen);
        compare(found.filter(function(id) { return id.startsWith("many"); }).length, 600);
        compare(found.filter(function(id) { return id.startsWith("favorite"); }).length, 600);
    }

    // Several small albums in "shuffle" come in more than one batch.
    function test_smallAlbums() {
        change("many=600&extra=a:5,b:5");
        const open = mix("recent album", { ids: ["album:a", "album:b"], shuffle: true });
        round(open);
        round(open);
        const before = searched();
        let recent = 0, album = 0;
        for (let turn = 0; turn < 20; turn++) {
            const photos = round(open);
            recent += given(photos, "recent");
            album += given(photos, "album");
        }
        compare([recent, album], [200, 200]);
        compare(searched() - before, 0);
    }

    // The years of a season come in several batches, too.
    function test_seasonAll() {
        change("many=12&taken=" + yearly("many", 12) + "," + yearly("favorite", 12));
        const open = mix("recent favorites", { count: null, inSeason: true });
        round(open);
        round(open);
        const before = searched();
        let recent = 0, favorites = 0;
        for (let turn = 0; turn < 20; turn++) {
            const photos = round(open);
            recent += given(photos, "recent");
            favorites += given(photos, "favorites");
        }
        compare([recent, favorites], [240, 240]);
        compare(searched() - before, 0);
    }

    // "Random" with a fixed number draws anew at the end of each list, as on its own. The fake
    // server draws the same each time, so the requests tell.
    function test_randomFixed() {
        change("many=3000");
        const open = mix("favorites random", { count: 30 });
        round(open);
        const before = searched();
        for (let turn = 0; turn < 10; turn++) {
            compare(given(round(open), "random"), 30);
        }
        const asked = searches().slice(before);
        compare(asked.length, 10);
        verify(asked.every(function(s) { return s[0].includes("search/random"); }), asked[0][0]);
    }

    // "Random" in season reads years until it has the number.
    function test_randomSeason() {
        change("many=12&taken=" + yearly("many", 12));
        const open = Source.open({ server: server, key: "key", kind: "random", ids: [], count: 30,
                                   shuffle: false, hidden: [], inSeason: true });
        compare(batch(open).photos.length, 12);
    }

    // The photo on screen leads the next round: the slideshow goes on behind it.
    function test_slideshow() {
        change("extra=a:62");
        const list = createTemporaryObject(feeds, test, {
            serverUrl: server, apiKey: "key", kind: "favorites album", ids: ["album:a"], count: 30
        });
        tryVerify(function() { return !list.loading && list.photos.length > 0; });
        const view = createTemporaryObject(slideshows, test, { feed: list });
        const seen = {};
        for (let turn = 0; turn < 150; turn++) {
            tryVerify(function() { return view.isCovering && !list.loading; });
            const before = view.shownId;
            seen[before] = true;
            view.advance();
            tryVerify(function() { return view.shownId !== before; });
        }
        compare(Object.keys(seen).filter(function(id) { return id.startsWith("a-"); }).length, 62);
        compare(Object.keys(seen).filter(function(id) { return id.startsWith("favorite"); }).length, 30);
    }

    // Two portraits side by side, also over the change of a round: neither comes again at once.
    function test_pairs_data() {
        return [{ tag: "a round which moves on", size: 9 }, { tag: "the same round", size: 3 }];
    }

    function test_pairs(data) {
        change("extra=a:" + data.size);
        const list = createTemporaryObject(feeds, test, {
            serverUrl: server, apiKey: "key", kind: "album themes", ids: ["album:a", "themes:=posed"], count: 3
        });
        const view = createTemporaryObject(slideshows, test, { feed: list, width: 640, height: 360 });
        const seen = function() { return [view.shownId, view.partnerId].filter(Boolean); };
        let pairs = 0;
        for (let turn = 0; turn < 40; turn++) {
            tryVerify(function() { return view.shownId !== "" && view.isCovering && !list.loading; });
            const before = seen();
            pairs += before.length > 1 ? 1 : 0;
            view.advance();
            tryVerify(function() { return view.shownId !== before[0]; });
            tryVerify(function() { return view.isCovering; });
            verify(seen().every(function(id) { return !before.includes(id); }),
                   "turn " + turn + ": " + before + " -> " + seen());
        }
        verify(pairs > 2, pairs);
    }

    // The same numbers on every run
    function chance(seed) {
        let state = seed;
        return function(below) {
            state = (Math.imul(state, 1664525) + 1013904223) | 0;
            return (state >>> 8) % below;
        };
    }

    // Sources without a photo in common: "favorites" (500), an album and the memories of the day.
    function draw(next) {
        const names = function(name, size) {
            return Array.from({ length: size }, function(x, n) { return name + String(n).padStart(4, "0"); });
        };
        const memories = ["own", "daughters", "other-album"].slice(0, 1 + next(3));
        const album = names("a-", 1 + next(40));
        const kinds = [["favorites", "album"], ["album", "memories"], ["favorites", "album", "memories"],
                       ["favorites", "memories"]][next(4)];
        return { kinds: kinds, count: [7, 30, null][next(3)], shuffle: next(2) === 1,
                 lists: { favorites: names("favorite-", 600), album: album, memories: memories },
                 archived: [], hidden: [] };
    }

    function library(setup) {
        const parts = ["many=20", "extra=a:" + setup.lists.album.length,
                       "memories=" + setup.lists.memories.join()];
        if (setup.archived.length > 0) {
            parts.push("archived=" + setup.archived.join());
        }
        return parts.join("&");
    }

    // What a source may give: its list, without the number it may be cut to
    function held(setup, kind) {
        const list = setup.lists[kind].filter(function(id) {
            return !setup.archived.includes(id) && !setup.hidden.includes(id);
        });
        const isCut = setup.count !== null && kind === "favorites";
        return isCut ? list.slice(0, setup.count - setup.hidden.length) : list;
    }

    // Equal shares: who gives less than another has no more.
    function checkShares(setup, photos) {
        const counts = setup.kinds.map(function(kind) { return given(photos, kind); });
        const most = Math.max(...counts);
        setup.kinds.forEach(function(kind, at) {
            verify(counts[at] >= Math.min(most, held(setup, kind).length),
                   JSON.stringify([setup.kinds, setup.count, counts, at, held(setup, kind).length]));
        });
    }

    function happen(next, open, setup) {
        const what = next(6);
        const kind = setup.kinds[next(setup.kinds.length)];
        const id = setup.lists[kind][next(Math.min(10, setup.lists[kind].length))];
        if (what === 0) {
            Mix.renew(open);
        } else if (what === 1 && setup.hidden.length < 3) {
            setup.hidden.push(id);
        } else if (what === 2 && setup.archived.length < 3) {
            setup.archived.push(id);
            change(library(setup));
        }
    }

    function test_random_data() {
        return [1, 2, 3, 4, 5, 6, 7, 8].map(function(seed) { return { tag: String(seed), seed: seed }; });
    }

    function test_random(data) {
        const next = chance(data.seed);
        const setup = draw(next);
        change(library(setup));
        const open = mix(setup.kinds.join(" "), { count: setup.count, shuffle: setup.shuffle,
                                                  ids: ["album:a"] });
        const one = function() {
            const before = asked();
            const photos = round(open, setup.hidden);
            const requests = asked() - before;
            verify(requests <= 8, requests);
            compare(new Set(ids(photos)).size, photos.length);
            verify(ids(photos).every(function(id) { return !setup.hidden.includes(id); }));
            return photos;
        };
        for (let step = 0; step < 30; step++) {
            happen(next, open, setup);
            checkShares(setup, one());
        }

        // Then, left alone, everything comes round.
        Mix.renew(open);
        one();
        const seen = {};
        const rounds = setup.count === null ? 120 : 45;
        for (let turn = 0; turn < rounds; turn++) {
            one().forEach(function(p) { seen[p.id] = true; });
        }
        setup.kinds.forEach(function(kind) {
            const missing = held(setup, kind).filter(function(id) { return !seen[id]; });
            compare(missing, []);
        });
    }
}
