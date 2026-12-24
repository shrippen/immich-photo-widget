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
            tx.executeSql("DROP TABLE IF EXISTS kept_photo");
            tx.executeSql("DROP TABLE IF EXISTS photo_user");
        });
    }

    // Each call a moment later than the one before.
    function now() {
        return Date.now() + ++clock;
    }

    function keep(id, changes, at) {
        Store.keep(Object.assign({ widget: "1", source: nas + " recent", server: nas, id: id,
                                   uri: "data:" + id, info: null, favorite: null }, changes), at || now());
    }

    function ids(source) {
        return Store.photos(source || nas + " recent").map(function(p) { return p.id; }).join();
    }

    function test_lastShownFirst() {
        keep("a");
        keep("b");
        keep("c");
        Store.touch("1", nas + " recent", "a", now());
        compare(ids(), "a,c,b");
        compare(Store.picture(nas + " recent", "b"), "data:b");
        compare(Store.picture(nas + " recent", "nothing"), "");
    }

    function test_atMostSoMany() {
        for (let i = 0; i < Store.MAX_PHOTOS + 3; i++) {
            keep("p" + i);
        }
        const kept = Store.photos(nas + " recent");
        compare(kept.length, Store.MAX_PHOTOS);
        compare(kept[kept.length - 1].id, "p3");
    }

    function test_atMostSoMuch() {
        const big = "x".repeat(Store.MAX_PHOTO_BYTES);
        const fit = Math.floor(Store.MAX_BYTES / Store.MAX_PHOTO_BYTES);
        for (let i = 0; i <= fit; i++) {
            keep("big" + i, { uri: big });
        }
        compare(Store.photos(nas + " recent").length, fit);
        verify(!ids().split(",").includes("big0"));
    }

    function test_hugeOneIsNotKept() {
        keep("a");
        keep("huge", { uri: "x".repeat(Store.MAX_PHOTO_BYTES + 1) });
        compare(ids(), "a");
    }

    // A photo of the day is shown once a day, a slideshow all the time.
    function test_otherWidgetsPhotoStays() {
        keep("day", { widget: "daily", source: nas + " favorites" });
        for (let i = 0; i < Store.MAX_PHOTOS + 3; i++) {
            keep("p" + i);
        }
        compare(ids(nas + " favorites"), "day");
        compare(Store.photos(nas + " recent").length, Store.MAX_PHOTOS - 1);
    }

    function test_anotherAddress() {
        keep("a");
        keep("b", { widget: "2", source: other + " recent", server: other });
        Store.claim("1", other + " recent", now());
        compare(ids(), "");
        compare(ids(other + " recent"), "b");
    }

    function test_sourceStillShown() {
        keep("a");
        keep("a", { widget: "2" });
        Store.claim("1", other + " recent", now());
        compare(ids(), "a");
        Store.claim("2", other + " recent", now());
        compare(ids(), "");
    }

    function test_forgetStaysInItsSource() {
        keep("a");
        keep("b");
        keep("a", { widget: "2", source: nas + " favorites" });
        Store.forget(nas + " recent", ["a"]);
        compare(ids(), "b");
        compare(ids(nas + " favorites"), "a");
        Store.forgetSource(nas + " recent");
        compare(ids(), "");
        compare(ids(nas + " favorites"), "a");
    }

    function test_goneAtItsServerOnly() {
        keep("a");
        keep("a", { widget: "2", source: nas + " favorites" });
        keep("a", { widget: "3", source: other + " recent", server: other });
        Store.forgetGone(nas, "a");
        compare(ids(), "");
        compare(ids(nas + " favorites"), "");
        compare(ids(other + " recent"), "a");
    }

    function test_oldOnesLeave() {
        keep("old", {}, Date.now() - Store.MAX_AGE_MS - 1000);
        keep("new");
        Store.claim("1", nas + " recent", now());
        compare(ids(), "new");
    }

    // Too old is never offered, swept or not.
    function test_oldOnesAreNotOffered() {
        keep("a");
        Database.run(function(tx) {
            tx.executeSql("UPDATE kept_photo SET shown = ?", [Date.now() - Store.MAX_AGE_MS - 1000]);
        });
        compare(ids(), "");
        compare(Store.picture(nas + " recent", "a"), "");
    }

    function test_infoAndHeart() {
        keep("a");
        compare(Store.photos(nas + " recent")[0].info, null);
        compare(Store.photos(nas + " recent")[0].isFavorite, null);
        Store.tell(nas, "a", { place: "Hamburg" }, true);
        Store.tell(other, "a", { place: "Rome" }, false);
        // Kept again by another widget before it knows anything: what was kept stays.
        keep("a");
        const kept = Store.photos(nas + " recent")[0];
        compare(kept.info.place, "Hamburg");
        compare(kept.isFavorite, true);
        Store.tell(nas, "a", null, false);
        compare(Store.photos(nas + " recent")[0].isFavorite, false);
        compare(Store.photos(nas + " recent")[0].info.place, "Hamburg");
    }

    function damaged() {
        compare(ids(), "");
        compare(Store.picture(nas + " recent", "a"), "");
        keep("a");
        Store.claim("1", nas + " recent", now());
        Store.touch("1", nas + " recent", "a", now());
        Store.tell(nas, "a", null, true);
        Store.forget(nas + " recent", ["a"]);
        Store.forgetGone(nas, "a");
        Store.forgetSource(nas + " recent");
        compare(ids(), "");
    }

    function test_damagedTable() {
        Database.run(function(tx) { tx.executeSql("CREATE TABLE kept_photo (nonsense TEXT)"); });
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
