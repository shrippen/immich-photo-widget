import QtQuick
import QtQuick.Controls as QQC2
import QtTest
import org.kde.plasma.workspace.dbus as DBus

TestCase {
    id: test
    name: "ConfigConnection"
    when: windowShown
    width: 400
    height: 800
    visible: true

    readonly property string server: "http://127.0.0.1:18283/v4"

    SignalSpy { id: urlChanges; signalName: "cfg_serverUrlChanged" }

    function init() {
        DBus.SessionBus.reset();
    }

    function i18n(text, value) {
        return text.replace("%1", value);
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

    // Whether a line of the page contains this text.
    function says(page, text) {
        return find(page, function(i) {
            return i instanceof QQC2.Label && i.visible && i.text.includes(text);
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

    function guide(page) {
        return find(page, function(i) {
            return i instanceof QQC2.Label && i.text.includes("Required API key permissions:");
        });
    }

    function test_state_data() {
        return [
            { tag: "nothing", url: "", revision: 0, isConnected: false },
            { tag: "address only", url: "https://photos.example.org", revision: 0, isConnected: false },
            { tag: "key only", url: "", revision: 1, isConnected: false },
            { tag: "connected", url: "https://photos.example.org/", revision: 2, isConnected: true }
        ];
    }

    // The card or the fields; the guide is open beside the fields. Showing writes nothing.
    function test_state(data) {
        const page = openPage();
        page.cfg_keyRevision = data.revision;
        page.cfg_serverUrl = data.url;

        compare(card(page).visible, data.isConnected);
        compare(urlField(page).visible, !data.isConnected);
        compare(guide(page).visible, !data.isConnected);
        compare(says(page, "Connected to photos.example.org"), data.isConnected);
        compare(page.cfg_serverUrl, data.url);
        compare(urlChanges.count, data.url === "" ? 0 : 1);
    }

    function test_change() {
        const page = openPage({ cfg_serverUrl: "https://photos.example.org", cfg_keyRevision: 1 });
        urlChanges.clear();

        button(page, "How to get the key").forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        verify(guide(page).visible);

        button(page, "Change").forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        verify(!card(page).visible);
        verify(urlField(page).activeFocus);
        compare(urlField(page).text, "https://photos.example.org");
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
        const page = openPage({ cfg_serverUrl: "https://photos.example.org", cfg_keyRevision: 1 });
        urlChanges.clear();
        button(page, "Change").clicked();
        urlField(page).text = "https://other.example";
        const secret = find(page, function(i) { return i.echoMode === TextInput.Password; });
        secret.text = "typed";

        button(page, "Cancel").forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);

        verify(card(page).visible);
        verify(says(page, "Connected to photos.example.org"));
        compare(urlField(page).text, "https://photos.example.org");
        compare(secret.text, "");
        compare(urlChanges.count, 0);
        compare(page.cfg_keyRevision, 1);
    }

    function test_cardAfterConnect() {
        const page = openPage({ cfg_serverUrl: server, cfg_keyRevision: 1 });
        button(page, "Change").clicked();
        find(page, function(i) { return i.echoMode === TextInput.Password; }).text = "key";

        button(page, "Connect").clicked();
        tryCompare(page, "cfg_keyRevision", 2);
        verify(card(page).visible);
        verify(says(page, "Connected to 127.0.0.1:18283/v4"));
        verify(says(page, "Connected. Press"));
        verify(!guide(page).visible);
    }
}
