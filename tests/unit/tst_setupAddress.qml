import QtQuick
import QtTest
import "../../contents/ui"

// The address of the server in the setup: what is taken and what is said about it.
SetupCase {
    id: test
    name: "SetupAddress"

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
        compare(item(s, "plainNote").text, "Connected in your own network, without encryption as is usual there.");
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
