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
        API._json(server, "", "requests?searched=1", null, function(err, all) { count = all; });
        soon(function() { return count >= 0; });
        return count;
    }

    // Requests of an earlier test, e.g. years of a season read in turn, have all arrived.
    function quiet() {
        let last = -1;
        while (asked() !== last) {
            last = asked();
            wait(50);
        }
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
        quiet();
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
        quiet();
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
        quiet();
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

    // A round which comes after a while, as between two changes of photo: answers have arrived.
    function later(open) {
        wait(30);
        return round(open);
    }

    // Archived while a large source is read for the first time: gone with the reading after it.
    function test_archivedUnderWay() {
        change("extra=a:600");
        const open = mix("favorites album", { ids: ["album:a"], count: null });
        const gone = ["a-0000", "a-0001", "a-0002", "a-0003", "a-0004"];
        for (let turn = 0; turn < 6; turn++) {
            later(open);
        }
        change("extra=a:600&archived=" + gone.join());
        Mix.renew(open);
        const late = [];
        for (let turn = 0; turn < 60; turn++) {
            const found = ids(later(open)).filter(function(id) { return gone.includes(id); });
            if (turn >= 25) {
                late.push(...found);
            }
        }
        compare(late, []);
    }

    // A large source is read anew beside the list, few batches a round.
    function test_requestsAtRefresh() {
        change("extra=a:900");
        const open = mix("favorites album", { ids: ["album:a"], count: null, shuffle: false });
        for (let turn = 0; turn < 20; turn++) {
            round(open);
        }
        change("extra=a:900&archived=a-0500");
        Mix.renew(open);
        let most = 0;
        const seen = [];
        for (let turn = 0; turn < 40; turn++) {
            const before = asked();
            const photos = round(open);
            most = Math.max(most, asked() - before);
            if (turn >= 10) {
                seen.push(...ids(photos));
            }
        }
        // Two batches of each source
        verify(most <= 4, most);
        verify(!seen.includes("a-0500"));
    }

    // "Random" in season takes its turns through all years.
    function test_randomYears() {
        const days = [];
        for (const name of ["many", "favorite"]) {
            for (let n = 0; n < 600; n++) {
                days.push(name + "-" + String(n).padStart(4, "0") + ":" + ago(n % 15));
            }
        }
        change("many=600&taken=" + days.filter(function(d) { return d.startsWith("many"); }).join());
        const open = Source.open({ server: server, key: "key", kind: "random", ids: [], count: 30,
                                   shuffle: false, hidden: [], inSeason: true });
        const years = {};
        for (let turn = 0; turn < 6; turn++) {
            batch(open).photos.forEach(function(p) { years[p.localDateTime.slice(0, 4)] = true; });
        }
        compare(Object.keys(years).length, 15);
    }

    // A large random source in a mix is all but complete once it is held as one list.
    function test_randomLarge() {
        change("many=900&memories=none&dice=1");
        const open = mix("random memories", { count: null });
        for (let turn = 0; turn < 160 && !open.parts[0].isRead; turn++) {
            later(open);
        }
        verify(open.parts[0].isRead);
        // 900 and the two own ones of the library, but for the few chance leaves out, see DRY_BATCHES
        verify(open.parts[0].stock.length >= 894, open.parts[0].stock.length);
    }

    // A reading is never begun again: a small source in season is known as such, also where
    // every round asks it anew.
    function test_seasonRefreshed() {
        const days = yearly("a", 12);
        const many = Array.from({ length: 600 }, function(x, n) {
            return "favorite-" + String(n).padStart(4, "0") + ":" + ago(n % 12);
        });
        change("extra=a:12&dice=1&taken=" + days + "," + many.join());
        const open = mix("favorites album", { ids: ["album:a"], shuffle: true, inSeason: true });
        let photos = [];
        for (let turn = 0; turn < 12; turn++) {
            Mix.renew(open);
            photos = later(open);
        }
        compare([given(photos, "favorites"), given(photos, "album")], [12, 12]);
    }

    // The second to last photo of a round is hidden: the next round follows, not this one again.
    function test_hiddenBeforeTheEnd() {
        failOnWarning(/Binding loop/);
        change("extra=a:200");
        const list = createTemporaryObject(feeds, test, {
            serverUrl: server, apiKey: "key", kind: "favorites album", ids: ["album:a"], count: 20
        });
        tryVerify(function() { return !list.loading && list.photos.length > 0; });
        const view = createTemporaryObject(slideshows, test, { feed: list });
        const on = function() {
            const before = view.shownId;
            view.advance();
            soon(function() { return view.shownId !== before && !list.loading; });
        };
        soon(function() { return view.shownId !== ""; });
        // The one before last of the round which ends with the album's 59th
        const isThere = function() {
            const all = ids(list.photos);
            return all[all.length - 1] === "a-0059" && view.shownId === all[all.length - 2];
        };
        for (let turn = 0; turn < 200 && !isThere(); turn++) {
            on();
        }
        verify(isThere());
        const gone = view.shownId;
        list.hidden = [gone];
        soon(function() { return view.shownId !== gone && !list.loading; });
        const seen = [];
        for (let turn = 0; turn < 12; turn++) {
            if (view.shownId.startsWith("a-")) {
                seen.push(view.shownId);
            }
            on();
        }
        compare(seen.slice(0, 4), ["a-0059", "a-0060", "a-0061", "a-0062"]);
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
    // shape: what a run is about, "any" one else
    function draw(next, shape) {
        const names = function(name, size) {
            return Array.from({ length: size }, function(x, n) { return name + String(n).padStart(4, "0"); });
        };
        const memories = ["own", "daughters", "other-album"].slice(0, 1 + next(3));
        const album = names("a-", next(3) === 0 ? 300 + next(400) : 1 + next(40));
        const kinds = [["favorites", "album"], ["album", "memories"], ["favorites", "album", "memories"],
                       ["favorites", "memories"]][next(4)];
        const setup = { kinds: kinds, count: [7, 30, null][next(3)], shuffle: next(2) === 1, second: [],
                        lists: { favorites: names("favorite-", 600), album: album, memories: memories },
                        archived: [], hidden: [] };
        if (shape === "two large") {
            // Both under way through several batches when a refresh comes
            setup.kinds = ["favorites", "album"];
            setup.count = null;
            setup.shuffle = false;
            setup.lists.album = names("a-", 600 + next(100));
        } else if (shape === "small albums") {
            // In shuffle they come in batches, as two sources in one
            setup.kinds = ["favorites", "album"];
            setup.shuffle = true;
            setup.second = names("b-", 3 + next(20));
            setup.lists.album = names("a-", 3 + next(20));
        }
        return setup;
    }

    // Season, period and "shuffle" with photos of 1 to 20 years, asked anew every `every` rounds.
    function drawTime(next) {
        const names = function(name, size) {
            return Array.from({ length: size }, function(x, n) { return name + String(n).padStart(4, "0"); });
        };
        const album = names("a-", next(4) === 0 ? 100 + next(200) : 3 + next(30));
        const favorites = names("favorite-", 600);
        return { kinds: ["favorites", "album"], count: [30, 30, null][next(3)], shuffle: next(3) > 0,
                 second: [], lists: { favorites: favorites, album: album, memories: [] }, archived: [], hidden: [],
                 years: 1 + next(20), inSeason: next(4) > 0,
                 period: ["all", "all", "all", "year", "fiveYears"][next(5)], every: [1, 1, 3, 17][next(4)] };
    }

    // The year of a photo, counted back from this one
    function yearOf(setup, id) {
        return parseInt(id.slice(-4), 10) % setup.years;
    }

    function library(setup) {
        const extra = "extra=a:" + setup.lists.album.length
                      + (setup.second.length > 0 ? ",b:" + setup.second.length : "");
        const parts = ["many=20", "dice=1", extra,
                       "memories=" + setup.lists.memories.join()];
        if (setup.archived.length > 0) {
            parts.push("archived=" + setup.archived.join());
        }
        if (setup.years) {
            const taken = setup.lists.favorites.concat(setup.lists.album).map(function(id) {
                return id + ":" + ago(yearOf(setup, id));
            });
            parts.push("taken=" + taken.join());
        }
        return parts.join("&");
    }

    // What a source may give: its list, without the number it may be cut to
    function held(setup, kind) {
        const all = kind === "album" ? setup.lists.album.concat(setup.second) : setup.lists[kind];
        const span = { year: 1, fiveYears: 5 }[setup.period] || Infinity;
        const list = all.filter(function(id) {
            return !setup.archived.includes(id) && (!setup.years || yearOf(setup, id) < span);
        });
        const isCut = setup.count !== null && kind === "favorites";
        return (isCut ? list.slice(0, setup.count) : list)
            .filter(function(id) { return !setup.hidden.includes(id); });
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

    // All lists known and new: each gives the share of the smallest, or all it has.
    function checkExactShares(setup, photos) {
        const sizes = setup.kinds.map(function(kind) { return held(setup, kind).length; });
        // Where all are hidden they come along, see one().
        if (sizes.every(function(size) { return size === 0; })) {
            return;
        }
        const smallest = Math.min(...sizes.filter(function(size) { return size > 0; }));
        const share = Math.min(setup.count || 50, Math.max(5, smallest));
        const counts = setup.kinds.map(function(kind) { return given(photos, kind); });
        compare(counts, sizes.map(function(size) { return Math.min(share, size); }),
                JSON.stringify([setup.kinds, setup.count, setup.shuffle, sizes]));
    }

    function happen(next, open, setup) {
        const what = next(6);
        // Which favorites a number in season takes is chance: hiding one of those would tell nothing.
        const isChance = setup.inSeason && setup.count !== null;
        const kind = isChance ? "album" : setup.kinds[next(setup.kinds.length)];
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
        const rows = [];
        for (let seed = 1; seed <= 4; seed++) {
            for (const shape of ["any", "two large", "small albums"]) {
                rows.push({ tag: shape + " " + seed, seed: seed, shape: shape });
            }
        }
        for (let seed = 1; seed <= 12; seed++) {
            rows.push({ tag: "time " + seed, seed: seed, shape: "time" });
        }
        // A seed which once found a fault
        rows.push({ tag: "time 24", seed: 24, shape: "time" });
        return rows;
    }

    // The most searches of one round, with a season: per source and stream at most MAX_FILLS and
    // ROUND_READS batches, each one search per year and the one after, and twice the oldest
    // photo's.
    function searchLimit(setup) {
        if (!setup.years) {
            return 8;
        }
        const batches = 5 + 2;
        return setup.kinds.length * (batches * (setup.years + 2) + 2);
    }

    function test_random(data) {
        const next = chance(data.seed);
        const setup = data.shape === "time" ? drawTime(next) : draw(next, data.shape);
        change(library(setup));
        const open = mix(setup.kinds.join(" "), { count: setup.count, shuffle: setup.shuffle,
                                                  inSeason: setup.inSeason, period: setup.period,
                                                  ids: setup.second.length > 0 ? ["album:a", "album:b"]
                                                                               : ["album:a"] });
        let turns = 0;
        const one = function() {
            // Asked anew all along, where the run is about that
            if (setup.every && turns++ % setup.every === 0) {
                Mix.renew(open);
            }
            const before = asked();
            const photos = round(open, setup.hidden);
            const requests = asked() - before;
            verify(requests <= searchLimit(setup), requests);
            // Never more than can be held and the batch which told that it is too much
            open.parts.forEach(function(part) {
                verify(part.stock.length <= 1250, part.kind + " " + part.stock.length);
            });
            compare(new Set(ids(photos)).size, photos.length);
            // Where all are hidden they come along, so the widget can say so.
            const isLeft = setup.kinds.some(function(kind) { return held(setup, kind).length > 0; });
            verify(!isLeft || ids(photos).every(function(id) { return !setup.hidden.includes(id); }));
            return photos;
        };
        // Under way before the first refresh
        for (let turn = 0; turn < 8; turn++) {
            checkShares(setup, one());
        }
        Mix.renew(open);
        for (let step = 0; step < 30; step++) {
            happen(next, open, setup);
            checkShares(setup, one());
        }

        // Then, without further changes but one more refresh, everything comes round; after 40
        // rounds at the latest the shares are equal.
        Mix.renew(open);
        // At least five of a source a round: the largest list, 700, comes round in 140.
        const rounds = setup.count === null ? 200 : 150;
        // A shuffled list comes in batches, as the rounds need them, until it has all come.
        // A reading beside it then would shuffle the list in the middle of the count.
        const isDrawn = function(part) {
            return !part.isRead && part.pass !== null || part.isRead && part.isDue || part.reader !== null;
        };
        for (let turn = 0; turn < 40 || !setup.every && turn < 1000 && open.parts.some(isDrawn); turn++) {
            one();
        }
        const seen = {};
        for (let turn = 0; turn < rounds; turn++) {
            const photos = one();
            photos.forEach(function(p) { seen[p.id] = true; });
            checkExactShares(setup, photos);
        }
        setup.kinds.forEach(function(kind) {
            const list = held(setup, kind);
            // Which ones is chance where each refresh shuffles anew, and where a number in season is
            // taken from some of the years.
            const isChance = setup.every
                             && (setup.shuffle || setup.inSeason && setup.count !== null && kind === "favorites");
            const missing = isChance ? [] : list.filter(function(id) { return !seen[id]; });
            // "Shuffle" draws by chance and stops after some batches without a new one:
            // about one of several hundred may be missed until the next refresh.
            verify(missing.length <= (setup.shuffle && kind !== "memories" ? 2 : 0), kind + ": " + missing);
        });
    }
}
