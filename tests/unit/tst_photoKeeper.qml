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

    function sql(statement, values) {
        let rows = null;
        verify(Database.run(function(tx) { rows = tx.executeSql(statement, values || []).rows; }));
        return rows;
    }

    function init() {
        sql("DROP TABLE IF EXISTS widget_photo");
        // Makes the tables again.
        Store.release("nobody");
    }

    // Counts every row written from now on.
    function countWrites() {
        sql("DROP TABLE IF EXISTS written");
        sql("CREATE TABLE written (photo TEXT)");
        ["INSERT", "UPDATE", "DELETE"].forEach(function(change) {
            const name = "count_" + change;
            const row = change === "DELETE" ? "OLD" : "NEW";
            sql("DROP TRIGGER IF EXISTS " + name);
            sql("CREATE TRIGGER " + name + " AFTER " + change + " ON widget_photo"
                + " BEGIN INSERT INTO written VALUES (" + row + ".photo); END");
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
        keeper.tell("a", { place: "Hamburg" }, false);
        keeper.tell("a", { place: "Hamburg" }, false);
        keeper.tell("unkept", { place: "Rome" }, true);
        keeper._write();
        compare(written(), "a");
        keeper.tell("a", null, true);
        keeper._write();
        compare(written(), "a,a");
        const a = Store.photos("1").find(function(p) { return p.id === "a"; });
        compare(a.info.place, "Hamburg");
        compare(a.isFavorite, true);
    }

    function test_shownNowAndThen() {
        round(started());
        sql("UPDATE widget_photo SET shown = shown - ? WHERE photo = 'b'", [24 * 60 * 60 * 1000]);
        const keeper = started();
        countWrites();
        round(keeper);
        round(keeper);
        compare(written(), "b");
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
        compare(written(), "x,old0");
        compare(Store.photos("1").length, Store.MAX_PHOTOS);

        // Later the next one.
        keeper._replacedAt -= keeper._replaceEvery;
        show(keeper, "later");
        compare(Store.photos("1")[0].id, "later");
    }

    // A widget that runs for weeks sweeps once a day.
    function test_sweepsWhileRunning() {
        const keeper = started();
        round(keeper);
        sql("UPDATE widget_photo SET shown = ? WHERE photo = 'a'", [Date.now() - Store.MAX_AGE_MS - 1000]);
        const count = function() { return sql("SELECT COUNT(*) AS n FROM widget_photo").item(0).n; };
        keeper._daily.triggered();
        compare(count(), 3);
        keeper._sweptAt -= 24 * 60 * 60 * 1000;
        keeper._daily.triggered();
        compare(count(), 2);
    }

    function keptIds(widget) {
        return Store.photos(widget || "1").map(function(p) { return p.id; }).sort().join();
    }

    // Every column of what a widget keeps, one line per photo.
    function rows(widget) {
        const found = sql("SELECT * FROM widget_photo WHERE widget = ? ORDER BY photo", [widget]);
        const lines = [];
        for (let i = 0; i < found.length; i++) {
            lines.push(JSON.stringify(found.item(i)));
        }
        return lines.join("\n");
    }

    // Two keepers, one of them doing everything a widget can: the other one's rows stay.
    function test_othersStay_data() {
        return [{ tag: "same source", source: source }, { tag: "other source", source: source + " 2" }];
    }

    function test_othersStay(data) {
        const other = createTemporaryObject(keepers, test);
        other.claim("2", data.source);
        show(other, "a", { widget: "2", source: data.source });
        show(other, "b", { widget: "2", source: data.source });
        const before = rows("2");

        fill();
        const keeper = started();
        show(keeper, "a");
        show(keeper, "b");
        keeper.tell("a", { place: "Rome" }, true);
        keeper.forget(["a", "b"]);
        Store.countNewKey("https://nas");
        keeper.keyLoaded("1", "https://nas");
        show(keeper, "c");
        keeper.claim("1", "https://elsewhere recent");
        keeper.release("1");

        compare(rows("2"), before);
        compare(keptIds("1"), "");
    }

    // A standing photo is kept again once a fresh list names it, not before.
    function test_keptAgainWithTheList() {
        const keeper = started();
        keeper.keyLoaded("1", "https://nas");
        show(keeper, "a");
        keeper.tell("a", { place: "Rome" }, true);
        Store.countNewKey("https://nas");
        keeper.keyLoaded("1", "https://nas");
        compare(keptIds(), "");

        keeper.listed("https://nas", source, ["b"]);
        keeper.listed("https://elsewhere", source, ["a"]);
        keeper._write();
        compare(keptIds(), "");
        keeper.listed("https://nas", source, ["a"]);
        keeper._write();
        compare(keptIds(), "a");
        compare(Store.photos("1")[0].info.place, "Rome");

        // Kept: nothing more to write.
        countWrites();
        keeper.listed("https://nas", source, ["a"]);
        keeper._write();
        compare(written(), "");
    }

    // Hidden or gone: not brought back by a list.
    function test_forgottenStaysForgotten() {
        const keeper = started();
        show(keeper, "a");
        keeper.forget(["a"]);
        keeper.listed("https://nas", source, ["a"]);
        keeper._write();
        compare(keptIds(), "");
    }

    // The same key read again changes nothing.
    function test_sameKeyWritesNothing() {
        const keeper = started();
        keeper.keyLoaded("1", "https://nas");
        round(keeper);
        countWrites();
        keeper.keyLoaded("1", "https://nas");
        round(keeper);
        compare(written(), "");
    }

    // Until this widget reads the new key it goes on as before; what it stored meanwhile goes too.
    function test_keptUntilTheKeyIsRead() {
        const keeper = started();
        keeper.keyLoaded("1", "https://nas");
        show(keeper, "a");
        Store.countNewKey("https://nas");
        show(keeper, "b");
        compare(keptIds(), "a,b");
        keeper.keyLoaded("1", "https://nas");
        compare(keptIds(), "");
    }

    // A photo that stays on screen for long does not get too old.
    function test_standingPhotoStaysYoung() {
        const keeper = started();
        show(keeper, "a");
        const longAgo = Date.now() - Store.MAX_AGE_MS - 1000;
        sql("UPDATE widget_photo SET shown = ?", [longAgo]);
        keeper._known["a"].shown = longAgo;
        keeper._sweptAt -= 24 * 60 * 60 * 1000;
        keeper._daily.triggered();
        compare(keptIds(), "a");
    }

    // What the store pushes out or another's sweep takes is stored again when shown.
    function test_storedAgainAfterLoss() {
        fill();
        const keeper = started();
        show(keeper, "x");
        show(keeper, "old0");
        keeper._replacedAt -= keeper._replaceEvery;
        show(keeper, "old0");
        verify(keptIds().split(",").includes("old0"));
    }
}
