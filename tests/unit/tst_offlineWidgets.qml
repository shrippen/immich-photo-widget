import QtQuick
import QtTest
import org.kde.plasma.workspace.dbus as DBus
import "../../contents/ui"
import "../../contents/ui/ErrorKinds.js" as Errors
import "../../contents/ui/Database.js" as Database

// Each widget keeps its own photos, and drops them for a new key or another address.
OfflineCase {
    id: test
    name: "OfflineWidgets"

    // How often the server got another key.
    function keyCount() {
        let count = 0;
        verify(Database.run(function(tx) {
            const found = tx.executeSql("SELECT mark FROM key_mark WHERE server = ?", [server]).rows;
            count = found.length > 0 ? Number(found.item(0).mark) : 0;
        }));
        return count;
    }

    // No address any more: its photos go, those of another widget stay.
    function test_addressCleared() {
        setWidget();
        seen(2);
        seen(2, { widgetId: widget + "b" });
        const others = rows(widget + "b");
        const feed = newFeed();
        tryVerify(function() { return feed.photos.length > 0; });
        feed.serverUrl = "";
        tryCompare(feed, "error", Errors.ErrorKind.NOT_CONNECTED);
        compare(rows(widget), "");
        compare(rows(widget + "b"), others);
    }

    // Another widget's setup, with a new key for this address.
    function otherSaves(address, key) {
        connect(address, key);
        const settings = createTemporaryObject(configs, test, { serverUrl: address, keyRevision: 0 });
        createTemporaryObject(states, test, { settings: settings, widgetId: widget + "b" });
        settings.keyRevision = 1;
    }

    // Another widget's new key leaves this one alone, whose photo stays or turns.
    function test_otherKey_data() {
        return [{ tag: "standing", turns: 0 }, { tag: "turning", turns: 2 }];
    }

    function test_otherKey(data) {
        setWidget();
        connect(server, "key");
        const s = standing();
        const before = rows(widget);
        otherSaves(server, "key-read-only");
        wait(written);
        compare(rows(widget), before);

        for (let i = 0; i < data.turns; i++) {
            next(s);
        }
        wait(written);
        compare(keptIds("favorites").split(",").length, data.turns + 1);
    }

    // At the next start the key is read: what the old one brought is gone, also without the
    // server, as it may be another account's.
    function test_restartAfterOtherKey_data() {
        return [{ tag: "server there", fail: "" }, { tag: "server away", fail: "fail=drop" }];
    }

    function test_restartAfterOtherKey(data) {
        setWidget();
        connect(server, "key");
        stop(standing());
        otherSaves(server, "key-read-only");
        wait(written);
        compare(keptIds("favorites"), "favorite-0000");

        change(data.fail);
        const settings = createTemporaryObject(configs, test);
        const state = createTemporaryObject(states, test, { settings: settings, widgetId: widget });
        tryVerify(function() { return state.feed.apiKey === "key-read-only"; });
        if (data.fail !== "") {
            tryCompare(state.feed, "error", Errors.ErrorKind.UNREACHABLE);
        }
        tryCompare(state.feed, "loading", false);
        if (data.fail !== "") {
            compare(rows(widget), "");
            compare(state.feed.photos.length, 0);
            return;
        }
        const view = createTemporaryObject(slideshows, test, { feed: state.feed });
        tryVerify(function() { return view.shownId !== ""; });
        wait(written);
        compare(keptIds("favorites"), "favorite-0000");
    }

    // Another key in this widget: its store is emptied, and the photo that stays is kept again
    // with the fresh list, without waiting for a turn.
    function test_ownKey_data() {
        return [{ tag: "standing photo", daily: false }, { tag: "photo of the day", daily: true }];
    }

    function test_ownKey(data) {
        setWidget();
        connect(server, "key");
        const settings = createTemporaryObject(configs, test,
            { viewMode: data.daily ? "daily" : "slideshow" });
        const state = createTemporaryObject(states, test, { settings: settings, widgetId: widget });
        const view = createTemporaryObject(data.daily ? dailies : slideshows, test, { feed: state.feed });
        tryVerify(function() { return view.shownId !== ""; });
        const id = view.shownId;
        wait(written);
        const old = rows(widget);

        connect(server, "key-read-only");
        settings.keyRevision = 2;
        tryVerify(function() { return state.feed.apiKey === "key-read-only"; });
        tryCompare(state.feed, "loading", false);
        tryCompare(view, "shownId", id);
        wait(written);
        compare(keptIds("favorites"), id);
        verify(rows(widget) !== old);
    }

    // The server goes away before this widget reads its new key: nothing old shows. Back again,
    // photos are kept as before.
    function test_ownKeyServerAway() {
        setWidget();
        connect(server, "key");
        const s = standing();
        connect(server, "key-read-only");
        change("fail=drop");
        s.settings.keyRevision = 2;
        tryCompare(s.state.feed, "error", Errors.ErrorKind.UNREACHABLE);
        compare(rows(widget), "");
        compare(s.state.feed.photos.length, 0);

        change("");
        s.state.retry();
        tryVerify(function() { return s.state.feed.photos.length > 1; });
        wait(written);
        compare(keptIds("favorites"), s.view.shownId);
    }

    // The same key saved once more changes nothing: not one row is written.
    function test_sameKey() {
        setWidget();
        connect(server, "key");
        const s = standing();
        const before = rows(widget);
        const mark = keyCount();
        connect(server, "key");
        s.settings.keyRevision = 2;
        wait(written);
        compare(keyCount(), mark);
        compare(rows(widget), before);

        stop(s);
        change("fail=drop");
        const state = createTemporaryObject(states, test,
            { settings: createTemporaryObject(configs, test), widgetId: widget });
        tryVerify(function() { return state.feed.photos.length === 1; });
    }

    // A locked wallet takes no key, so nothing counts; and shows nothing kept, but loses nothing.
    function test_lockedWallet() {
        setWidget();
        connect(server, "key");
        stop(standing());
        const before = rows(widget);
        const mark = keyCount();
        DBus.SessionBus.isLocked = true;
        let failed = false;
        createTemporaryObject(links, test).connectTo(server, "key-read-only", function(err) {
            failed = err !== null;
        });
        tryVerify(function() { return failed; });
        compare(keyCount(), mark);

        const state = createTemporaryObject(states, test,
            { settings: createTemporaryObject(configs, test), widgetId: widget });
        tryCompare(state, "error", Errors.ErrorKind.LOCKED);
        compare(state.feed.photos.length, 0);
        compare(rows(widget), before);
    }

    // After another address the widget still keeps photos, whatever keys others saved before.
    function test_storesAfterNewAddress() {
        setWidget();
        const second = server.replace("/v4", "/v3");
        connect(server, "key");
        connect(second, "key");
        const s = standing();
        next(s);
        wait(written);
        otherSaves(server, "key-read-only");
        next(s);
        wait(written);
        s.settings.serverUrl = second;
        tryVerify(function() {
            return s.state.feed.listSource.startsWith(second) && s.state.feed.photos.length > 1;
        });
        tryVerify(function() { return s.view.shownId !== ""; });
        wait(written);
        otherSaves(second, "key-read-only");
        next(s);
        wait(written);
        next(s);
        wait(written);
        verify(rows(widget).includes(second + " favorites"));
    }
}
