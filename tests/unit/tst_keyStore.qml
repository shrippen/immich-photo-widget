import QtQuick
import QtTest
import org.kde.plasma.workspace.dbus as DBus
import "../../contents/ui"

TestCase {
    id: test
    name: "KeyStore"

    Component { id: stores; KeyStore {} }

    function init() {
        DBus.SessionBus.reset();
        DBus.SessionBus.isAtOnce = false;
    }

    function save(server, key) {
        const got = { ok: null };
        createTemporaryObject(stores, test).save(server, key, function(ok) { got.ok = ok; });
        tryVerify(function() { return got.ok !== null; });
        return got.ok;
    }

    function load(server) {
        const got = { ok: null, key: null };
        createTemporaryObject(stores, test).load(server, function(ok, key) {
            got.ok = ok;
            got.key = key;
        });
        tryVerify(function() { return got.ok !== null; });
        return got;
    }

    function test_oneKeyPerServer() {
        verify(save("https://a.example", "key a"));
        verify(save("https://b.example", "it's $b"));
        compare(load("https://a.example").key, "key a");
        compare(load("https://b.example").key, "it's $b");
    }

    // Only the very key that was there counts as the same.
    function test_saysWhetherTheKeyIsOther() {
        const changes = [];
        ["key a", "key a", "key b"].forEach(function(key) {
            createTemporaryObject(stores, test).save("https://a.example", key, function(ok, change) {
                changes.push(change);
            });
            tryVerify(function() { return load("https://a.example").key === key; });
        });
        tryCompare(changes, "length", 3);
        compare(changes.join(), [KeyStore.Change.OTHER, KeyStore.Change.SAME, KeyStore.Change.OTHER].join());
    }

    function test_noKeyYet() {
        const got = load("https://a.example");
        verify(got.ok);
        compare(got.key, "");
    }

    function test_firstWallet() {
        DBus.SessionBus.wallet = "";
        verify(save("https://a.example", "key"));
        compare(load("https://a.example").key, "key");
    }

    function test_firstWalletCancelled() {
        DBus.SessionBus.wallet = "";
        DBus.SessionBus.isCancelled = true;
        verify(!save("https://a.example", "key"));
    }

    // Plasma 6.2 and 6.3 wrap booleans, too.
    function test_wrappedBooleans() {
        DBus.SessionBus.isBoolWrapped = true;
        verify(load("https://a.example").ok);
        verify(save("https://a.example", "key"));
        compare(load("https://a.example").key, "key");
        DBus.SessionBus.isLocked = true;
        verify(!load("https://a.example").ok);
    }

    // A pending reply stays until it has answered, then it goes.
    function test_replies() {
        const before = DBus.SessionBus.replies;
        const got = { ok: null };
        createTemporaryObject(stores, test).load("https://a.example", function(ok) { got.ok = ok; });
        gc();
        tryVerify(function() { return got.ok !== null; });
        tryCompare(DBus.SessionBus, "replies", before);
    }

    // "No key" would send somebody to the settings who only has to unlock the wallet.
    function test_locked() {
        verify(save("https://a.example", "key"));
        DBus.SessionBus.isLocked = true;
        verify(!load("https://a.example").ok);
        verify(!save("https://a.example", "other"));
        verify(load("https://b.example").ok);
    }

    // Typing the password takes longer than D-Bus waits.
    function test_slowPassword() {
        verify(save("https://a.example", "key"));
        DBus.SessionBus.timeouts = 3;
        compare(load("https://a.example").key, "key");
    }

    function test_noAnswerAtAll() {
        DBus.SessionBus.timeouts = 1000;
        verify(!load("https://a.example").ok);
    }

    // The page or widget was closed while KWallet showed its password dialog.
    function test_closedWhileWaiting_data() {
        return [{ tag: "load" }, { tag: "save" }];
    }

    function test_closedWhileWaiting(data) {
        DBus.SessionBus.isHeld = true;
        const store = stores.createObject(test);
        const got = { count: 0 };
        const count = function() { got.count++; };
        if (data.tag === "load") {
            store.load("https://a.example", count);
        } else {
            store.save("https://a.example", "key", count);
        }
        store.destroy();
        wait(100);

        // The answer comes after the dialog: nothing may throw.
        DBus.SessionBus.release();
        compare(got.count, 0);
    }
}
