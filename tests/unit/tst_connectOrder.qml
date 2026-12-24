import QtQuick
import QtQuick.Controls as QQC2
import QtTest
import org.kde.plasma.workspace.dbus as DBus
import "../../contents/ui"
import "../../contents/ui/ImmichApi.js" as API

// Connecting, on the settings page and in the setup: what is sent where, with or without the key,
// and in which order the settings are written.
TestCase {
    id: test
    name: "ConnectOrder"
    when: windowShown
    width: 400
    height: 800
    visible: true

    readonly property string server: "http://127.0.0.1:18283/v4"
    readonly property string host: "127.0.0.1:18283/v4"
    readonly property string ping: "/v4/api/server/ping"
    // The names of the settings, as they were written
    property var written: []

    Component {
        id: configs
        QtObject {
            property string serverUrl: ""
            property int keyRevision: 0
            property bool setupOpen: false
            property string contentSource: "recent"
            property string albumId: ""
            property var albumName: []
            property string personId: ""
            property var personName: []
            property int photoCount: 5
            property bool useAllPhotos: false
            property bool shufflePhotos: false
            onServerUrlChanged: test.written.push("serverUrl")
            onKeyRevisionChanged: test.written.push("keyRevision")
            onSetupOpenChanged: test.written.push("setupOpen")
        }
    }
    Component { id: views; SetupView { width: 360; height: 600 } }

    function init() {
        DBus.SessionBus.reset();
        change("");
        written = [];
    }

    function cleanupTestCase() {
        change("");
    }

    function i18n(text) {
        const args = Array.from(arguments).slice(1);
        return text.replace(/%(\d)/g, function(all, n) { return args[n - 1]; });
    }

    function i18np(one, many, count) {
        return (count === 1 ? one : many).replace("%1", count);
    }

    function change(query) {
        const got = { done: false };
        API._json(server, "", "change?" + query, null, function() { got.done = true; });
        tryVerify(function() { return got.done; });
    }

    // [[path, key], …] of all the fake server was asked, without what tests ask.
    function asked() {
        const request = new XMLHttpRequest();
        request.open("GET", server + "/api/requests?keys=1", false);
        request.send();
        return JSON.parse(request.responseText).filter(function(one) {
            return !/\/api\/(requests|change|source)/.test(one[0]);
        });
    }

    // The page as shipped, without the row labels: only Kirigami itself can attach those.
    function openPage() {
        const request = new XMLHttpRequest();
        request.open("GET", server + "/api/source?file=configConnection.qml", false);
        request.send();
        const code = request.responseText.replace(/Kirigami\.FormData\.\w+:[^\n}]*/g, "");
        const page = createTemporaryQmlObject(code, test,
                                              String(Qt.resolvedUrl("../../contents/ui/page.qml")));
        page.cfg_serverUrlChanged.connect(function() { test.written.push("serverUrl"); });
        page.cfg_keyRevisionChanged.connect(function() { test.written.push("keyRevision"); });
        page.width = width;
        page.height = height;
        return page;
    }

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

    function fields(page) {
        return {
            url: find(page, function(i) { return i instanceof QQC2.TextField && i.echoMode !== TextInput.Password; }),
            key: find(page, function(i) { return i.echoMode === TextInput.Password; })
        };
    }

    function button(page, text) {
        return find(page, function(i) { return i instanceof QQC2.Button && i.text === text; });
    }

    function connect(page, address) {
        fields(page).url.text = address;
        fields(page).key.text = "key";
        button(page, "Connect").clicked();
    }

    function isBarePing(one) {
        return one[0] === ping && !one[1];
    }

    // The pings come first and without the key; everything after them carries the key.
    function checkSent(sent, pings) {
        verify(sent.length > pings);
        sent.forEach(function(one, i) {
            if (i < pings) {
                verify(isBarePing(one), JSON.stringify(sent));
                return;
            }
            verify(one[0] !== ping, JSON.stringify(sent));
            compare(one[1], "key", one[0]);
        });
    }

    function test_page_data() {
        // Without a scheme the server is looked for first; with one, connecting asks it at once.
        return [{ tag: "with a scheme", typed: server + "/", pings: 1 },
                { tag: "bare", typed: host, pings: 2 }];
    }

    function test_page(data) {
        const page = openPage();
        const before = asked().length;
        connect(page, data.typed);
        // With a scheme the field is tidied before any answer.
        compare(fields(page).url.text, data.typed === host ? host : server);
        tryCompare(page, "cfg_keyRevision", 1);
        compare(fields(page).url.text, server);
        compare(written, ["serverUrl", "keyRevision"]);
        checkSent(asked().slice(before), data.pings);
    }

    // "Cancel" while the server is still looked for: the key goes nowhere.
    function test_cancelSendsNoKey() {
        const page = openPage();
        connect(page, server);
        tryCompare(page, "cfg_keyRevision", 1);
        button(page, "Change").clicked();
        const before = asked().length;

        change("hold=server/ping");
        connect(page, host);
        tryVerify(function() { return asked().length > before; });
        button(page, "Cancel").clicked();
        change("");
        wait(500);

        const sent = asked().slice(before);
        verify(sent.every(isBarePing), JSON.stringify(sent));
        compare(page.cfg_keyRevision, 1);
    }

    function test_setup() {
        const settings = createTemporaryObject(configs, test);
        const view = createTemporaryObject(views, test, { settings: settings });
        const next = findChild(view, "next");
        let before = asked().length;

        // Step 1 only looks for the server.
        findChild(view, "address").text = server;
        next.clicked();
        tryCompare(view, "step", SetupView.Step.KEY);
        const sent = asked().slice(before);
        compare(sent.length, 1);
        verify(isBarePing(sent[0]), JSON.stringify(sent[0]));

        before = asked().length;
        tryVerify(function() { return findChild(view, "key") !== null; });
        findChild(view, "key").text = "key";
        next.clicked();
        tryCompare(view, "step", SetupView.Step.PHOTOS);
        // First of all "setupOpen", so the photos do not show in between.
        compare(written, ["setupOpen", "serverUrl", "keyRevision"]);
        checkSent(asked().slice(before), 1);
    }
}
