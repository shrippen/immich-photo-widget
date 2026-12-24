import QtQuick
import QtQuick.LocalStorage as LS
import QtTest
import "../../contents/ui/Database.js" as Database
import "../../contents/ui/DailyStore.js" as DailyStore
import "../../contents/ui/PhotoStore.js" as Store

TestCase {
    name: "PhotoStore"

    readonly property string nas: "https://nas"
    readonly property string other: "https://other"
    property int clock: 0

    function init() {
        Database.run(function(tx) {
            tx.executeSql("DROP TABLE IF EXISTS widget_photo");
            tx.executeSql("DROP TABLE IF EXISTS key_emptied");
        });
    }

    // Each call a moment later than the one before.
    function now() {
        return Date.now() + ++clock;
    }

    function keep(id, changes, at) {
        return Store.keep(Object.assign({ widget: "1", source: nas + " recent", server: nas, id: id,
                                          uri: "data:" + id, info: null, favorite: null }, changes),
                          at || now(), Store.WhenFull.REPLACE);
    }

    function ids(widget) {
        return Store.photos(widget || "1").map(function(p) { return p.id; }).join();
    }

    // Every column of what a widget keeps, one line per photo.
    function rows(widget) {
        let found = null;
        verify(Database.run(function(tx) {
            found = tx.executeSql("SELECT * FROM widget_photo WHERE widget = ? ORDER BY photo", [widget]).rows;
        }));
        const lines = [];
        for (let i = 0; i < found.length; i++) {
            lines.push(JSON.stringify(found.item(i)));
        }
        return lines.join("\n");
    }

    function test_lastShownFirst() {
        keep("a");
        keep("b");
        keep("c");
        Store.touch("1", "a", now());
        compare(ids(), "a,c,b");
        compare(Store.picture("1", "b"), "data:b");
        compare(Store.picture("1", "nothing"), "");
    }

    function test_atMostSoMany() {
        for (let i = 0; i < Store.MAX_PHOTOS; i++) {
            keep("p" + i);
        }
        const kept = keep("one more");
        compare(kept.outcome, Store.Outcome.REPLACED);
        compare(kept.dropped.join(), "p0");
        compare(Store.photos("1").length, Store.MAX_PHOTOS);
    }

    function test_atMostSoMuch() {
        const big = "x".repeat(Store.MAX_PHOTO_BYTES);
        const fit = Math.floor(Store.MAX_BYTES / Store.MAX_PHOTO_BYTES);
        for (let i = 0; i <= fit; i++) {
            keep("big" + i, { uri: big });
        }
        compare(Store.photos("1").length, fit);
        verify(!ids().split(",").includes("big0"));
    }

    function test_hugeOneIsNotKept() {
        keep("a");
        keep("huge", { uri: "x".repeat(Store.MAX_PHOTO_BYTES + 1) });
        compare(ids(), "a");
    }

    // Whatever one widget does, the rows of another stay as they are.
    function test_othersStay_data() {
        return [{ tag: "same source", source: nas + " recent" },
                { tag: "other source", source: nas + " favorites" }];
    }

    function test_othersStay(data) {
        keep("a", { widget: "2", source: data.source });
        keep("b", { widget: "2", source: data.source });
        const before = rows("2");

        keep("a");
        for (let i = 0; i < Store.MAX_PHOTOS + 3; i++) {
            keep("p" + i);
        }
        keep("b", { info: { place: "Rome" }, favorite: true });
        Store.touch("1", "b", now());
        Store.tell("1", "a", { place: "Rome" }, false);
        Store.forget("1", ["a", "b"]);
        Store.countNewKey(nas);
        Store.keyRead("1", nas);
        Store.claim("1", other + " recent", now());
        Store.release("1");

        compare(rows("2"), before);
        compare(ids("1"), "");
    }

    // Each widget has its own room.
    function test_eachItsOwnRoom() {
        for (let i = 0; i < Store.MAX_PHOTOS; i++) {
            keep("p" + i, { widget: "2" });
        }
        compare(keep("a").outcome, Store.Outcome.ADDED);
        compare(Store.photos("2").length, Store.MAX_PHOTOS);
    }

    function test_anotherSource() {
        keep("a");
        Store.claim("1", nas + " recent", now());
        compare(ids(), "a");
        Store.claim("1", other + " recent", now());
        compare(ids(), "");
    }

    // Only what was kept before the new key goes, at this server, once the key is read.
    function test_newKey() {
        keep("a");
        Store.countNewKey(other);
        Store.keyRead("1", nas);
        compare(ids(), "a");
        Store.countNewKey(nas);
        compare(ids(), "a");
        const mark = Store.keyRead("1", nas);
        compare(ids(), "");

        keep("b", { mark: mark });
        Store.keyRead("1", nas);
        compare(ids(), "b");
    }

    function newKey(widget) {
        Store.countNewKey(nas);
        return Store.keyRead(widget || "1", nas);
    }

    // Said from the new key until a photo is kept again.
    function test_lostToNewKey() {
        newKey();
        compare(Store.lostToNewKey("1"), false);
        keep("a");
        compare(Store.lostToNewKey("1"), false);
        const mark = newKey();
        compare(Store.lostToNewKey("1"), true);
        compare(Store.lostToNewKey("2"), false);

        // Also after a restart; a photo that is too large changes nothing.
        Store.claim("1", nas + " recent", now());
        Store.keyRead("1", nas);
        keep("huge", { uri: "x".repeat(Store.MAX_PHOTO_BYTES + 1), mark: mark });
        compare(Store.lostToNewKey("1"), true);
        keep("b", { mark: mark });
        compare(Store.lostToNewKey("1"), false);
    }

    // Another source or address, or none, has lost nothing.
    function test_lostOnlyHere_data() {
        return [{ tag: "source", source: nas + " favorites" }, { tag: "address", source: other + " recent" },
                { tag: "cleared", source: "" }];
    }

    function test_lostOnlyHere(data) {
        keep("a");
        newKey();
        if (data.source === "") {
            Store.release("1");
        } else {
            Store.claim("1", data.source, now());
        }
        compare(Store.lostToNewKey("1"), false);
    }

    // What was not shown for so long goes for all, e.g. of a removed widget.
    function test_oldOnesLeave() {
        keep("old", {}, Date.now() - Store.MAX_AGE_MS - 1000);
        keep("gone", { widget: "removed" }, Date.now() - Store.MAX_AGE_MS - 1000);
        keep("new");
        keep("theirs", { widget: "2" });
        Store.claim("1", nas + " recent", now());
        compare(ids(), "new");
        compare(rows("removed"), "");
        compare(ids("2"), "theirs");
    }

    // Too old is never offered, swept or not.
    function test_oldOnesAreNotOffered() {
        keep("a");
        Database.run(function(tx) {
            tx.executeSql("UPDATE widget_photo SET shown = ?", [Date.now() - Store.MAX_AGE_MS - 1000]);
        });
        compare(ids(), "");
        compare(Store.picture("1", "a"), "");
    }

    function test_infoAndHeart() {
        keep("a");
        compare(Store.photos("1")[0].info, null);
        compare(Store.photos("1")[0].isFavorite, null);
        Store.tell("1", "a", { place: "Hamburg" }, true);
        const kept = Store.photos("1")[0];
        compare(kept.info.place, "Hamburg");
        compare(kept.isFavorite, true);
        Store.tell("1", "a", null, false);
        compare(Store.photos("1")[0].isFavorite, false);
        compare(Store.photos("1")[0].info.place, "Hamburg");
    }

    function damaged() {
        compare(ids(), "");
        compare(Store.picture("1", "a"), "");
        compare(keep("a").outcome, Store.Outcome.NOT_KEPT);
        Store.claim("1", nas + " recent", now());
        Store.touch("1", "a", now());
        Store.tell("1", "a", null, true);
        Store.forget("1", ["a"]);
        Store.countNewKey(nas);
        Store.keyRead("1", nas);
        Store.release("1");
        compare(ids(), "");
    }

    function test_damagedTable() {
        Database.run(function(tx) { tx.executeSql("CREATE TABLE widget_photo (nonsense TEXT)"); });
        damaged();
    }

    // Cannot even be opened; the photo of the day still stays.
    function test_noDatabase() {
        const db = LS.LocalStorage.openDatabaseSync("ImmichPhotoWidget", "", "", 65536);
        db.changeVersion("1.0", "2.0");
        damaged();
        DailyStore.save("w", "recent", "2026-12-24", "a");
        compare(DailyStore.load("w", "recent", "2026-12-24"), "a");
        compare(DailyStore.load("w", "recent", "2026-12-25"), "");
        DailyStore.forget("w");
        compare(DailyStore.load("w", "recent", "2026-12-24"), "");
        LS.LocalStorage.openDatabaseSync("ImmichPhotoWidget", "", "", 65536).changeVersion("2.0", "1.0");
    }
}
