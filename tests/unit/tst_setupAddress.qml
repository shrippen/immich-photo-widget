import QtQuick
import QtTest
import "../../contents/ui"
import "../../contents/ui/ImmichApi.js" as API

// The address of the server in the setup: what is taken and what is said about it.
SetupCase {
    id: test
    name: "SetupAddress"

    function test_urls_data() {
        return [
            { tag: "bare", typed: " nas:2283/ ", urls: ["https://nas:2283", "http://nas:2283"] },
            { tag: "https", typed: "https://nas", urls: ["https://nas"] },
            { tag: "http", typed: "http://nas", urls: ["http://nas"] }
        ];
    }

    function test_urls(data) {
        compare(API.serverUrls(data.typed), data.urls);
    }

    function test_homeAddress_data() {
        const home = ["nas", "nas:2283/photos", "localhost:2283", "127.0.0.1", "10.1.2.3", "172.16.0.1",
                      "172.31.255.1", "192.168.1.20:2283", "169.254.3.4", "[::1]:2283", "[fd12::5]",
                      "[fe80::1]", "nas.local", "Photos.LAN", "immich.home", "nas.home.arpa",
                      "pi.internal", "box.fritz.box", "http://nas.local"];
        const away = ["photos.example.org", "8.8.8.8", "172.32.0.1", "172.15.0.1", "192.169.1.1",
                      "11.0.0.1", "[2001:db8::1]", "192.168.1.1.example.org", "10.example.org",
                      "fd.example.org", "evil.lan.example.org", "192.168.1.1@example.org",
                      "nas@example.org", "3232235777", "0x7f000001", "example\u3002org", "%65xample%2eorg", ""];
        return home.map(function(a) { return { tag: "home " + a, address: a, isHome: true }; })
            .concat(away.map(function(a) { return { tag: "away " + a, address: a, isHome: false }; }));
    }

    function test_homeAddress(data) {
        compare(API.isHomeAddress(data.address), data.isHome);
    }

    function test_downgrade_data() {
        return [
            { tag: "to http", asked: "https://a.example", got: "http://a.example/api/server/ping", isDown: true },
            { tag: "stays", asked: "https://a.example", got: "https://b.example/api/server/ping", isDown: false },
            { tag: "was http", asked: "http://nas", got: "http://nas/api/server/ping", isDown: false },
            { tag: "upgraded", asked: "http://nas", got: "https://nas/api/server/ping", isDown: false }
        ];
    }

    function test_downgrade(data) {
        compare(API.isDowngrade(data.asked, data.got), data.isDown);
    }

    // The fake server has no https. 127.0.0.1 is at home; 0.0.0.0 reaches it, too, and stands for
    // a server away from home, which must not get the key over http.
    function test_plainAway() {
        const s = open();
        item(s, "address").text = "0.0.0.0:18283/v4";
        next(s);
        tryVerify(function() { return problem(s).includes("type this address: http://0.0.0.0:18283/v4"); });
        compare(s.view.step, SetupView.Step.ADDRESS);
    }

    // Typed with http://, that is what is wanted.
    function test_plainTyped() {
        const s = open();
        toKey(s, "http://0.0.0.0:18283/v4");
        verify(!item(s, "plainNote").visible);
    }

    function test_plainNote() {
        const s = open();
        toKey(s, host);
        compare(item(s, "plainNote").text, "Not encrypted, which is common in your own network.");
        verify(item(s, "plainNote").visible);
    }

    function test_movedPlainAway() {
        change("redirect=http://0.0.0.0:18283");
        const s = open();
        item(s, "address").text = server;
        next(s);
        tryVerify(function() {
            return problem(s) === "The photo server can only be reached unencrypted."
                + " If you want that anyway, type this address: http://0.0.0.0:18283/v4";
        });
    }

    // The Text that draws these words, e.g. inside a callout.
    function drawn(item, words) {
        if (item.text === words && item.truncated !== undefined) {
            return item;
        }
        for (const child of item.children) {
            const found = drawn(child, words);
            if (found) {
                return found;
            }
        }
        return null;
    }

    function test_movedServer() {
        change("redirect=http://localhost:18283");
        const s = open();
        item(s, "address").text = server;
        next(s);
        tryVerify(function() {
            return problem(s) === "The photo server has moved. Type this address: http://localhost:18283/v4";
        });
        // It names what the server sent: never markup.
        compare(drawn(item(s, "problem"), problem(s)).textFormat, Text.PlainText);
        compare(s.view.step, SetupView.Step.ADDRESS);
    }

    // Without a scheme https fails here, so http is taken.
    function test_bareAddress() {
        const s = open();
        toKey(s, host);
        item(s, "key").text = "key";
        next(s);
        reach(s, SetupView.Step.PHOTOS);
        compare(s.settings.serverUrl, server);
    }

    function test_wrongAddress_data() {
        return [
            { tag: "nobody", address: "http://127.0.0.1:1" },
            { tag: "bare nobody", address: "127.0.0.1:1" },
            { tag: "web page", address: "http://127.0.0.1:18283/web" },
            { tag: "https typed", address: "https://127.0.0.1:18283/v4" }
        ];
    }

    function test_wrongAddress(data) {
        const s = open();
        item(s, "address").text = data.address;
        next(s);
        // Typed with https://, the sentence also says that at home it is often http://.
        let says = data.tag === "https typed" ? "starts with “http://”" : "No photo server answers";
        if (data.address.startsWith("http://")) {
            says = "Please check it or leave out http://.";
        }
        tryVerify(function() { return problem(s).includes(says); });
        compare(s.view.step, SetupView.Step.ADDRESS);
        compare(item(s, "address").text, data.address);
        compare(s.settings.serverUrl, "");
    }

    // What is wrong with the address is said where it can be typed: back in step 1.
    function test_movedAtKey_data() {
        return [
            { tag: "moved", to: "http://localhost:18283", says: "Type this address: http://localhost:18283/v4" },
            { tag: "unencrypted", to: "http://0.0.0.0:18283", says: "unencrypted. If you want that anyway, type this address: http://0.0.0.0:18283/v4" }
        ];
    }

    function test_movedAtKey(data) {
        const s = open();
        toKey(s);
        change("redirect=" + data.to);
        item(s, "key").text = "key";
        next(s);
        reach(s, SetupView.Step.ADDRESS);
        tryVerify(function() { return problem(s).includes(data.says); });
        compare(item(s, "address").text, server);
        compare(stored(), "");

        // The step went back by itself: a key still being pasted must not show in the address.
        wait(50);
        verify(!item(s, "address").activeFocus);
        keyClick(Qt.Key_K);
        compare(item(s, "address").text, server);
    }
}
