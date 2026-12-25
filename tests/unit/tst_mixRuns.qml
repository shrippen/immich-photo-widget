import QtQuick
import QtTest
import "../../contents/ui/ErrorKinds.js" as Errors
import "../../contents/ui/SourceMix.js" as Mix

// A mix over many rounds, with refreshes, failures and photos which come and go.
FeedServerCase {
    id: test
    name: "MixRuns"

    function ago(days, years = 0) {
        const date = new Date();
        date.setFullYear(date.getFullYear() - years);
        date.setDate(date.getDate() - days);
        return Qt.formatDate(date, "yyyy-MM-dd");
    }

    function ids(photos) {
        return photos.map(function(p) { return p.id; });
    }

    function of(photos, kind) {
        return ids(photos.filter(function(p) { return p.from === kind; }));
    }

    function mix(kinds, changes, version = "v4") {
        return Mix.open(Object.assign({ server: host + version, key: "key", kind: kinds, count: 30,
                                        shuffle: false, hidden: [], ids: [] }, changes));
    }

    function test_allWithRefresh_data() {
        return [{ tag: "every round", every: 1 }, { tag: "every 3rd", every: 3 }, { tag: "every 5th", every: 5 }];
    }

    // "All photos": a refresh does not begin the large source again.
    function test_allWithRefresh(data) {
        change("many=3000&extra=five:5");
        const open = mix("recent album", { ids: ["album:five"], count: null });
        const seen = {};
        let given = 0;
        for (let round = 0; round < 60; round++) {
            if (round % data.every === 0) {
                Mix.renew(open);
            }
            of(batch(open).photos, "recent").filter(function(id) { return !id.startsWith("five"); })
                .forEach(function(id) { seen[id] = true; given++; });
        }
        compare(Object.keys(seen).length, given);
        verify(given >= 250, given);
    }

    // A fixed number: the source is that list, all of it, however often it is refreshed.
    function test_countWithRefresh_data() {
        return test_allWithRefresh_data();
    }

    function test_countWithRefresh(data) {
        change("many=3000");
        const open = mix("recent favorites", { count: 30 });
        const seen = {};
        for (let round = 0; round < 12; round++) {
            if (round % data.every === 0) {
                Mix.renew(open);
            }
            of(batch(open).photos, "recent").forEach(function(id) { seen[id] = true; });
        }
        compare(Object.keys(seen).length, 30);
    }

    // The picture search hangs on the years of a season: the others have their own requests.
    function test_hangingInSeason() {
        const days = [];
        for (let years = 0; years < 12; years++) {
            days.push("many-" + String(years).padStart(4, "0") + ":" + ago(1, years));
        }
        change("hold=search/smart&many=12&taken=" + days.join());
        const list = feed({ kind: "recent themes", ids: ["themes:snow"], inSeason: true });
        tryVerify(function() { return list.photos.length > 0; }, 5000);
        // Other settings do not wait for the old requests.
        list.kind = "recent favorites";
        list.ids = [];
        tryVerify(function() { return list.listSource === list.chosenSource && list.photos.length > 0; }, 5000);
        change("");
    }

    // A refresh that failed is made up: what was archived meanwhile goes.
    function test_refreshFails() {
        const open = mix("favorites album", { ids: ["album:shared"], count: 6, retryMs: 1 }, "v2");
        batch(open);
        change("fail=503");
        Mix.renew(open);
        batch(open);
        change("archived=own,daughters");
        wait(5);
        batch(open);
        for (let round = 0; round < 4; round++) {
            const got = ids(batch(open).photos);
            verify(!got.includes("own") && !got.includes("daughters"), got.join());
        }
    }

    // What the widget finds gone leaves the source too, not only the list on screen.
    function test_drop() {
        const list = feed({ kind: "favorites album", ids: ["album:shared"], count: 6 });
        tryVerify(function() { return !list.loading && ids(list.photos).includes("daughters"); });
        list.drop("daughters");
        for (let round = 0; round < 4; round++) {
            list.reachedEnd();
            tryVerify(function() { return !list.loading; });
            verify(!ids(list.photos).includes("daughters"));
        }
    }

    // The same numbers on every run
    function chance(seed) {
        let state = seed;
        return function(below) {
            state = (Math.imul(state, 1664525) + 1013904223) | 0;
            return (state >>> 8) % below;
        };
    }

    // The library as the run has changed it
    function library(state) {
        const parts = ["many=" + state.many, "extra=five:5"];
        if (state.fresh !== "") {
            parts.push("new=" + state.fresh);
        }
        if (state.archived.length > 0) {
            parts.push("archived=" + state.archived.join());
        }
        if (state.isFailing) {
            parts.push("fail=503&only=five");
        }
        return parts.join("&");
    }

    function check(photos, state, hidden) {
        const got = ids(photos);
        compare(new Set(got).size, got.length);
        verify(got.every(function(id) { return !hidden.includes(id); }), got.join());
        // Each gives its share: five, as the album has no more, or what it has left.
        const left = [0, 1, 2, 3, 4].filter(function(n) {
            const id = "five-000" + n;
            return !hidden.includes(id) && !state.known.includes(id);
        }).length;
        const counts = ["recent", "favorites", "album"].map(function(kind) { return of(photos, kind).length; });
        compare(counts, [5, 5, left]);
    }

    // One event before a round, or none. True where a refresh was asked for.
    function happen(next, step, open, state, hidden) {
        const what = next(8);
        if (what === 0) {
            Mix.renew(open);
            return true;
        }
        if (what === 1) {
            state.isFailing = !state.isFailing;
        } else if (what === 2 && state.archived.length < 6) {
            const id = next(2) === 0 ? "five-000" + state.archived.length : "many-000" + next(10);
            state.archived.push(id);
        } else if (what === 3 && hidden.length < 3) {
            // One of each source, so two of the three still have enough for a share.
            const name = ["favorite-000", "many-000", "five-000"][hidden.length];
            hidden.push(name + next(5));
        } else if (what === 4) {
            state.fresh = "fresh-" + step;
        }
        return false;
    }

    function test_run_data() {
        return [{ tag: "1", seed: 1 }, { tag: "2", seed: 2 }, { tag: "3", seed: 3 }];
    }

    function test_run(data) {
        const next = chance(data.seed);
        const state = { many: 40, fresh: "", archived: [], known: [], isFailing: false };
        const hidden = [];
        change(library(state));
        // Twelve, as the five of the album are the newest and count for it.
        const open = mix("recent favorites album", { ids: ["album:five"], count: 12, retryMs: 1 });
        batch(open);
        let isDue = false;
        for (let step = 0; step < 60; step++) {
            isDue = happen(next, step, open, state, hidden) || isDue;
            change(library(state));
            wait(2);

            const before = searched();
            const got = { done: false };
            Mix.nextBatch(open, function(err, photos) {
                got.photos = photos;
                got.done = true;
            }, hidden);
            tryVerify(function() { return got.done; });
            // At most one list of each source, and none without a reason
            const most = isDue || open.parts.some(function(p) { return p.reader !== null || p.isDue; }) ? 6 : 1;
            verify(searched() - before <= most, searched() - before);
            // What a refresh that worked has seen archived is gone.
            if (isDue && !state.isFailing) {
                state.known = state.archived.slice();
                isDue = false;
            }
            verify(ids(got.photos).every(function(id) { return !state.known.includes(id); }),
                   "step " + step + ": " + ids(got.photos));
            check(got.photos, state, hidden);
        }
    }

    // "All photos": after enough rounds each one was there, with refreshes between.
    function test_runSeesAll() {
        const next = chance(7);
        change("many=300&extra=five:5");
        const open = mix("recent album", { ids: ["album:five"], count: null });
        const seen = {};
        for (let round = 0; round < 130; round++) {
            if (next(6) === 0) {
                Mix.renew(open);
            }
            batch(open).photos.forEach(function(p) { seen[p.id] = true; });
        }
        // 300, five of the album and the two own ones of the library
        compare(Object.keys(seen).length, 307);
    }
}
