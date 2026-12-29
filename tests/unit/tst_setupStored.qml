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

    // The first album or face on screen; findChild does not reach a grid's tiles.
    function tile(item) {
        if (item.visible && item.isChosen !== undefined && item.pictureId !== undefined) {
            return item;
        }
        for (const child of item.children) {
            const found = tile(child);
            if (found) {
                return found;
            }
        }
        return null;
    }

    // Makes it the only source: several can be chosen, each with a picker of its own.
    function choose(s, kind) {
        const before = (s.view._choice.contentSource || "recent").split(" ");
        card(s, kind).clicked();
        before.filter(function(other) { return other !== kind; })
              .forEach(function(other) { card(s, other).clicked(); });
    }

    function pick(s, kind) {
        choose(s, kind);
        tryVerify(function() { return tile(s.view) !== null; });
        tile(s.view).clicked();
    }

    // Albums and people belong to a server, the source and themes do not.
    function test_picksDropped() {
        const s = open();
        toPhotos(s);
        pick(s, "album");
        pick(s, "people");
        verify(s.view._choice.albumId !== "" && s.view._choice.personId !== "");
        choose(s, "themes");
        item(s, "snow").clicked();
        connectElsewhere(s);
        next(s);
        compare(s.settings.albumId, "");
        compare(s.settings.albumName, []);
        compare(s.settings.personId, "");
        compare(s.settings.personName, []);
        compare(s.settings.themes, "snow");
        compare(s.settings.contentSource, "themes");
    }

    function test_pickNeededAnew() {
        const s = open();
        toPhotos(s);
        pick(s, "album");
        verify(item(s, "next").enabled);
        connectElsewhere(s);
        verify(!item(s, "next").enabled);
        compare(waitsFor(s), "Choose at least one album.");
    }

    // Back to step 1, another address typed, connected
    function reconnect(s, address) {
        back(s);
        back(s);
        toKey(s, address);
        item(s, "key").text = "key";
        next(s);
        reach(s, SetupView.Step.PHOTOS);
    }

    function test_picksOfOwnAddress() {
        const s = open();
        toPhotos(s);
        pick(s, "album");
        reconnect(s, other);
        compare(s.view._choice.albumId, undefined);
        verify(!item(s, "next").enabled);
    }

    // The same server, written without http://
    function test_picksStay_data() {
        return [{ tag: "typed here" }, { tag: "stored elsewhere" }];
    }

    function test_picksStay(data) {
        const s = open();
        toPhotos(s);
        pick(s, "album");
        const picked = s.view._choice.albumId;
        if (data.tag === "typed here") {
            reconnect(s, host);
        } else {
            s.settings.serverUrl = host;
        }
        compare(s.view._choice.albumId, picked);
    }

    // As a user types it: setting the text from here would cut the field off the setup.
    function type(s, address) {
        item(s, "address").selectAll();
        for (const letter of address) {
            keyClick(letter);
        }
    }

    // The stored server, typed without http://, is no other one.
    function test_bareTyped() {
        const s = open({ serverUrl: server });
        type(s, host);
        next(s);
        reach(s, SetupView.Step.KEY);
        back(s);
        connectElsewhere(s);
        tryCompare(item(s, "address"), "text", other);
    }

    function test_bareSearched() {
        const s = open({ serverUrl: server });
        type(s, host);
        change("fail=late");
        next(s);
        connectElsewhere(s);
        wait(700);
        compare(s.view.step, SetupView.Step.ADDRESS);
        compare(field(s), other);
    }

    // Found before, then the stored one typed again, and the other one stored during its search
    function test_storedFoundBefore() {
        const s = open({ serverUrl: server });
        toKey(s, other);
        back(s);
        type(s, server);
        change("fail=late");
        next(s);
        connectElsewhere(s);
        wait(700);
        compare(s.view.step, SetupView.Step.ADDRESS);
        compare(field(s), other);
    }

    function test_storedAfterNone() {
        const s = open({ serverUrl: server });
        next(s);
        reach(s, SetupView.Step.KEY);
        s.settings.serverUrl = "";
        connectElsewhere(s);
        compare(s.view._server, other);
    }
}
