import QtQuick
import QtTest
import "../../contents/ui/ErrorKinds.js" as Errors
import "../../contents/ui/Period.js" as Period
import "../../contents/ui/SourceMix.js" as Mix

// "Period" and "In season": limits by the time a photo was taken.
FeedServerCase {
    id: test
    name: "Period"

    readonly property var now: new Date(2026, 0, 10, 15, 0, 0)

    // A day this many days before today, e.g. "2026-12-01"
    function ago(days, years = 0) {
        const date = new Date();
        date.setFullYear(date.getFullYear() - years);
        date.setDate(date.getDate() - days);
        return Qt.formatDate(date, "yyyy-MM-dd");
    }

    // The `taken` of the first `count` of many, one a day, the newest `first` days ago
    function dated(count, first) {
        const days = [];
        for (let n = 0; n < count; n++) {
            days.push("many-" + String(n).padStart(4, "0") + ":" + ago(n + first));
        }
        return days.join();
    }

    function source(changes, version = "v4") {
        return Object.assign({ serverUrl: host + version }, changes);
    }

    function ids(list) {
        return list.photos.map(function(p) { return p.id; }).sort();
    }

    function loaded(changes) {
        const list = feed(changes);
        tryVerify(function() { return !list.loading && (list.photos.length > 0 || list.error !== ""); });
        return list;
    }

    function test_matches_data() {
        return [
            { tag: "all", taken: "1999-07-01", period: "all", season: false, is: true },
            { tag: "in the year", taken: "2025-02-01", period: "year", season: false, is: true },
            { tag: "older", taken: "2025-01-09", period: "year", season: false, is: false },
            { tag: "five", taken: "2021-01-10", period: "fiveYears", season: false, is: true },
            { tag: "season over New Year", taken: "2019-12-20", period: "all", season: true, is: true },
            { tag: "season ahead", taken: "2019-02-15", period: "all", season: true, is: true },
            { tag: "summer", taken: "2019-07-01", period: "all", season: true, is: false },
            { tag: "no date", taken: "", period: "year", season: false, is: false }
        ];
    }

    function test_matches(data) {
        compare(Period.matches(data.taken, data.period, data.season, now), data.is);
    }

    function test_ranges() {
        compare(Period.ranges("all", false, now, 2000).length, 0);
        compare(Period.ranges("year", false, now, 2000).length, 1);
        // One a year, from the one before the oldest, whose season reaches over New Year.
        const season = Period.ranges("all", true, now, 2020);
        compare(season.length, 8);
        for (const range of season) {
            verify(range.takenAfter < range.takenBefore);
            verify(range.takenBefore <= now.toISOString());
        }
        compare(Period.ranges("year", true, now, 2000).length, 2);
    }

    function test_versions_data() {
        const rows = [];
        for (const version of ["v2", "v3", "v4"]) {
            for (const kind of ["recent", "random", "themes", "album"]) {
                rows.push({ tag: version + " " + kind, version: version, kind: kind });
            }
        }
        return rows;
    }

    // Search, random, smart search and albums, also where the widget has to sort out itself.
    function test_versions(data) {
        change("taken=own:" + ago(10) + ",other-album:" + ago(10, 3));
        const chosen = { themes: ["snow"], album: ["shared"] };
        const list = loaded(source({ kind: data.kind, ids: chosen[data.kind] || [], period: "year" },
                                   data.version));
        compare(list.error, Errors.ErrorKind.NONE);
        compare(ids(list), ["own"]);
    }

    // The season's years are asked a few at a time, on to further ones while they have nothing.
    function test_emptyYears() {
        change("taken=own:" + ago(1, 30) + ",other-album:" + ago(200));
        const before = searched();
        const list = loaded({ inSeason: true });
        compare(ids(list), ["own"]);
        const bounded = searches().slice(before).filter(function(s) { return s[1].takenAfter; });
        // Some 32 years, five at a time
        verify(bounded.length >= 5 && bounded.length <= 35, bounded.length);
    }

    function test_atMostFive() {
        const days = [];
        for (let years = 0; years < 8; years++) {
            days.push("many-000" + years + ":" + ago(1, years));
        }
        change("many=8&taken=" + days.join());
        const before = searched();
        loaded({ inSeason: true, count: 1 });
        // The oldest photo, then five years, some of which have photos.
        compare(searched() - before, 6);
    }

    // A count is filled from the years there are, also where only one has photos.
    function test_count() {
        // From yesterday on: the server dates at noon, which may be still to come today.
        change("many=12&taken=" + dated(12, 1));
        const list = loaded({ inSeason: true, count: 10 });
        compare(list.photos.length, 10);
        compare(list.photos[0].id, "many-0000");
    }

    // The bounds of a mix move on with the days: a source begins anew.
    function test_newDay() {
        change("many=12&taken=" + dated(12, 1));
        const mix = Mix.open({ server: server, key: "key", kind: "recent favorites", ids: [],
                               count: 4, shuffle: false, hidden: [], period: "year" });
        const recent = function(got) {
            return got.photos.filter(function(p) { return p.from === "recent"; })[0].id;
        };
        compare(recent(batch(mix)), "many-0000");
        change("many=12&archived=many-0000&taken=" + dated(12, 1));
        compare(recent(batch(mix)), "many-0000");
        mix.parts[0].day = "2000-01-01";
        compare(recent(batch(mix)), "many-0001");
    }

    function test_nothing_data() {
        return [
            { tag: "period", years: 2, changes: { period: "year" } },
            { tag: "season", years: 0, changes: { inSeason: true } },
            { tag: "mix", years: 2, changes: { period: "year", kind: "recent favorites" } }
        ];
    }

    function test_nothing(data) {
        // Half a year off today's date, or long ago
        const day = ago(182, data.years);
        change("taken=own:" + day + ",other-album:" + day + ",daughters:" + day);
        compare(loaded(data.changes).error, Errors.ErrorKind.OUT_OF_PERIOD);
    }

    // What Immich remembers is of its years.
    function test_memories() {
        const before = searched();
        const list = loaded({ kind: "memories", period: "year", inSeason: true });
        compare(list.error, Errors.ErrorKind.NONE);
        verify(list.photos.length > 0);
        compare(searched(), before);
    }

    function test_named() {
        const plain = feed({});
        compare(plain.chosenSource, server + " recent");
        compare(feed({ period: "year", inSeason: true }).chosenSource, server + " recent year season");
    }
}
