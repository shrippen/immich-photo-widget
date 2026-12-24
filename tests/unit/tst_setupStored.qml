import QtQuick
import QtTest
import org.kde.plasma.workspace.dbus as DBus
import "../../contents/ui"

// The address stored meanwhile, e.g. on the settings page, while the setup is open.
SetupCase {
    id: test
    name: "SetupStored"

    readonly property string other: "http://127.0.0.1:18283/v3"

    // As the settings page does it: the key in the wallet, then the two settings.
    function connectElsewhere(s) {
        store("key", other);
        s.settings.serverUrl = other;
        s.settings.keyRevision++;
    }

    function field(s) {
        return item(s, "address").text;
    }

    function test_atAddress() {
        const s = open();
        connectElsewhere(s);
        tryCompare(item(s, "address"), "text", other);
    }

    function test_atAddressTyped() {
        const s = open();
        item(s, "address").text = host;
        connectElsewhere(s);
        wait(50);
        compare(field(s), host);
        compare(s.settings.serverUrl, other);
    }

    // The server found for the old address is not gone to any more.
    function test_whileSearched() {
        const s = open({ serverUrl: server });
        change("fail=late");
        next(s);
        connectElsewhere(s);
        wait(700);
        compare(s.view.step, SetupView.Step.ADDRESS);
        compare(field(s), other);
    }

    // A key typed for the old address goes nowhere else.
    function test_atKey() {
        const s = open({ serverUrl: server });
        next(s);
        reach(s, SetupView.Step.KEY);
        item(s, "key").text = "key";
        connectElsewhere(s);
        compare(item(s, "key").text, "");
        compare(item(s, "key").placeholderText, "Saved in the wallet");
        next(s);
        reach(s, SetupView.Step.PHOTOS);
        compare(s.settings.serverUrl, other);
        compare(s.settings.keyRevision, 1);
    }

    function test_atKeyTyped() {
        const s = open({ serverUrl: other });
        toKey(s);
        item(s, "key").text = "key";
        s.settings.serverUrl = "http://127.0.0.1:18283/v2";
        compare(item(s, "key").text, "key");
        next(s);
        reach(s, SetupView.Step.PHOTOS);
        compare(s.settings.serverUrl, server);
    }

    // The key on its way is neither kept nor is its address written back.
    function test_whileConnecting() {
        const s = open({ serverUrl: server });
        next(s);
        reach(s, SetupView.Step.KEY);
        change("fail=late");
        item(s, "key").text = "key";
        next(s);
        connectElsewhere(s);
        wait(700);
        compare(s.settings.serverUrl, other);
        compare(s.settings.keyRevision, 1);
        change("");
        compare(stored(), "");
    }

    // Connected here with a bare address, then in the settings.
    function test_atPhotos() {
        const s = open();
        toKey(s, host);
        item(s, "key").text = "key";
        next(s);
        reach(s, SetupView.Step.PHOTOS);
        connectElsewhere(s);
        back(s);
        reach(s, SetupView.Step.KEY);
        compare(s.view._server, other);
        back(s);
        reach(s, SetupView.Step.ADDRESS);
        compare(field(s), other);
    }

    // The same, changed only after going back to the address.
    function test_backAfterBare() {
        const s = open();
        toKey(s, host);
        item(s, "key").text = "key";
        next(s);
        reach(s, SetupView.Step.PHOTOS);
        back(s);
        back(s);
        reach(s, SetupView.Step.ADDRESS);
        connectElsewhere(s);
        tryCompare(item(s, "address"), "text", other);
    }

    // The rights asked about are those of the new server's key.
    function test_rightsAsked() {
        const s = open();
        toPhotos(s);
        change("rights=asset.read,asset.view");
        connectElsewhere(s);
        tryVerify(function() { return item(s, "heartNote").visible; });
    }
}
