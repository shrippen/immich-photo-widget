import QtQuick
import QtTest
import org.kde.plasma.plasmoid
import org.kde.plasma.workspace.dbus as DBus
import "../../contents/ui"

// An open settings page against settings which the widget changes meanwhile. Plasma's part is
// played as in its AppletConfiguration.qml: the page gets every setting of main.xml when it opens,
// and "Apply" writes back each one the page declares.
TestCase {
    id: test
    name: "SettingsPage"
    when: windowShown
    width: 600
    height: 900
    visible: true

    readonly property string server: "http://127.0.0.1:18283/v4"
    readonly property var pages: ["configConnection", "configPhotos", "configLook"]

    Component { id: stores; KeyStore {} }
    Component { id: spies; SignalSpy {} }

    function init() {
        DBus.SessionBus.reset();
        Plasmoid.configuration = createConfig();
    }

    function cleanup() {
        Plasmoid.configuration = undefined;
    }

    function i18n(text) {
        const args = Array.from(arguments).slice(1);
        return text.replace(/%(\d)/g, function(all, n) { return args[n - 1]; });
    }

    function i18np(one, many, count) {
        return i18n(count === 1 ? one : many, count);
    }

    function source(file) {
        const request = new XMLHttpRequest();
        request.open("GET", server + "/api/source?file=" + file);
        request.send();
        tryCompare(request, "readyState", XMLHttpRequest.DONE);
        return request.responseText;
    }

    // As Plasmoid.configuration: a property per setting, and valueChanged for each write. A list
    // is handed out as a live reference, as Qt does: always the same one, changed in place.
    function createConfig() {
        const types = { String: "string", Int: "int", Bool: "bool", Double: "real", StringList: "var" };
        const entry = /<entry name="(\w+)" type="(\w+)">\s*<default>([^<]*)<\/default>/g;
        const xml = source("main.xml");
        const names = [];
        let code = "";
        for (let found = entry.exec(xml); found; found = entry.exec(xml)) {
            const name = found[1];
            let value = found[3] === "" ? "0" : found[3];
            if (found[2] === "String") {
                value = JSON.stringify(found[3]);
            }
            let write = "";
            if (found[2] === "StringList") {
                value = "_" + name;
                code += "readonly property var " + value + ": []\n";
                write = "if (" + name + " !== " + value + ") { " + value + ".splice.apply(" + value
                    + ", [0, " + value + ".length].concat(Array.from(" + name + "))); " + name + " = "
                    + value + "; return; }\n";
            }
            names.push(name);
            code += "property " + types[found[2]] + " " + name + ": " + value + "\n"
                + "on" + name[0].toUpperCase() + name.slice(1) + "Changed: {\n" + write
                + "valueChanged('" + name + "', " + name + ")\n}\n";
        }
        compare(names.length, xml.split("<entry ").length - 1);
        return createTemporaryQmlObject("import QtQuick\nQtObject {\n" + code
            + "signal valueChanged(string key, var value)\n"
            + "function keys() { return " + JSON.stringify(names) + "; }\n}", test);
    }

    // What a list is when the page opens: in Plasma a copy was seen, the live one is possible too.
    readonly property int copied: 0
    readonly property int live: 1

    // As Plasma opens a page: every setting is there from the start. Without the row labels:
    // only Kirigami itself can attach those.
    function openPage(file, lists = copied) {
        const code = source(file + ".qml").replace(/Kirigami\.FormData\.\w+:[^\n}]*/g, "")
                                          .replace(/^SettingsPage \{/m, "Component { SettingsPage {") + "}";
        const component = createTemporaryQmlObject(code, test,
                                                   String(Qt.resolvedUrl("../../contents/ui/page.qml")));
        const config = Plasmoid.configuration;
        const props = { width: width, height: height };
        config.keys().forEach(function(key) {
            const value = config[key];
            const isCopied = lists === copied && typeof value === "object";
            props["cfg_" + key] = isCopied ? Array.from(value) : value;
        });
        return createTemporaryObject(component, test, props);
    }

    // Plasma's saveConfig()
    function apply(page) {
        const config = Plasmoid.configuration;
        config.keys().forEach(function(key) {
            if (("cfg_" + key) in page) {
                config[key] = page["cfg_" + key];
            }
        });
    }

    function values() {
        const config = Plasmoid.configuration;
        const all = {};
        config.keys().forEach(function(key) { all[key] = config[key]; });
        return JSON.stringify(all);
    }

    // What the widget writes when its setup ends and a photo is hidden, in its order.
    function setUp() {
        const got = { ok: null };
        createTemporaryObject(stores, test).save(server, "key", function(ok) { got.ok = ok; });
        tryVerify(function() { return got.ok; });
        const config = Plasmoid.configuration;
        config.setupOpen = true;
        config.serverUrl = server;
        config.keyRevision++;
        config.contentSource = "album";
        config.albumId = "a1";
        config.albumName = ["Summer"];
        config.hiddenPhotos = ["p1"];
        config.setupOpen = false;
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

    function says(page, text) {
        return find(page, function(i) { return i.visible && i.text === text; }) !== null;
    }

    function pageRows() {
        return pages.map(function(file) { return { tag: file, file: file }; });
    }

    function test_applyKeeps_data() { return pageRows(); }

    // "OK" on a page which was open all along undoes nothing.
    function test_applyKeeps(data) {
        const page = openPage(data.file);
        setUp();
        const before = values();
        apply(page);
        compare(values(), before);
    }

    function test_ownChange_data() { return pageRows(); }

    // What was changed on the page wins, everything else follows the widget, also after "Apply".
    function test_ownChange(data) {
        const config = Plasmoid.configuration;
        const page = openPage(data.file);
        page.cfg_frameStyle = "plasma";
        config.frameStyle = "passepartout";
        config.hiddenPhotos = ["p1"];
        compare(page.cfg_frameStyle, "plasma");
        compare(page.cfg_hiddenPhotos, ["p1"]);

        apply(page);
        compare(config.frameStyle, "plasma");
        compare(config.hiddenPhotos, ["p1"]);
        config.frameStyle = "rounded";
        compare(page.cfg_frameStyle, "rounded");
    }

    function test_lists_data() {
        return [{ tag: "copied at opening", lists: copied }, { tag: "live at opening", lists: live }];
    }

    // Lists follow the widget, one change after the other, and "Apply" keeps them.
    function test_lists(data) {
        const config = Plasmoid.configuration;
        const page = openPage("configPhotos", data.lists);
        const heard = createTemporaryObject(spies, test, { target: page,
                                                           signalName: "cfg_hiddenPhotosChanged" });
        for (const hidden of [["p1"], ["p1", "p2"], []]) {
            heard.clear();
            config.hiddenPhotos = hidden;
            compare(Array.from(page.cfg_hiddenPhotos), hidden);
            compare(heard.count, 1);
            apply(page);
            compare(Array.from(config.hiddenPhotos), hidden);
        }

        for (const album of [["a1", "Summer"], ["a2", "Winter"]]) {
            config.albumId = album[0];
            config.albumName = [album[1]];
            compare(page.cfg_albumId, album[0]);
            compare(Array.from(page.cfg_albumName), [album[1]]);
        }
        apply(page);
        compare(config.albumId, "a2");
        compare(Array.from(config.albumName), ["Winter"]);
    }

    function test_ownAlbums_data() {
        return test_lists_data().concat([
            // Another album of the same name: id and name stay together.
            { tag: "same name", lists: copied, mine: "Summer" }
        ]);
    }

    // The albums chosen on the page stay, whatever the widget writes.
    function test_ownAlbums(data) {
        const config = Plasmoid.configuration;
        config.albumId = "a1";
        config.albumName = ["Summer"];
        const page = openPage("configPhotos", data.lists);
        const mine = data.mine || "Mine";
        page.cfg_albumId = "a3";
        page.cfg_albumName = [mine];

        for (const album of [["a2", "Winter"], ["a4", "Spring"]]) {
            config.albumId = album[0];
            config.albumName = [album[1]];
            compare(page.cfg_albumId, "a3");
            compare(Array.from(page.cfg_albumName), [mine]);
        }
        apply(page);
        compare(config.albumId, "a3");
        compare(Array.from(config.albumName), [mine]);
    }

    // Address and revision come from one side, never one from each.
    function test_pair_data() {
        return [
            { tag: "both mine", url: "https://mine", revision: 3 },
            { tag: "address mine", url: "https://mine", revision: 0 },
            { tag: "key mine", url: "", revision: 1 }
        ];
    }

    function test_pair(data) {
        const config = Plasmoid.configuration;
        const page = openPage("configLook");
        page.cfg_serverUrl = data.url;
        page.cfg_keyRevision = data.revision;
        config.serverUrl = "https://theirs";
        config.keyRevision = 7;
        compare(page.cfg_serverUrl, data.url);
        compare(page.cfg_keyRevision, data.revision);

        // Saved, it is the widget's state, which the page follows again.
        apply(page);
        compare(config.serverUrl, data.url);
        compare(config.keyRevision, data.revision);
        config.serverUrl = "https://later";
        config.keyRevision = 9;
        compare(page.cfg_serverUrl, "https://later");
        compare(page.cfg_keyRevision, 9);
    }

    function test_connectionShows() {
        const page = openPage("configConnection");
        const card = find(page, function(i) { return i.objectName === "card"; });
        verify(!card.visible);
        setUp();
        tryVerify(function() { return says(page, "Connected to 127.0.0.1:18283/v4"); });
        verify(card.visible);
        compare(find(page, function(i) { return i.placeholderText === "https://photos.example.com"; }).text,
                server);
    }

    // Left at the fields after "Change", the page shows the new connection, too.
    function test_connectionAtFields() {
        setUp();
        const page = openPage("configConnection");
        tryVerify(function() { return says(page, "Connected to 127.0.0.1:18283/v4"); });
        page._change();

        const config = Plasmoid.configuration;
        const other = "http://localhost:18283/v4";
        createTemporaryObject(stores, test).save(other, "key", function() {});
        config.serverUrl = other;
        config.keyRevision++;
        tryVerify(function() { return says(page, "Connected to localhost:18283/v4"); });
    }

    readonly property string mine: "http://localhost:18283/typed/v4"
    readonly property string theirs: "http://127.0.0.1:18283/widget/v4"

    function fields(page) {
        return {
            address: find(page, function(i) { return i.placeholderText === "https://photos.example.com"; }),
            key: find(page, function(i) { return i.echoMode === TextInput.Password; })
        };
    }

    function button(page, text) {
        return find(page, function(i) { return i.text === text && i.clicked !== undefined; });
    }

    // Presses "Connect" as the user can: not while it is disabled.
    function connect(page) {
        if (button(page, "Connect").enabled) {
            button(page, "Connect").clicked();
        }
    }

    // What the fake server got with this key, at any address of the widget.
    function arrived(key) {
        const request = new XMLHttpRequest();
        request.open("GET", server + "/api/requests?keys=1");
        request.send();
        tryCompare(request, "readyState", XMLHttpRequest.DONE);
        return JSON.parse(request.responseText).filter(function(r) {
            return r[0].startsWith("/widget/") && r[1] === key;
        }).length;
    }

    // The widget connects while address and key are typed on the page.
    function connectWidget() {
        const got = { ok: null };
        createTemporaryObject(stores, test).save(theirs, "key", function(ok) { got.ok = ok; });
        tryVerify(function() { return got.ok; });
        const config = Plasmoid.configuration;
        config.serverUrl = theirs;
        config.keyRevision++;
    }

    function type(page, address, key) {
        fields(page).address.text = address;
        fields(page).key.text = key;
    }

    // Address and key belong together: the typed key must not stay beside another address.
    function test_typedThenConnected() {
        const page = openPage("configConnection");
        type(page, mine, "typed-first");
        connectWidget();
        compare(fields(page).address.text, theirs);
        compare(fields(page).key.text, "");

        tryVerify(function() { return says(page, "Connected to 127.0.0.1:18283/widget/v4"); });
        button(page, "Change").clicked();
        connect(page);
        wait(300);
        compare(arrived("typed-first"), 0);
        // The server does tell which keys came.
        verify(arrived("key") > 0);
    }

    function test_failedAttempt_data() {
        return [
            { tag: "wrong key", address: mine, key: "typed-wrong" },
            { tag: "not reachable", address: "http://127.0.0.1:1/v4", key: "typed-away" }
        ];
    }

    // The widget connects while the page's own attempt runs, which then fails.
    function test_failedAttempt(data) {
        const page = openPage("configConnection");
        type(page, data.address, data.key);
        connect(page);
        connectWidget();
        compare(fields(page).address.text, data.address);
        compare(fields(page).key.text, data.key);

        tryVerify(function() { return button(page, "Connect").enabled; });
        const card = find(page, function(i) { return i.objectName === "card"; });
        verify(!card.visible);
        verify(button(page, "Cancel").visible);
        verify(fields(page).address.visible);
        compare(fields(page).address.text, data.address);
        compare(fields(page).key.text, data.key);
        verify(find(page, function(i) { return i.visible && i.text === page._status; }) !== null);
        verify(page._status !== "" && page._status !== "Connecting…", page._status);

        button(page, "Cancel").clicked();
        tryVerify(function() { return says(page, "Connected to 127.0.0.1:18283/widget/v4"); });
        compare(fields(page).address.text, theirs);
        compare(fields(page).key.text, "");
        compare(arrived(data.key), 0);
    }

    // The page's own attempt, when it works, is what counts.
    function test_ownAttemptWins() {
        const page = openPage("configConnection");
        type(page, mine, "key");
        connect(page);
        connectWidget();
        tryVerify(function() { return says(page, "Connected to localhost:18283/typed/v4"); });
        apply(page);
        compare(Plasmoid.configuration.serverUrl, mine);
    }

    function test_photosShows() {
        const page = openPage("configPhotos");
        setUp();
        const card = find(page, function(i) { return i.objectName === "album"; });
        tryVerify(function() { return card.isChosen; });
        const picker = find(page, function(i) { return i.noneText !== undefined && i.visible; });
        compare(picker.chosenCount, 1);
        compare(picker.serverUrl, server);
        compare(picker.revision, 1);
    }
}
