import QtQuick
import QtQuick.Controls as QQC2
import QtTest
import org.kde.plasma.workspace.dbus as DBus
import "../../contents/ui"
import "../../contents/ui/ImmichApi.js" as API

TestCase {
    id: test
    name: "ConfigConnection"
    when: windowShown
    width: 400
    height: 800
    visible: true

    readonly property string server: "http://127.0.0.1:18283/v4"
    readonly property string host: "127.0.0.1:18283/v4"

    Component { id: stores; KeyStore {} }

    SignalSpy { id: urlChanges; signalName: "cfg_serverUrlChanged" }

    function init() {
        DBus.SessionBus.reset();
        change("");
    }

    function cleanupTestCase() {
        change("");
    }

    // What the fake server does from now on, e.g. "fail=503"
    function change(query) {
        const got = { done: false };
        API._json(server, "", "change?" + query, null, function() { got.done = true; });
        tryVerify(function() { return got.done; });
    }

    function store(address, key) {
        const got = { ok: null };
        createTemporaryObject(stores, test).save(address, key, function(ok) { got.ok = ok; });
        tryVerify(function() { return got.ok; });
    }

    // The page as opened with a stored address; `key` is in the wallet unless empty.
    function openStored(key, address = server) {
        if (key !== "") {
            store(address, key);
        }
        return openPage({ cfg_serverUrl: address, cfg_keyRevision: 1 });
    }

    function openConnected() {
        const page = openStored("key");
        tryVerify(function() { return says(page, "Connected to " + host); });
        urlChanges.clear();
        return page;
    }

    function i18n(text) {
        const args = Array.from(arguments).slice(1);
        return text.replace(/%(\d)/g, function(all, n) { return args[n - 1]; });
    }

    // The page as shipped, without the row labels: only Kirigami itself can attach those.
    function openPage(props) {
        const request = new XMLHttpRequest();
        request.open("GET", "http://127.0.0.1:18283/v4/api/source?file=configConnection.qml");
        request.send();
        tryCompare(request, "readyState", XMLHttpRequest.DONE);

        const code = request.responseText.replace(/Kirigami\.FormData\.\w+:[^\n}]*/g, "");
        const page = createTemporaryQmlObject(code, test,
                                              String(Qt.resolvedUrl("../../contents/ui/page.qml")));
        for (const key in props) {
            page[key] = props[key];
        }
        page.width = width;
        page.height = height;
        urlChanges.target = page;
        urlChanges.clear();
        return page;
    }

    // The first item below item that accepts() takes.
    function find(item, accepts) {
        if (accepts(item)) {
            return item;
        }
        for (const child of item.children) {
            const found = find(child, accepts);
            if (found) {
                return found;
            }
        }
        return null;
    }

    function urlField(page) {
        return find(page, function(i) { return i instanceof QQC2.TextField && i.echoMode !== TextInput.Password; });
    }

    // What Plasma writes shows in the field; typing alone stores nothing.
    function test_serverUrl() {
        const page = openPage();
        const field = urlField(page);

        page.cfg_serverUrl = "https://a.example";
        compare(field.text, "https://a.example");

        field.forceActiveFocus();
        field.selectAll();
        keyClick(Qt.Key_B);
        compare(field.text, "b");
        compare(page.cfg_serverUrl, "https://a.example");
        compare(urlChanges.count, 1);

        page.cfg_serverUrl = "https://c.example";
        compare(field.text, "https://c.example");
    }

    function test_connect() {
        const page = openPage();
        const field = urlField(page);
        field.text = " " + server + "/ ";
        find(page, function(i) { return i.echoMode === TextInput.Password; }).text = "key";

        find(page, function(i) { return i.text === "Connect"; }).clicked();
        compare(field.text, server);
        compare(page.cfg_serverUrl, "");
        tryCompare(page, "cfg_keyRevision", 1);
        compare(page.cfg_serverUrl, server);

        // The field still follows after the page tidied the address.
        page.cfg_serverUrl = "https://c.example";
        compare(field.text, "https://c.example");
    }

    // Presses "Connect" with this key and waits for the end of the attempt.
    function connectWith(key) {
        const page = openPage();
        urlField(page).text = server;
        const secret = find(page, function(i) { return i.echoMode === TextInput.Password; });
        secret.text = key;

        const button = find(page, function(i) { return i.text === "Connect"; });
        button.clicked();
        verify(!button.enabled);
        verify(says(page, "Connecting…"));
        tryVerify(function() { return !says(page, "Connecting…"); });
        return { page: page, secret: secret, button: button };
    }

    function test_nobodyAtHttp() {
        const page = openPage();
        urlField(page).text = "http://127.0.0.1:1";
        find(page, function(i) { return i.echoMode === TextInput.Password; }).text = "key";
        button(page, "Connect").clicked();
        tryVerify(function() {
            return says(page, "No photo server answers at this address. Please check it or leave out http://.");
        });
    }

    function test_movedPlainAway() {
        change("redirect=http://0.0.0.0:18283");
        const got = connectWith("key");
        change("");
        verify(says(got.page, "can only be reached unencrypted. If you want that anyway, type this "
                              + "address: http://0.0.0.0:18283/v4"));
    }

    function test_movedServer() {
        change("redirect=http://localhost:18283");
        const got = connectWith("key");
        change("");
        const words = "The photo server has moved. Type this address: http://localhost:18283/v4";
        verify(says(got.page, words));
        // It names what the server sent: never markup.
        const drawn = find(got.page, function(i) { return i.truncated !== undefined && i.text === words; });
        compare(drawn.textFormat, Text.PlainText);
    }

    // Whether a line of the page contains this text.
    function says(page, text) {
        return find(page, function(i) {
            // A Text of any kind, also the one a callout draws.
            return i.truncated !== undefined && i.visible && i.text.includes(text);
        }) !== null;
    }

    function test_connected() {
        const got = connectWith(" key ");
        verify(says(got.page, "Connected."));
        compare(got.secret.text, "");
        compare(got.page.cfg_keyRevision, 1);
    }

    function test_connectFails_data() {
        return [
            { tag: "wrong key", key: "typo", isLocked: false, says: "does not know this API key" },
            { tag: "not stored", key: "key", isLocked: true, says: "could not be saved" },
        ];
    }

    // The key stays in the field for the next try.
    function test_connectFails(data) {
        DBus.SessionBus.isLocked = data.isLocked;
        const got = connectWith(data.key);
        verify(says(got.page, data.says));
        compare(got.secret.text, data.key);
        compare(got.page.cfg_serverUrl, "");
        compare(got.page.cfg_keyRevision, 0);
        verify(got.button.enabled);
    }

    function card(page) {
        return find(page, function(i) { return i.objectName === "card"; });
    }

    function button(page, text) {
        return find(page, function(i) { return i instanceof QQC2.Button && i.text === text; });
    }

    // The sign in front of the card's sentence: "✓" or "!".
    function sign(page) {
        return card(page).sign;
    }

    function spinner(page) {
        return find(page, function(i) { return i instanceof QQC2.BusyIndicator; });
    }

    function guide(page) {
        return find(page, function(i) { return i.objectName === "rights"; });
    }

    function test_state_data() {
        return [
            { tag: "nothing", url: "", revision: 0 },
            { tag: "address only", url: "https://photos.example.org", revision: 0 },
            { tag: "key only", url: "", revision: 1 }
        ];
    }

    // The fields with the guide; showing writes nothing and asks nothing.
    function test_state(data) {
        const page = openPage();
        page.cfg_keyRevision = data.revision;
        page.cfg_serverUrl = data.url;
        wait(50);

        verify(!card(page).visible);
        verify(urlField(page).visible);
        verify(guide(page).visible);
        compare(DBus.SessionBus.reads, 0);
        compare(page.cfg_serverUrl, data.url);
        compare(urlChanges.count, data.url === "" ? 0 : 1);
    }

    // The card names the server without the scheme.
    function test_cardHost_data() {
        return [
            { tag: "https", url: "https://photos.example.org", host: "photos.example.org" },
            { tag: "http, port, folder", url: "http://nas:2283/immich", host: "nas:2283/immich" },
            { tag: "slashes, any case", url: "HTTPS://nas.lan//", host: "nas.lan" }
        ];
    }

    function test_cardHost(data) {
        const page = openPage({ cfg_serverUrl: data.url });
        compare(card(page).host, data.host);
    }

    function test_checked_data() {
        return [
            { tag: "address first", first: "cfg_serverUrl", second: "cfg_keyRevision" },
            { tag: "revision first", first: "cfg_keyRevision", second: "cfg_serverUrl" }
        ];
    }

    // Asked once; "connected" only after the server said so.
    function test_checked(data) {
        store(server, "key");
        change("fail=late");
        const values = { cfg_serverUrl: server + "/", cfg_keyRevision: 2 };
        const page = openPage();
        page[data.first] = values[data.first];
        page[data.second] = values[data.second];
        urlChanges.clear();

        verify(card(page).visible);
        verify(says(page, "Checking the connection…"));
        verify(!says(page, "Connected to"));
        compare(sign(page), "i");
        verify(spinner(page).visible);

        tryVerify(function() { return says(page, "Connected to " + host); });
        compare(sign(page), "✓");
        verify(!spinner(page).visible);
        verify(!guide(page).visible);
        compare(DBus.SessionBus.reads, 1);
        compare(urlChanges.count, 0);
        compare(page.cfg_keyRevision, 2);
    }

    function test_refused_data() {
        return [
            { tag: "rejected", key: "typo", query: "", says: "no longer accepts the saved key" },
            { tag: "none stored", key: "", query: "",
              says: "No key is stored for this photo server. Please paste your API key." },
            { tag: "right missing", key: "key", query: "fail=403", says: "may not show these photos" }
        ];
    }

    // The fields with the reason above them and the guide open.
    function test_refused(data) {
        change(data.query);
        const page = openStored(data.key);
        tryVerify(function() { return says(page, data.says); });

        verify(!card(page).visible);
        verify(urlField(page).visible);
        compare(urlField(page).text, server);
        verify(guide(page).visible);
        verify(!button(page, "Cancel").visible);

        const reason = find(page, function(i) {
            return i.truncated !== undefined && i.visible && i.text.includes(data.says);
        });
        tryVerify(function() {
            return reason.mapToItem(page, 0, 0).y < urlField(page).mapToItem(page, 0, 0).y;
        });
        compare(urlChanges.count, 0);
        compare(page.cfg_keyRevision, 1);
    }

    // The reason goes once the person tries again.
    function test_refusedThenConnect() {
        const page = openStored("typo");
        tryVerify(function() { return says(page, "no longer accepts the saved key"); });

        find(page, function(i) { return i.echoMode === TextInput.Password; }).text = "key";
        button(page, "Connect").clicked();
        tryCompare(page, "cfg_keyRevision", 2);
        verify(card(page).visible);
        verify(says(page, "Connected to " + host));
        verify(!says(page, "no longer accepts the saved key"));
    }

    function test_away_data() {
        return [
            { tag: "no answer", address: "http://127.0.0.1:1", query: "" },
            { tag: "server error", address: server, query: "fail=500" },
            { tag: "unavailable", address: server, query: "fail=503" }
        ];
    }

    function test_away(data) {
        change(data.query);
        const page = openStored("key", data.address);
        const name = data.address.replace("http://", "");
        tryVerify(function() { return says(page, name + " is not answering right now."); });

        verify(card(page).visible);
        verify(!says(page, "Connected to"));
        compare(sign(page), "!");
        verify(button(page, "Change").visible);
        verify(button(page, "Check again").visible);
        verify(!guide(page).visible);
    }

    function test_checkAgain() {
        change("fail=503");
        const page = openStored("key");
        tryVerify(function() { return says(page, "is not answering"); });

        change("");
        button(page, "Check again").forceActiveFocus(Qt.TabFocusReason);
        // The wallet waits, or the answer could be there before keyClick returns.
        DBus.SessionBus.isHeld = true;
        keyClick(Qt.Key_Return);
        // Kante presses an own button with a short animation.
        tryVerify(function() { return says(page, "Checking the connection…"); });
        DBus.SessionBus.release();
        tryVerify(function() { return says(page, "Connected to " + host); });
        verify(!button(page, "Check again").visible);
    }

    function test_locked() {
        store(server, "key");
        DBus.SessionBus.isLocked = true;
        const page = openStored("");
        tryVerify(function() { return says(page, "wallet with the API key is locked"); });
        verify(card(page).visible);
        verify(!says(page, "Connected to"));
        verify(!button(page, "Change").visible);

        DBus.SessionBus.isLocked = false;
        button(page, "Check again").clicked();
        tryVerify(function() { return says(page, "Connected to " + host); });
    }

    // An answer to a question the person has moved on from changes nothing.
    function test_lateAfterChange() {
        store(server, "typo");
        DBus.SessionBus.isHeld = true;
        const page = openStored("");
        tryCompare(DBus.SessionBus.held, "length", 1);

        button(page, "Change").clicked();
        DBus.SessionBus.release();
        wait(500);

        verify(!says(page, "no longer accepts the saved key"));
        verify(button(page, "Cancel").visible);

        // Back at the card, the question is still open, so it is asked again.
        button(page, "Cancel").clicked();
        tryVerify(function() { return says(page, "no longer accepts the saved key"); });
    }

    function test_lateAfterConnect() {
        store(server, "typo");
        change("fail=late");
        const page = openStored("");
        tryCompare(DBus.SessionBus, "reads", 1);

        // Only the question is slow: connecting is done before its answer.
        wait(50);
        change("");

        button(page, "Change").clicked();
        find(page, function(i) { return i.echoMode === TextInput.Password; }).text = "key";
        button(page, "Connect").clicked();
        tryCompare(page, "cfg_keyRevision", 2);
        wait(500);

        verify(card(page).visible);
        verify(says(page, "Connected to " + host));
        verify(!says(page, "no longer accepts the saved key"));
        // The question, and the old key read before the new one is written.
        compare(DBus.SessionBus.reads, 2);
    }

    function test_change() {
        const page = openConnected();

        button(page, "How to get the key").forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        tryVerify(function() { return guide(page).visible; });

        button(page, "Change").forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        tryVerify(function() { return !card(page).visible; });
        verify(urlField(page).activeFocus);
        compare(urlField(page).text, server);
        compare(urlChanges.count, 0);
        compare(page.cfg_keyRevision, 1);
    }

    // Typing an address beside an old key does not make the card claim a connection.
    function test_typing() {
        const page = openPage({ cfg_keyRevision: 1 });
        urlField(page).forceActiveFocus();
        keyClick(Qt.Key_B);

        compare(page.cfg_serverUrl, "");
        verify(!card(page).visible);
        verify(urlField(page).visible);
        // There is nothing to go back to.
        verify(!button(page, "Cancel").visible);
    }

    // "Cancel" goes back to the card and forgets what was typed.
    function test_cancel() {
        const page = openConnected();
        button(page, "Change").clicked();
        urlField(page).text = "https://other.example";
        const secret = find(page, function(i) { return i.echoMode === TextInput.Password; });
        secret.text = "typed";

        button(page, "Cancel").forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);

        tryVerify(function() { return card(page).visible; });
        verify(says(page, "Connected to " + host));
        compare(urlField(page).text, server);
        compare(secret.text, "");
        compare(urlChanges.count, 0);
        compare(page.cfg_keyRevision, 1);
    }

    // A click on the guide lasts only until the state of the page changes again.
    function test_guideFollows() {
        const page = openPage({ cfg_serverUrl: "" });
        const toggle = button(page, "How to get the key");
        toggle.clicked();
        verify(!guide(page).visible);

        urlField(page).text = server;
        find(page, function(i) { return i.echoMode === TextInput.Password; }).text = "key";
        button(page, "Connect").clicked();
        tryCompare(page, "cfg_keyRevision", 1);
        verify(!guide(page).visible);

        button(page, "Change").clicked();
        verify(guide(page).visible);
        button(page, "Cancel").clicked();
        verify(!guide(page).visible);
    }

    function test_cardAfterConnect() {
        const page = openConnected();
        button(page, "Change").clicked();
        find(page, function(i) { return i.echoMode === TextInput.Password; }).text = "key";

        button(page, "Connect").clicked();
        tryCompare(page, "cfg_keyRevision", 2);
        verify(card(page).visible);
        verify(says(page, "Connected to " + host));
        verify(says(page, "Connected. Press"));
        verify(!guide(page).visible);
    }

    // A needed right is named; only a new key helps.
    function test_missingRight() {
        change("rights=asset.read");
        const page = openStored("key");
        tryVerify(function() { return says(page, "The key is missing: asset.view (show photos)"); });
        verify(!card(page).visible);
    }

    // Without an optional one the connection stands, with a note.
    function test_optionalRight() {
        change("rights=asset.read,asset.view,album.read,person.read");
        const page = openStored("key");
        tryVerify(function() {
            return says(page, "The key is missing: asset.update (set the heart). Everything else works.");
        });
        verify(card(page).visible);
    }

    // Keys from before “On this day” lack its right: said only once that source is chosen.
    function test_memoryRight() {
        change("rights=asset.read,asset.view,asset.update,album.read,person.read");
        const note = "The key is missing: memory.read (show photos from earlier years). Everything else works.";
        const page = openStored("key");
        tryVerify(function() { return card(page).visible; });
        verify(!says(page, note));
        page.cfg_contentSource = "memories";
        tryVerify(function() { return says(page, note); });
    }

    // A key from before there were faces to read is not nagged.
    function test_missingFaceRight() {
        change("rights=asset.read,asset.view,asset.update,album.read,person.read");
        const page = openStored("key");
        tryVerify(function() { return says(page, "Connected to " + host); });
        verify(!says(page, "The key is missing"));
    }

    // As in the setup: at home http is found by itself, with a note.
    function test_bareHomeAddress() {
        const page = openPage();
        urlField(page).text = host;
        find(page, function(i) { return i.echoMode === TextInput.Password; }).text = "key";
        button(page, "Connect").clicked();
        tryCompare(page, "cfg_keyRevision", 1);
        compare(page.cfg_serverUrl, server);
        verify(says(page, "Connected in your own network, without encryption as is usual there."));
    }

    function test_bareAwayAddress() {
        const page = openPage();
        urlField(page).text = "0.0.0.0:18283/v4";
        find(page, function(i) { return i.echoMode === TextInput.Password; }).text = "key";
        button(page, "Connect").clicked();
        tryVerify(function() { return says(page, "type this address: http://0.0.0.0:18283/v4"); });
        compare(page.cfg_serverUrl, "");
        compare(page.cfg_keyRevision, 0);
    }

    // "Cancel" during an attempt: the new key is not kept.
    function test_cancelStoresNoKey() {
        const page = openConnected();
        store(server, "old");
        button(page, "Change").clicked();
        DBus.SessionBus.isHeld = true;
        find(page, function(i) { return i.echoMode === TextInput.Password; }).text = "key";
        button(page, "Connect").clicked();
        tryVerify(function() { return DBus.SessionBus.held.length === 1; });

        verify(button(page, "Cancel").enabled);
        button(page, "Cancel").clicked();
        DBus.SessionBus.release();
        wait(500);
        compare(page.cfg_keyRevision, 1);
        compare(DBus.SessionBus.entries["Immich Photo Widget/" + server], "old");
    }
}
