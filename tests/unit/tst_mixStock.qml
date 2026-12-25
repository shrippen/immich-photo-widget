import QtQuick
import QtTest
import "../../contents/ui/ErrorKinds.js" as Errors
import "../../contents/ui/Period.js" as Period
import "../../contents/ui/PhotoSource.js" as Source
import "../../contents/ui/SourceMix.js" as Mix

// The stock of each source of a mix: equal shares, own requests, nothing that has left.
FeedServerCase {
    id: test
    name: "MixStock"

    function ago(days, years = 0) {
        const date = new Date();
        date.setFullYear(date.getFullYear() - years);
        date.setDate(date.getDate() - days);
        return Qt.formatDate(date, "yyyy-MM-dd");
    }

    // e.g. "many-0003:2023-12-24,…": one photo of each of `count` years, the newest of this one
    function yearly(name, count) {
        const days = [];
        for (let years = 0; years < count; years++) {
            days.push(name + "-" + String(years).padStart(4, "0") + ":" + ago(1, years));
        }
        return days.join();
    }

    function ids(photos) {
        return photos.map(function(p) { return p.id; });
    }

    function given(photos, kind) {
        return photos.filter(function(p) { return p.from === kind; }).length;
    }

    // The list after the end was reached
    function onward(list) {
        list.reachedEnd();
        tryVerify(function() { return !list.loading; });
        return list.photos;
    }

    function loaded(changes) {
        const list = feed(changes);
        tryVerify(function() { return !list.loading && list.photos.length > 0; });
        return list;
    }

    function mix(kinds, changes, version = "v4") {
        return Mix.open(Object.assign({ server: host + version, key: "key", kind: kinds, count: 30,
                                        shuffle: false, hidden: [], ids: [] }, changes));
    }

    // A small album gives as many as the large source, also where the large one has its photos.
    function test_smallAlbum() {
        change("many=300&extra=five:5");
        const open = mix("recent album", { ids: ["album:five"] });
        let recent = 0, album = 0;
        for (let round = 0; round < 6; round++) {
            const photos = batch(open).photos;
            compare(new Set(ids(photos)).size, photos.length);
            recent += given(photos, "recent");
            album += given(photos, "album");
        }
        compare(album, 30);
        compare(recent, 30);
    }

    // Stock by hand, so no request is made.
    function filled(part, name, size, shared) {
        part.stock = [];
        for (let i = 0; i < size; i++) {
            part.stock.push({ id: i < shared ? "both-" + i : name + "-" + i });
        }
        part.isRead = true;
        part.source = { streams: [], turn: 0 };
    }

    // Sizes 1, 5, 40 and 3000, with photos of several and hidden ones, over many rounds
    function test_shares() {
        const open = mix("recent favorites random people", { ids: ["people:x"] });
        const sizes = [3000, 40, 5, 1];
        const hidden = ["favorites-7", "both-1", "recent-20"];
        open.parts.forEach(function(part, at) { filled(part, part.kind, sizes[at], at < 2 ? 4 : 0); });

        const counts = [0, 0, 0, 0];
        const before = searched();
        for (let round = 0; round < 200; round++) {
            let photos;
            Mix.nextBatch(open, function(err, batched) { photos = batched; }, hidden);
            compare(new Set(ids(photos)).size, photos.length);
            verify(photos.every(function(p) { return !hidden.includes(p.id); }));
            open.parts.forEach(function(part, at) { counts[at] += given(photos, part.kind); });
        }
        // Five of each, all there is of the smallest
        compare(counts, [1000, 1000, 1000, 200]);
        compare(searched(), before);
    }

    // A source that does not answer holds nobody up, and joins when it does.
    function test_hanging() {
        change("hold=search/smart");
        const list = feed({ kind: "recent themes", ids: ["themes:snow"], count: 4 });
        tryVerify(function() { return list.photos.length > 0; }, 5000);
        compare(list.error, Errors.ErrorKind.NONE);
        change("");
        tryVerify(function() { return ids(onward(list)).includes("other-album"); }, 5000);
    }

    // Twenty changes of photo: nothing is asked beyond what was read.
    function test_requestsInSeason() {
        change("many=25&taken=" + yearly("many", 25) + "," + yearly("favorite", 25));
        const list = loaded({ kind: "recent favorites", inSeason: true, count: 30, shuffle: false });
        // The years left over from the first round
        onward(list);
        const before = searched();
        for (let turn = 0; turn < 20; turn++) {
            onward(list);
        }
        compare(searched() - before, 0);
    }

    // Small sources keep their photos; a large one only reads on.
    function test_requests() {
        change("many=3000&extra=five:5");
        const list = loaded({ kind: "recent album", ids: ["album:five"], count: 30 });
        const before = searches().length;
        for (let turn = 0; turn < 20; turn++) {
            onward(list);
        }
        const asked = searches().slice(before);
        // Twenty rounds of five: four pages of thirty, none for the album
        verify(asked.length <= 4, asked.length);
        verify(asked.every(function(s) { return s[1].albumIds === undefined; }));
    }

    // The years of a season stay at a refresh, and all of them help to fill the count.
    function test_seasonStays() {
        change("many=12&taken=" + yearly("many", 12));
        const list = loaded({ inSeason: true, count: 30 });
        compare(list.photos.length, 12);
        const first = ids(list.photos);
        for (let i = 0; i < 4; i++) {
            list.refresh();
            tryVerify(function() { return !list.loading; });
            compare(ids(list.photos), first);
        }
    }

    function test_seasonStaysCut() {
        change("many=12&taken=" + yearly("many", 12));
        const list = loaded({ inSeason: true, count: 7 });
        const first = ids(list.photos);
        compare(first.length, 7);
        list.refresh();
        tryVerify(function() { return !list.loading; });
        compare(ids(list.photos), first);
    }

    // Archived since it was read: gone with the refresh.
    function test_archived_data() {
        return [{ tag: "v2", version: "v2" }, { tag: "v4", version: "v4" }];
    }

    function test_archived(data) {
        const list = loaded({ serverUrl: host + data.version, kind: "favorites album",
                              ids: ["album:shared"], count: 1 });
        change("archived=own,daughters");
        list.refresh();
        for (let turn = 0; turn < 6; turn++) {
            const shown = list.photos[list.photos.length - 1].id;
            const next = ids(onward(list)).filter(function(id) { return id !== shown; });
            verify(!next.includes("daughters") && !next.includes("own"), next.join());
        }
    }

    // New photos come with the refresh, and the source goes on where it was.
    function test_refreshNew() {
        change("many=40&extra=five:5");
        const open = mix("recent album", { ids: ["album:five"], count: 30 });
        const first = ids(batch(open).photos).filter(function(id) { return !id.startsWith("five"); });
        change("many=40&extra=five:5&new=fresh");
        Mix.renew(open);
        const next = ids(batch(open).photos).filter(function(id) { return !id.startsWith("five"); });
        compare(next[0], "many-0005");
        verify(first.every(function(id) { return !next.includes(id); }), next.join());
        verify(open.parts[0].stock.some(function(p) { return p.id === "fresh"; }));
    }

    function test_albumsTakeTurns() {
        change("many=20&extra=a:40,b:40");
        const photos = batch(mix("favorites album", { ids: ["album:a", "album:b"], count: 10 })).photos;
        const album = ids(photos.filter(function(p) { return p.from === "album"; }));
        compare(album.filter(function(id) { return id.startsWith("a-"); }).length, 5);
    }

    // Cut to the count: not all of the choice, also with a period.
    function test_cutIsNotAll_data() {
        return [{ tag: "period", changes: { period: "year" } }];
    }

    function test_cutIsNotAll(data) {
        change("many=4&taken=many-0000:" + ago(1) + ",many-0001:" + ago(2) + ",many-0002:" + ago(3)
               + ",many-0003:" + ago(4));
        const open = Source.open(Object.assign({ server: server, key: "key", kind: "recent", ids: [],
                                                 count: 2, shuffle: false, hidden: [] }, data.changes));
        compare(batch(open).photos.length, 2);
        compare(Source.isComplete(open), false);
    }

    // The season around New Year reaches into the year before the oldest photo.
    function test_yearBefore() {
        const now = new Date(2026, 11, 24);
        const taken = new Date(2026, 0, 5, 12).toISOString();
        verify(Period.ranges("all", true, now, 2026).some(function(r) {
            return r.takenAfter <= taken && taken <= r.takenBefore;
        }));
    }
}
