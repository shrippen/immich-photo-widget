import QtQuick
import QtTest
import org.kde.kirigami as Kirigami
import org.kde.plasma.workspace.dbus as DBus
import "../../contents/ui"
import "../../contents/ui/ErrorKinds.js" as Errors
import "../../contents/ui/ImmichApi.js" as API
import "../../contents/ui/Permissions.js" as Permissions

// The setup on a new widget: three steps, the rights of the key and where it is shown.
TestCase {
    id: test
    name: "Setup"
    when: windowShown
    width: 600
    height: 700
    visible: true

    readonly property string host: "127.0.0.1:18283/v4"
    readonly property string server: "http://127.0.0.1:18283/v4"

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
            property string viewMode: "slideshow"
            property int refreshInterval: 300
            property var hiddenPhotos: []
        }
    }
    Component { id: stores; KeyStore {} }
    Component { id: views; SetupView { width: 360; height: 300 } }
    Component { id: entries; SetupEntry {} }
    Component { id: states; WidgetState {} }
    // A tile below the lower edge of a clipping item.
    Component {
        id: clipped
        Rectangle {
            width: 100
            height: 100
            color: "white"
            Item {
                width: 100
                height: 50
                clip: true
                TopTile { x: 10; y: 60; width: 80; height: 30; checked: true }
            }
        }
    }
    // A list which already has its photos and tells nothing more.
    Component {
        id: quietFeeds
        QtObject {
            property int firstRetry: 50
            property int longestRetry: 200
            property bool loading: false
            property string error: ""
        }
    }

    function init() {
        DBus.SessionBus.reset();
        change("");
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

    function stored(address = server) {
        const got = { key: null };
        createTemporaryObject(stores, test).load(address, function(ok, key) { got.key = key; });
        tryVerify(function() { return got.key !== null; });
        return got.key;
    }

    function store(key, address = server) {
        const got = { ok: null };
        createTemporaryObject(stores, test).save(address, key, function(ok) { got.ok = ok; });
        tryVerify(function() { return got.ok; });
    }

    function open(changes) {
        const settings = createTemporaryObject(configs, test, changes || {});
        const view = createTemporaryObject(views, test, { settings: settings });
        return { view: view, settings: settings };
    }

    function item(s, name) {
        return findChild(s.view, name);
    }

    function heading(s) {
        return item(s, "stepHeading").text;
    }

    function problem(s) {
        const label = item(s, "problem");
        return label.visible ? label.text : "";
    }

    function next(s) {
        const button = item(s, "next");
        tryVerify(function() { return button.enabled; });
        button.clicked();
    }

    function back(s) {
        item(s, "back").clicked();
    }

    function reach(s, step) {
        tryCompare(s.view, "step", step);
    }

    function toKey(s, address = server) {
        item(s, "address").text = address;
        next(s);
        reach(s, SetupView.Step.KEY);
    }

    function toPhotos(s, key = "key") {
        toKey(s);
        item(s, "key").text = key;
        next(s);
        reach(s, SetupView.Step.PHOTOS);
    }

    function card(s, kind) {
        return findChild(s.view, kind);
    }

    // The screen reader hears each step with its number.
    function test_stepNames() {
        const s = open();
        compare(findChild(item(s, "steps"), "step0").Accessible.name, "Step 1 of 3: Address, current");
        compare(findChild(item(s, "steps"), "step2").Accessible.name, "Step 3 of 3: Photos, upcoming");
    }

    // Wholly inside the part of the step that shows.
    function isSeen(s, name) {
        const view = item(s, "view");
        const thing = item(s, name);
        const top = thing.mapToItem(view, 0, 0).y;
        return thing.visible && top >= -0.5 && top + thing.height <= view.height + 0.5;
    }

    function sized(width, height) {
        const s = open();
        s.view.width = width;
        s.view.height = height;
        return s;
    }

    function sizes() {
        return [
            { tag: "360x270", width: 360, height: 270 },
            { tag: "360x300", width: 360, height: 300 },
            { tag: "480x400", width: 480, height: 400 }
        ];
    }

    function test_beginsAtTop_data() {
        return sizes();
    }

    // The sentence that says what to do and the field to do it in, both, at every step.
    function test_beginsAtTop(data) {
        const s = sized(data.width, data.height);
        item(s, "address").text = server;
        keyClick(Qt.Key_Return);
        reach(s, SetupView.Step.KEY);
        wait(200);
        verify(item(s, "plainNote").visible);
        compare(item(s, "view").contentY, 0);
        verify(isSeen(s, "stepHeading"));
        verify(isSeen(s, "key"));
    }

    function test_beginsAtOnce_data() {
        return sizes();
    }

    // As where the step is there before the first layout, e.g. in a widget that just opened.
    function test_beginsAtOnce(data) {
        const settings = createTemporaryObject(configs, test);
        const view = createTemporaryObject(views, test, { settings: settings, width: 0, height: 0 });
        const s = { view: view, settings: settings };
        s.view._server = server;
        s.view.step = SetupView.Step.KEY;
        wait(50);
        s.view.width = data.width;
        s.view.height = data.height;
        wait(200);
        compare(item(s, "view").contentY, 0);
        verify(isSeen(s, "stepHeading"));
        verify(isSeen(s, "key"));
    }

    function test_problemShown_data() {
        return sizes();
    }

    // Read further down, then "Next": the message comes into view, with the field if both fit.
    function test_problemShown(data) {
        const s = sized(data.width, data.height);
        toKey(s);
        wait(200);
        const view = item(s, "view");
        item(s, "key").text = "wrong";
        view.contentY = view.contentHeight - view.height;
        next(s);
        tryVerify(function() { return problem(s) !== ""; });
        tryVerify(function() { return isSeen(s, "problem"); });
        const top = item(s, "problem").mapToItem(view, 0, 0).y;
        const low = item(s, "key").mapToItem(view, 0, item(s, "key").height).y;
        if (low - top <= view.height) {
            verify(isSeen(s, "key"));
        }
    }

    // Two cards beside each other from 480 px, and nothing of them cut off.
    function test_cardColumns() {
        const s = sized(480, 400);
        toPhotos(s);
        wait(200);
        const first = card(s, "recent");
        const second = card(s, "favorites");
        compare(second.y, first.y);
        verify(second.x > first.x);

        ["recent", "favorites", "random", "album", "people"].forEach(function(kind) {
            verify(!isCut(card(s, kind)), kind);
        });
    }

    function isCut(item) {
        return item.truncated === true || Array.from(item.children).some(isCut);
    }

    // Nothing of a card may be drawn outside the part that scrolls.
    function test_tileStaysInside() {
        const box = createTemporaryObject(clipped, test);
        waitForRendering(box);
        const picture = grabImage(box);
        for (let y = 51; y < 100; y++) {
            verify(Qt.colorEqual(picture.pixel(10, y), "white"), "left edge at " + y);
            verify(Qt.colorEqual(picture.pixel(50, y), "white"), "middle at " + y);
        }
    }

    function test_walk_data() {
        return [{ tag: "v2" }, { tag: "v3" }, { tag: "v4" }];
    }

    function test_walk(data) {
        const address = "http://127.0.0.1:18283/" + data.tag;
        const s = open();
        compare(s.view.step, SetupView.Step.ADDRESS);
        verify(!item(s, "back").visible);
        verify(!item(s, "next").enabled);
        verify(item(s, "address").activeFocus);
        // The example stands once, below the field.
        compare(item(s, "address").placeholderText, "");
        compare(item(s, "steps").Accessible.name, "Step 1 of 3");

        item(s, "address").text = address;
        keyClick(Qt.Key_Return);
        reach(s, SetupView.Step.KEY);
        compare(s.settings.serverUrl, "");
        tryVerify(function() { return item(s, "key") && item(s, "key").activeFocus; });
        compare(item(s, "key").echoMode, TextInput.Password);
        compare(item(s, "key").Accessible.description, "Step 2 of 3");

        item(s, "key").text = " key ";
        keyClick(Qt.Key_Return);
        reach(s, SetupView.Step.PHOTOS);
        compare(s.settings.serverUrl, address);
        compare(s.settings.keyRevision, 1);
        compare(s.settings.setupOpen, true);
        compare(stored(address), "key");
        tryVerify(function() { return item(s, "key") === null; });
        tryVerify(function() { return card(s, "recent").activeFocus; });

        card(s, "favorites").clicked();
        compare(s.settings.contentSource, "recent");
        next(s);
        compare(s.settings.contentSource, "favorites");
        compare(s.settings.setupOpen, false);
    }

    // The default source is ready at once.
    function test_doneAtOnce() {
        const s = open();
        toPhotos(s);
        next(s);
        compare(s.settings.setupOpen, false);
        compare(s.settings.contentSource, "recent");
    }

    function test_backAndForth() {
        const s = open();
        toKey(s);
        item(s, "key").text = "half typed";
        back(s);
        reach(s, SetupView.Step.ADDRESS);
        compare(item(s, "address").text, server);

        toKey(s);
        compare(item(s, "key").text, "");
        item(s, "key").text = "key";
        next(s);
        reach(s, SetupView.Step.PHOTOS);
        card(s, "random").clicked();

        // The saved key stays; an empty field is enough.
        back(s);
        reach(s, SetupView.Step.KEY);
        compare(item(s, "key").placeholderText, "Saved in the wallet");
        next(s);
        reach(s, SetupView.Step.PHOTOS);
        compare(s.settings.keyRevision, 1);
        next(s);
        compare(s.settings.contentSource, "random");
    }

    // What was chosen in the settings while the step was open stays with "Done".
    function test_chosenInSettings_data() {
        return [{ tag: "untouched", pick: "" }, { tag: "picked before", pick: "favorites" }];
    }

    function test_chosenInSettings(data) {
        const s = open();
        toPhotos(s);
        if (data.pick) {
            card(s, data.pick).clicked();
        }

        s.settings.contentSource = "album";
        s.settings.albumId = "shared";
        next(s);
        compare(s.settings.contentSource, "album");
        compare(s.settings.albumId, "shared");
        compare(s.settings.setupOpen, false);
    }

    // What is picked afterwards counts again.
    function test_pickedAfterSettings() {
        const s = open();
        toPhotos(s);
        s.settings.contentSource = "random";
        card(s, "favorites").clicked();
        next(s);
        compare(s.settings.contentSource, "favorites");
    }

    // A saved key counts for its own address only.
    function test_otherAddress() {
        const s = open();
        toPhotos(s);
        back(s);
        back(s);
        toKey(s, "http://127.0.0.1:18283/v3");
        verify(!item(s, "next").enabled);
    }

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

    function test_wrongKey() {
        const s = open();
        toKey(s);
        item(s, "key").text = "typo";
        next(s);
        tryVerify(function() { return problem(s).includes("does not know this API key"); });
        compare(s.view.step, SetupView.Step.KEY);
        compare(item(s, "key").text, "typo");
        compare(s.settings.serverUrl, "");
        compare(s.settings.keyRevision, 0);
        compare(stored(), "");
    }

    function test_serverGoneAtKey() {
        const s = open();
        toKey(s);
        change("fail=503");
        item(s, "key").text = "key";
        next(s);
        tryCompare(item(s, "problem"), "visible", true);
        compare(problem(s), "No photo server answers at this address. Please check it.");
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
    }

    function test_lockedWallet() {
        const s = open();
        toKey(s);
        DBus.SessionBus.isLocked = true;
        item(s, "key").text = "key";
        next(s);
        tryVerify(function() { return problem(s).includes("press “Next” again"); });
        compare(s.settings.keyRevision, 0);
        compare(s.settings.setupOpen, false);
    }

    function test_neededRights_data() {
        return [
            { tag: "view", rights: "asset.read", says: "asset.view (show photos)" },
            { tag: "read", rights: "asset.view", says: "asset.read (find photos)" },
            { tag: "both", rights: "album.read", says: "asset.read (find photos), asset.view (show photos)" }
        ];
    }

    function test_neededRights(data) {
        change("rights=" + data.rights);
        const s = open();
        toKey(s);
        item(s, "key").text = "key";
        next(s);
        tryCompare(item(s, "problem"), "visible", true);
        compare(problem(s), "The key is missing: " + data.says
                + ". Allow this for the key in Immich and try again.");
        compare(s.view.step, SetupView.Step.KEY);
        compare(s.settings.keyRevision, 0);
        compare(stored(), "");
    }

    function test_optionalRights_data() {
        return [
            { tag: "albums", lacking: "album.read", kind: "album" },
            { tag: "people", lacking: "person.read", kind: "people" },
            { tag: "heart", lacking: "asset.update", kind: "" }
        ];
    }

    // Goes on; the source that needs the right says so and cannot be finished.
    function test_optionalRights(data) {
        const all = Permissions.NEEDED.concat(Permissions.OPTIONAL);
        change("rights=" + all.filter(function(r) { return r !== data.lacking; }).join(","));
        const s = open();
        toPhotos(s);
        compare(item(s, "heartNote").visible, data.kind === "");
        for (const kind of ["recent", "album", "people"]) {
            compare(card(s, kind).note.includes(data.lacking), kind === data.kind);
        }
        verify(item(s, "next").enabled);
        if (data.kind === "") {
            return;
        }
        card(s, data.kind).clicked();
        verify(!item(s, "next").enabled);
        compare(item(s, "chooseNote").text, card(s, data.kind).note);
    }

    function test_rightsAnswers_data() {
        return [{ tag: "none told", rights: "none" }, { tag: "all", rights: "all" }];
    }

    function test_rightsAnswers(data) {
        change("rights=" + data.rights);
        const s = open();
        toPhotos(s);
        compare(s.view._lacking, []);
    }

    function test_albumsNeedAChoice() {
        const s = open();
        toPhotos(s);
        card(s, "album").clicked();
        verify(!item(s, "next").enabled);
        verify(item(s, "chooseNote").visible);

        tryVerify(function() { return findChild(s.view, "shared") === null; });
        s.view._choice = Object.assign({}, s.view._choice, { albumId: "shared", albumName: ["shared"] });
        next(s);
        compare(s.settings.albumId, "shared");
        compare(s.settings.contentSource, "album");
    }

    // After a restart without a network the address is right and there is no field: nothing to
    // check, and the step asks again as soon as the photos come.
    function test_resumeWhileAway_data() {
        return [{ tag: "no answer", fail: "503" }, { tag: "server error", fail: "500" }];
    }

    function test_resumeWhileAway(data) {
        store("key");
        change("fail=" + data.fail);
        const settings = createTemporaryObject(configs, test,
                                               { serverUrl: server, keyRevision: 1, setupOpen: true });
        const widgetState = createTemporaryObject(states, test, { settings: settings });
        widgetState.feed.firstRetry = 100;
        const entry = createTemporaryObject(entries, test,
                                            { settings: settings, feed: widgetState.feed,
                                              width: 360, height: 300 });
        tryVerify(function() { return findChild(entry, "problem") !== null; });
        const s = { view: entry, settings: settings };
        tryCompare(item(s, "problem"), "visible", true);
        compare(problem(s), "The photo server does not answer. The photos come back by themselves.");

        change("rights=asset.read,asset.view");
        tryCompare(item(s, "problem"), "visible", false);
        tryVerify(function() { return item(s, "heartNote").visible; });
        // Before its settings, which the test drops first.
        entry.destroy();
    }

    // Only the question about the key's rights failed: step 3 asks again by itself, as long as
    // it is on screen.
    function test_asksRightsAgain() {
        store("key");
        change("fail=500");
        const settings = createTemporaryObject(configs, test,
                                               { serverUrl: server, keyRevision: 1, setupOpen: true });
        const entry = createTemporaryObject(entries, test,
                                            { settings: settings, width: 360, height: 300,
                                              feed: createTemporaryObject(quietFeeds, test) });
        tryVerify(function() { return findChild(entry, "problem") !== null; });
        const s = { view: entry, settings: settings };
        tryCompare(item(s, "problem"), "visible", true);

        entry.visible = false;
        change("rights=asset.read,asset.view");
        wait(500);
        const problemLabel = findChild(entry, "problem");
        compare(problemLabel.text, "The photo server does not answer. The photos come back by themselves.");

        entry.visible = true;
        tryCompare(problemLabel, "text", "");
        tryVerify(function() { return item(s, "heartNote").visible; });
        entry.destroy();
    }

    // Started again in the middle: step 3 is the first open one.
    function test_resume() {
        store("key");
        change("rights=asset.read,asset.view");
        const s = open({ serverUrl: server, keyRevision: 1, setupOpen: true });
        compare(s.view.step, SetupView.Step.PHOTOS);
        tryVerify(function() { return item(s, "heartNote").visible; });
        back(s);
        reach(s, SetupView.Step.KEY);
        verify(item(s, "next").enabled);
    }

    // The answer to a question left with "Back" changes nothing.
    function test_lateAfterBack() {
        const s = open();
        toKey(s);
        change("fail=late");
        item(s, "key").text = "key";
        next(s);
        verify(!item(s, "next").enabled);
        back(s);
        wait(700);
        compare(s.view.step, SetupView.Step.ADDRESS);
        compare(s.settings.serverUrl, "");
        compare(s.settings.keyRevision, 0);
        compare(s.settings.setupOpen, false);
        verify(item(s, "next").enabled);
    }

    // Left while the server is asked, or while the wallet asks for its password: nothing is kept.
    function test_backStoresNoKey_data() {
        return [{ tag: "server slow", held: false }, { tag: "wallet open", held: true }];
    }

    function test_backStoresNoKey(data) {
        const s = open();
        toKey(s);
        if (data.held) {
            DBus.SessionBus.isHeld = true;
        } else {
            change("fail=late");
        }
        item(s, "key").text = "key";
        next(s);
        if (data.held) {
            tryVerify(function() { return DBus.SessionBus.held.length === 1; });
        }
        back(s);
        DBus.SessionBus.release();
        wait(700);
        change("");
        compare(stored(), "");
    }

    // Not in a setting, not in the log, gone with the field.
    function test_keyNowhere() {
        const s = open();
        toKey(s);
        item(s, "key").text = "secret-typo";
        next(s);
        tryVerify(function() { return problem(s) !== ""; });
        item(s, "key").text = "key";
        next(s);
        reach(s, SetupView.Step.PHOTOS);
        for (const name of ["serverUrl", "contentSource", "albumId", "personId"]) {
            verify(!["key", "secret-typo"].includes(s.settings[name]), name);
        }
        const logged = Object.keys(s.view._link._log._written).join();
        verify(logged.includes("HTTP 401"));
        verify(!logged.includes("secret-typo"));
        compare(item(s, "key"), null);
    }

    // The marked rows of the drawing are filled, to show in dark themes too.
    function test_marked() {
        const s = open();
        toKey(s);
        const line = findChild(s.view, "keysLine");
        compare(line.color, Kirigami.Theme.highlightedTextColor);
        compare(findChild(line, "mark").color, Kirigami.Theme.highlightColor);
    }

    function test_keyPage() {
        const s = open();
        toKey(s);
        const step = item(s, "key").parent.parent;
        compare(step.keyPage, server + "/user-settings?isOpen=api-keys");
    }

    function test_settingUp_data() {
        return [
            { tag: "new", url: "", revision: 0, open: false, isSettingUp: true },
            { tag: "no address", url: "", revision: 2, open: false, isSettingUp: true },
            { tag: "never connected", url: "nas", revision: 0, open: false, isSettingUp: true },
            { tag: "not done", url: server, revision: 1, open: true, isSettingUp: true },
            { tag: "connected", url: server, revision: 1, open: false, isSettingUp: false },
            { tag: "server away", url: "http://127.0.0.1:1", revision: 1, open: false, isSettingUp: false },
            { tag: "key refused", url: server, revision: 1, open: false, isSettingUp: false, key: "typo" },
            { tag: "locked", url: server, revision: 1, open: false, isSettingUp: false, locked: true }
        ];
    }

    function test_settingUp(data) {
        if (data.key) {
            store(data.key, data.url);
        }
        DBus.SessionBus.isLocked = data.locked === true;
        const settings = createTemporaryObject(configs, test, {
            serverUrl: data.url, keyRevision: data.revision, setupOpen: data.open
        });
        const state = createTemporaryObject(states, test, { settings: settings });
        wait(100);
        compare(state.settingUp, data.isSettingUp);
    }

    function test_small() {
        const settings = createTemporaryObject(configs, test);
        const entry = createTemporaryObject(entries, test, { settings: settings, width: 150, height: 120 });
        const button = findChild(entry, "setupButton");
        verify(button.visible);
        compare(button.text, "Set up photos");
        verify(findChild(entry, "steps") === null);

        const popup = findChild(entry, "setupWindow") || entry.data.find(function(o) {
            return o.objectName === "setupWindow";
        });
        verify(!popup.visible);
        button.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        tryCompare(popup, "visible", true);
        tryVerify(function() { return findChild(popup.contentItem, "address") !== null; });
        popup.close();
    }

    // The words of the button wrap, or leave the icon alone; they are never cut.
    function test_smallWords_data() {
        return [
            { tag: "narrow", width: 90, height: 120, shown: true },
            { tag: "tiny", width: 40, height: 40, shown: false }
        ];
    }

    function test_smallWords(data) {
        const settings = createTemporaryObject(configs, test);
        const entry = createTemporaryObject(entries, test,
                                            { settings: settings, width: data.width, height: data.height });
        const words = findChild(entry, "setupWords");
        tryCompare(words, "visible", data.shown);
        if (data.shown) {
            verify(words.lineCount > 1);
            verify(!words.truncated);
            verify(words.contentWidth <= words.width);
        }
        entry.destroy();
        wait(0);
    }

    function test_roomEnough() {
        const settings = createTemporaryObject(configs, test);
        const entry = createTemporaryObject(entries, test, { settings: settings, width: 360, height: 270 });
        verify(!findChild(entry, "setupButton").visible);
        verify(findChild(entry, "address") !== null);

        // Before its settings, which the test drops first.
        entry.destroy();
        wait(0);
    }
}
