import QtQuick
import QtTest
import "../../contents/ui"
import "../../contents/ui/Database.js" as Database
import "../../contents/ui/PhotoStore.js" as Store

// A slideshow turns every few seconds: that must not write the database every time.
TestCase {
    id: test
    name: "PhotoKeeper"

    readonly property string source: "https://nas recent"

    Component { id: keepers; PhotoKeeper {} }
    Component { id: spies; SignalSpy {} }

    function sql(statement, values) {
        let rows = null;
        verify(Database.run(function(tx) { rows = tx.executeSql(statement, values || []).rows; }));
        return rows;
    }

    function init() {
        sql("DROP TABLE IF EXISTS kept_photo");
        sql("DROP TABLE IF EXISTS photo_user");
        Store.claim("other", "", Date.now());
    }

    // Counts every row written from now on.
    function countWrites() {
        sql("DROP TABLE IF EXISTS written");
        sql("CREATE TABLE written (photo TEXT)");
        ["kept_photo", "photo_user"].forEach(function(table) {
            ["INSERT", "UPDATE", "DELETE"].forEach(function(change) {
                const name = "count_" + table + change;
                const row = change === "DELETE" ? "OLD" : "NEW";
                const column = table === "kept_photo" ? row + ".photo" : "'user'";
                sql("DROP TRIGGER IF EXISTS " + name);
                sql("CREATE TRIGGER " + name + " AFTER " + change + " ON " + table
                    + " BEGIN INSERT INTO written VALUES (" + column + "); END");
            });
        });
    }

    function written() {
        const rows = sql("SELECT photo FROM written ORDER BY rowid");
        const out = [];
        for (let i = 0; i < rows.length; i++) {
            out.push(rows.item(i).photo);
        }
        return out.join();
    }

    function started(of) {
        const keeper = createTemporaryObject(keepers, test);
        keeper.claim("1", of || source);
        return keeper;
    }

    function show(keeper, id, changes) {
        keeper.show(Object.assign({ widget: "1", source: source, server: "https://nas", id: id,
                                    uri: "data:" + id, info: null, favorite: null }, changes));
        keeper._write();
    }

    function round(keeper) {
        ["a", "b", "c"].forEach(function(id) { show(keeper, id); });
    }

    function test_secondRoundWritesNothing() {
        const keeper = started();
        round(keeper);
        countWrites();
        round(keeper);
        round(keeper);
        compare(written(), "");

        // Also not after a restart, which only claims the source.
        const again = started();
        countWrites();
        round(again);
        compare(written(), "");
    }

    function test_onlyNewKnowledge() {
        const keeper = started();
        round(keeper);
        countWrites();
        keeper.tell("https://nas", "a", { place: "Hamburg" }, false);
        keeper.tell("https://nas", "a", { place: "Hamburg" }, false);
        keeper.tell("https://nas", "unkept", { place: "Rome" }, true);
        keeper._write();
        compare(written(), "a");
        keeper.tell("https://nas", "a", null, true);
        keeper._write();
        compare(written(), "a,a");
        const a = Store.photos(source).find(function(p) { return p.id === "a"; });
        compare(a.info.place, "Hamburg");
        compare(a.isFavorite, true);
    }

    function test_shownNowAndThen() {
        round(started());
        sql("UPDATE kept_photo SET shown = shown - ? WHERE photo = 'b'", [24 * 60 * 60 * 1000]);
        const keeper = started();
        countWrites();
        round(keeper);
        round(keeper);
        compare(written().split(",").filter(function(p) { return p !== "user"; }).join(), "b");
    }

    function fill() {
        for (let i = 0; i < Store.MAX_PHOTOS; i++) {
            Store.keep({ widget: "1", source: source, server: "https://nas", id: "old" + i,
                         uri: "data:x", info: null, favorite: null }, Date.now() - 1000 + i);
        }
    }

    function test_fullStoreReplacesNowAndThen() {
        fill();
        const keeper = started();
        countWrites();
        ["x", "y", "z"].forEach(function(id) { show(keeper, id); });
        const writes = written().split(",").filter(function(p) { return p !== "user"; });
        compare(writes.join(), "x,old0");
        compare(Store.photos(source).length, Store.MAX_PHOTOS);

        // Later the next one.
        keeper._replacedAt -= keeper._replaceEvery;
        show(keeper, "later");
        compare(Store.photos(source)[0].id, "later");
    }

    // A widget that runs for weeks sweeps once a day.
    function test_sweepsWhileRunning() {
        const keeper = started();
        round(keeper);
        sql("UPDATE kept_photo SET shown = ? WHERE photo = 'a'", [Date.now() - Store.MAX_AGE_MS - 1000]);
        const count = function() { return sql("SELECT COUNT(*) AS n FROM kept_photo").item(0).n; };
        keeper._daily.triggered();
        compare(count(), 3);
        keeper._sweptAt -= 24 * 60 * 60 * 1000;
        keeper._daily.triggered();
        compare(count(), 2);
    }

    // A source with nothing kept does not wait, e.g. after another album was chosen.
    function test_fullStoreNewSource() {
        fill();
        const keeper = started();
        show(keeper, "x");
        const album = "https://nas album 1";
        Store.claim("2", source, Date.now());
        keeper.claim("1", album);
        show(keeper, "first", { source: album });
        compare(Store.photos(album).length, 1);
    }

    function keptIds(of) {
        return Store.photos(of || source).map(function(p) { return p.id; }).sort().join();
    }

    // Every way another widget takes a kept photo away: the next look at it stores it again.
    function test_takenByAnother_data() {
        return [
            { tag: "new key", take: function() { Store.forgetServer("https://nas"); } },
            { tag: "hidden there", take: function() { Store.forget(source, ["a"]); } },
            { tag: "gone there", take: function() { Store.forgetGone("https://nas", "a"); } },
            { tag: "empty list there", take: function() { Store.forgetSource(source); } },
            { tag: "claim ran out", take: function() {
                sql("DELETE FROM photo_user WHERE widget = '1'");
                Store.claim("2", "https://nas favorites", Date.now());
            } },
            { tag: "too old", take: function() {
                sql("UPDATE kept_photo SET shown = ?", [Date.now() - Store.MAX_AGE_MS - 1000]);
                Store.claim("2", source, Date.now());
            } },
            { tag: "pushed out", take: function() {
                for (let i = 0; i < Store.MAX_PHOTOS; i++) {
                    Store.keep({ widget: "2", source: "https://nas album", server: "https://nas",
                                 id: "n" + i, uri: "data:x", info: null, favorite: null },
                               Date.now() + 1000 + i);
                }
                // The newest of each source leaves last, so two were kept here.
                verify(!keptIds().split(",").includes("a"));
            } }
        ];
    }

    function test_takenByAnother(data) {
        const keeper = started();
        // A keeper that never read a key has no mark to compare.
        show(keeper, "a");
        show(keeper, "b");
        data.take();
        verify(!keptIds().split(",").includes("a"));
        show(keeper, "a");
        verify(keptIds().split(",").includes("a"));
    }

    // Another widget of the same source kept it: its picture is not written again.
    function test_keptByAnother() {
        const keeper = started();
        show(started(), "a");
        countWrites();
        show(keeper, "a");
        const uri = sql("SELECT uri FROM kept_photo").item(0).uri;
        compare(uri, "data:a");
        compare(sql("SELECT COUNT(*) AS n FROM written WHERE photo = 'a'").item(0).n, 1);
    }

    // Asked once for a new key, however many photos follow while it is read.
    function test_outdatedOnlyOnce() {
        const keeper = started();
        keeper.keyLoaded("https://nas", PhotoKeeper.Key.NEW);
        const spy = createTemporaryObject(spies, test, { target: keeper, signalName: "outdated" });
        show(keeper, "a");
        Store.forgetServer("https://nas");
        show(keeper, "a");
        show(keeper, "b");
        show(keeper, "c");
        compare(spy.count, 1);
        compare(keptIds(), "");

        // The same key again: the photo on screen is kept without waiting for the next.
        keeper.keyLoaded("https://nas", PhotoKeeper.Key.SAME);
        keeper._write();
        compare(keptIds(), "c");
    }

    // Another key: what is on screen may be the old account's.
    function test_newKeyKeepsNothingOld() {
        const keeper = started();
        keeper.keyLoaded("https://nas", PhotoKeeper.Key.NEW);
        Store.forgetServer("https://nas");
        show(keeper, "a");
        keeper.keyLoaded("https://nas", PhotoKeeper.Key.NEW);
        keeper._write();
        compare(keptIds(), "");
    }
}
