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
}
