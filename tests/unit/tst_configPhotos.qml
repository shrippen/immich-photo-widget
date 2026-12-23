import QtQuick
import QtQuick.Controls as QQC2
import QtTest
import org.kde.plasma.workspace.dbus as DBus
import "../../contents/ui"
import "../../contents/ui/ErrorKinds.js" as Errors
import "../../contents/ui/PhotoSource.js" as Source

TestCase {
    id: test
    name: "ConfigPhotos"
    when: windowShown
    width: 400
    height: 800
    visible: true

    readonly property string server: "http://127.0.0.1:18283/v4"
    readonly property string notConnected: "Connect to your photo server first: choose “Connection” on the left."

    Component { id: stores; KeyStore {} }

    function init() {
        DBus.SessionBus.reset();
    }

    function change(query) {
        const request = new XMLHttpRequest();
        request.open("GET", server + "/api/change?" + query);
        request.send();
        tryCompare(request, "readyState", XMLHttpRequest.DONE);
    }

    function cleanup() {
        change("");
    }

    function i18n(text, value) {
        return text.replace("%1", value);
    }

    function i18np(one, many, count) {
        return i18n(count === 1 ? one : many, count);
    }

    // The page as shipped, without the row labels: only Kirigami itself can attach those.
    function openPage(props) {
        const request = new XMLHttpRequest();
        request.open("GET", "http://127.0.0.1:18283/v4/api/source?file=configPhotos.qml");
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
        return page;
    }

    // All items below item, without the rows inside the lists.
    function findAll(item, accepts, found = []) {
        if (accepts(item)) {
            found.push(item);
        }
        if (item instanceof GridView) {
            return found;
        }
        for (const child of item.children) {
            findAll(child, accepts, found);
        }
        return found;
    }

    // The picker on screen.
    function picker(page) {
        return findAll(page, function(i) { return i.noneText !== undefined && i.visible; })[0];
    }

    // What the line above the tiles says is chosen.
    function summary(page) {
        return findAll(picker(page), function(i) {
            return i instanceof QQC2.Label && i.visible && i.elide === Text.ElideRight;
        })[0].text;
    }

    function grid(page) {
        return findAll(picker(page), function(i) { return i instanceof GridView; })[0];
    }

    // The tiles that exist, in the order of the grid.
    function tiles(page) {
        const view = grid(page);
        view.forceLayout();
        const found = [];
        for (let i = 0; i < view.count; i++) {
            const cell = view.itemAtIndex(i);
            if (cell) {
                found.push(cell.children[0]);
            }
        }
        return found;
    }

    function tile(page, name) {
        return tiles(page).find(function(t) { return t.name === name; });
    }

    // A connected page, once its tiles are there.
    function connected(source, props = {}) {
        store("key");
        const page = openPage(Object.assign({ cfg_contentSource: source, cfg_serverUrl: server,
                                              cfg_keyRevision: 1 }, props));
        tryVerify(function() { return picker(page)._isReady; });
        return page;
    }

    function requests() {
        const request = new XMLHttpRequest();
        request.open("GET", server + "/api/requests");
        request.send();
        tryCompare(request, "readyState", XMLHttpRequest.DONE);
        return JSON.parse(request.responseText);
    }

    // Requests since `before`, a length of requests(), that match the pattern.
    function asked(before, pattern) {
        return requests().slice(before).filter(function(path) { return pattern.test(path); });
    }

    function card(page, kind) {
        return findAll(page, function(i) { return i.objectName === kind; })[0];
    }

    // The kinds of the cards that show as chosen.
    function chosenCards(page) {
        return Source.SOURCES.map(function(s) { return s.kind; }).filter(function(kind) {
            return card(page, kind).isChosen;
        }).join();
    }

    // The empty-choice text of each picker on screen.
    function pickers(page) {
        return findAll(page, function(i) { return i.noneText !== undefined; }).filter(function(p) {
            return p.visible;
        }).map(function(p) { return p.noneText; }).join();
    }

    function test_source_data() {
        return [
            { tag: "recent", pickers: "" },
            { tag: "favorites", pickers: "" },
            { tag: "random", pickers: "" },
            { tag: "album", pickers: "No albums selected" },
            { tag: "people", pickers: "No people selected" }
        ];
    }

    function test_source(data) {
        const page = openPage({ cfg_contentSource: "none yet" });
        mouseClick(card(page, data.tag));
        compare(page.cfg_contentSource, data.tag);
        compare(pickers(page), data.pickers);

        // The stored value comes back as the same card.
        const again = openPage({ cfg_contentSource: data.tag });
        compare(chosenCards(again), data.tag);
    }

    // A new row in the table needs a card here, and a new id a row.
    function test_everySource() {
        compare(Source.SOURCES.map(function(s) { return s.kind; }).sort(),
                Object.values(Source.Kind).sort());

        const page = openPage({ cfg_contentSource: "none yet" });
        compare(chosenCards(page), Source.Kind.RECENT);

        const names = new Set();
        const icons = new Set();
        Source.SOURCES.forEach(function(source) {
            const look = card(page, source.kind).look;
            verify(look.name !== "" && look.text !== "", source.kind);
            names.add(look.name);
            icons.add(look.icon);
        });
        compare(names.size, Source.SOURCES.length);
        compare(icons.size, Source.SOURCES.length);
    }

    function test_cardKeys_data() {
        return [
            { tag: "space", from: "favorites", key: Qt.Key_Space, to: "favorites" },
            { tag: "return", from: "favorites", key: Qt.Key_Return, to: "favorites" },
            { tag: "enter", from: "favorites", key: Qt.Key_Enter, to: "favorites" },
            { tag: "right", from: "favorites", key: Qt.Key_Right, to: "random" },
            { tag: "down", from: "favorites", key: Qt.Key_Down, to: "random" },
            { tag: "left", from: "favorites", key: Qt.Key_Left, to: "recent" },
            { tag: "up over the start", from: "recent", key: Qt.Key_Up, to: "people" },
            { tag: "right over the end", from: "people", key: Qt.Key_Right, to: "recent" }
        ];
    }

    function test_cardKeys(data) {
        const page = openPage({ cfg_contentSource: "album" });
        card(page, data.from).forceActiveFocus(Qt.TabFocusReason);
        keyClick(data.key);

        compare(page.cfg_contentSource, data.to);
        compare(chosenCards(page), data.to);
        verify(card(page, data.to).activeFocus);
    }

    function test_cardTab() {
        const page = openPage({ cfg_contentSource: "album" });
        card(page, "recent").forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Tab);

        verify(card(page, "favorites").activeFocus);
        compare(page.cfg_contentSource, "album");
    }

    SignalSpy { id: writes }

    // Opening writes nothing: Plasma would offer "Apply" without a change.
    function test_opensQuiet_data() {
        return Object.values(Source.Kind).concat("a typo").map(function(kind) { return { tag: kind }; });
    }

    function test_opensQuiet(data) {
        const page = openPage({});
        writes.target = page;
        writes.signalName = "cfg_contentSourceChanged";
        writes.clear();

        // As Plasma writes it
        page.cfg_contentSource = data.tag;
        wait(50);
        compare(page.cfg_contentSource, data.tag);
        compare(writes.count, data.tag === "recent" ? 0 : 1);
    }

    // Long texts wrap instead of widening the page.
    function test_narrow() {
        const page = openPage({});
        page.width = 300;
        const grid = card(page, "recent").parent;
        tryCompare(grid, "columns", 1);
        page.width = 600;
        tryCompare(grid, "columns", 2);
        for (const source of Source.SOURCES) {
            const item = card(page, source.kind);
            verify(item.mapToItem(page, item.width, 0).x <= 600, source.kind);
        }
    }

    function slider(page) {
        return findAll(page, function(i) { return i instanceof QQC2.Slider; })[0];
    }

    function says(page, text) {
        return findAll(page, function(i) { return i.visible && i.text === text; }).length > 0;
    }

    function test_step_data() {
        return [
            { tag: "5 s", step: 0, mode: "slideshow", seconds: 5, says: "every 5 seconds" },
            { tag: "10 s", step: 1, mode: "slideshow", seconds: 10, says: "every 10 seconds" },
            { tag: "30 s", step: 2, mode: "slideshow", seconds: 30, says: "every 30 seconds" },
            { tag: "1 min", step: 3, mode: "slideshow", seconds: 60, says: "every minute" },
            { tag: "10 min", step: 4, mode: "slideshow", seconds: 600, says: "every 10 minutes" },
            { tag: "1 h", step: 5, mode: "slideshow", seconds: 3600, says: "every hour" },
            // The interval stays for the way back to the slideshow.
            { tag: "day", step: 6, mode: "daily", seconds: 17, says: "every day" }
        ];
    }

    function test_step(data) {
        const page = openPage({ cfg_slideshowInterval: 17, cfg_viewMode: "none yet" });
        const pace = slider(page);
        pace.forceActiveFocus();
        keyClick(Qt.Key_Home);
        keyClick(Qt.Key_Left);
        if (data.step === 0) {
            keyClick(Qt.Key_Right);
            keyClick(Qt.Key_Left);
        }
        for (let i = 0; i < data.step; i++) {
            keyClick(Qt.Key_Right);
        }

        compare(page.cfg_viewMode, data.mode);
        compare(page.cfg_slideshowInterval, data.step === 6 ? 3600 : data.seconds);
        compare(pace.value, data.step);
        verify(says(page, "New photo: " + data.says));
    }

    function test_storedPace_data() {
        return [
            { tag: "between, down", mode: "slideshow", seconds: 17, step: 1, says: "every 10 seconds" },
            { tag: "between, up", mode: "slideshow", seconds: 25, step: 2, says: "every 30 seconds" },
            { tag: "beyond the steps", mode: "slideshow", seconds: 9999, step: 5, says: "every hour" },
            { tag: "below the steps", mode: "slideshow", seconds: 1, step: 0, says: "every 5 seconds" },
            { tag: "daily", mode: "daily", seconds: 17, step: 6, says: "every day" }
        ];
    }

    // What is stored shows as the nearest step and stays as it is.
    function test_storedPace(data) {
        const page = openPage({});
        writes.target = page;
        writes.signalName = "cfg_slideshowIntervalChanged";
        writes.clear();
        page.cfg_viewMode = data.mode;
        page.cfg_slideshowInterval = data.seconds;
        wait(50);

        compare(slider(page).value, data.step);
        verify(says(page, "New photo: " + data.says));
        compare(page.cfg_slideshowInterval, data.seconds);
        compare(page.cfg_viewMode, data.mode);
        compare(writes.count, data.seconds === 10 ? 0 : 1);
    }

    // Every setting the page shows, at values it cannot show exactly: none is written.
    function test_allStored() {
        const stored = {
            cfg_contentSource: "album", cfg_viewMode: "daily", cfg_slideshowInterval: 17,
            cfg_refreshInterval: 1234, cfg_photoCount: 999, cfg_useAllPhotos: true,
            cfg_shufflePhotos: true, cfg_dailyResetHour: 7, cfg_albumId: "a,b",
            cfg_albumName: ["A", "B"]
        };
        const page = openPage(stored);
        more(page).clicked();
        wait(50);
        for (const key in stored) {
            compare(page[key], stored[key], key);
        }
    }

    function more(page) {
        return findAll(page, function(i) { return i instanceof QQC2.Button && i.text === "More"; })[0];
    }

    function box(page, text) {
        return findAll(page, function(i) { return i instanceof QQC2.CheckBox && i.text === text; })[0];
    }

    // The number of photos, then the hour.
    function spins(page) {
        return findAll(page, function(i) { return i instanceof QQC2.SpinBox; });
    }

    function refresh(page) {
        return findAll(page, function(i) { return i instanceof QQC2.ComboBox; })[0];
    }

    function test_more() {
        const page = openPage({});
        verify(!box(page, "Shuffle").visible);

        more(page).forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        verify(box(page, "Shuffle").visible);
        verify(!spins(page)[1].visible);

        mouseClick(box(page, "Shuffle"));
        compare(page.cfg_shufflePhotos, true);

        mouseClick(box(page, "All photos"));
        compare(page.cfg_useAllPhotos, true);
        verify(!spins(page)[0].enabled);

        more(page).forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Space);
        verify(!box(page, "Shuffle").visible);
    }

    function test_count() {
        const page = openPage({});
        more(page).clicked();
        const count = spins(page)[0];
        count.forceActiveFocus();
        keyClick(Qt.Key_Up);
        compare(page.cfg_photoCount, 31);
    }

    function test_dailyHour() {
        const page = openPage({ cfg_viewMode: "daily", cfg_dailyResetHour: 5 });
        more(page).clicked();
        const hour = spins(page)[1];
        verify(hour.visible);
        compare(hour.displayText, "5 o’clock");

        hour.forceActiveFocus();
        keyClick(Qt.Key_Up);
        compare(page.cfg_dailyResetHour, 6);
    }

    function test_refresh_data() {
        return [
            { tag: "1 min", row: 0, seconds: 60 },
            { tag: "5 min", row: 1, seconds: 300 },
            { tag: "1 h", row: 2, seconds: 3600 },
            { tag: "1 day", row: 3, seconds: 86400 }
        ];
    }

    function test_refresh(data) {
        const page = openPage({});
        compare(refresh(page).currentIndex, 1);

        refresh(page).currentIndex = data.row;
        refresh(page).activated(data.row);
        compare(page.cfg_refreshInterval, data.seconds);

        const again = openPage({});
        again.cfg_refreshInterval = data.seconds + 7;
        compare(refresh(again).currentIndex, data.row);
        compare(again.cfg_refreshInterval, data.seconds + 7);
    }

    function test_commaInName_data() {
        return [
            { tag: "album", source: "album", cfg: "cfg_albumName" },
            { tag: "person", source: "people", cfg: "cfg_personName" },
        ];
    }

    function test_commaInName(data) {
        const page = connected(data.source);
        picker(page)._rows = ["Oslo, 2024", "Rome"].map(function(name, row) {
            return { entryId: "id" + row, entryName: name, count: -1, pictureId: "" };
        });

        tile(page, "Oslo, 2024").clicked();
        compare(summary(page), "Oslo, 2024");

        tile(page, "Rome").clicked();
        tile(page, "Oslo, 2024").clicked();
        compare(summary(page), "Rome");
        compare(page[data.cfg], ["Rome"]);
    }

    function test_counted_data() {
        return [
            { tag: "album", source: "album", one: "1 album", two: "2 albums selected" },
            { tag: "person", source: "people", one: "1 person", two: "2 people selected" },
        ];
    }

    // Entries without a name are counted.
    function test_counted(data) {
        const page = connected(data.source);
        picker(page)._rows = ["", "Rome"].map(function(name, row) {
            return { entryId: "id" + row, entryName: name, count: -1, pictureId: "" };
        });

        tile(page, "").clicked();
        compare(summary(page), data.one);

        tile(page, "Rome").clicked();
        compare(summary(page), data.two);
    }

    function store(key) {
        const got = { ok: null };
        createTemporaryObject(stores, test).save(server, key, function(ok) { got.ok = ok; });
        tryVerify(function() { return got.ok; });
    }

    function test_load_data() {
        return [
            { tag: "album", source: "album", rows: 2, first: "second", second: "2 photos",
              subtitle: "1 photo", pictured: 1 },
            // The fifth has no name, so it is not offered.
            { tag: "person", source: "people", rows: 4, first: "Person 1", subtitle: "", pictured: 0 },
        ];
    }

    // Loads by itself, with the pictures of what it shows; the key is in no address.
    function test_load(data) {
        const before = requests().length;
        const page = connected(data.source);

        compare(grid(page).count, data.rows);
        compare(tiles(page)[0].name, data.first);
        compare(tiles(page)[0].subtitle, data.subtitle);
        if (data.second) {
            compare(tiles(page)[1].subtitle, data.second);
        }
        tryVerify(function() { return tiles(page)[data.pictured]._uri.startsWith("data:image/"); });
        compare(asked(before, /key/).filter(function(p) { return !p.includes("api-keys"); }), []);
        compare(asked(before, data.source === "album" ? /people/ : /albums/), []);

        tiles(page)[0].clicked();
        compare(summary(page), data.first);
        verify(tiles(page)[0].isChosen);
    }

    // Each list once per opening, again after another connection.
    function test_loadsOnce() {
        const before = requests().length;
        const page = connected("album");
        page.cfg_contentSource = "people";
        tryVerify(function() { return picker(page)._isReady; });
        page.cfg_contentSource = "album";
        wait(100);
        compare(asked(before, /\/albums$/).length, 1);
        compare(asked(before, /\/people\?page=1$/).length, 1);

        page.cfg_keyRevision = 2;
        tryVerify(function() { return asked(before, /\/albums$/).length === 2; });
    }

    function test_noConnection_data() {
        return [
            { tag: "no address", source: "album", url: "", revision: 1 },
            { tag: "never connected", source: "people", url: server, revision: 0 },
            { tag: "nothing to choose", source: "recent", url: "", revision: 0 },
        ];
    }

    // Said on top of the page, whatever the source.
    function test_noConnection(data) {
        const before = requests().length;
        const page = openPage({ cfg_contentSource: data.source, cfg_serverUrl: data.url,
                                cfg_keyRevision: data.revision });
        wait(100);
        verify(says(page, notConnected));
        verify(!says(page, "Try again"));
        compare(asked(before, /albums|people/), []);
    }

    function test_connectedSaysNothing() {
        const page = openPage({ cfg_serverUrl: server, cfg_keyRevision: 1 });
        verify(!says(page, notConnected));
    }

    function test_empty_data() {
        return [
            { tag: "album", source: "album", says: "There are no albums here yet." },
            { tag: "people", source: "people",
              says: "People appear here once you have given them a name in Immich." },
        ];
    }

    function test_empty(data) {
        const page = connected(data.source);
        picker(page)._rows = [];
        verify(says(page, data.says));
    }

    // What was chosen and is gone stands in front and can be unchosen.
    function test_gone() {
        writes.target = null;
        const stored = { cfg_albumId: "shared,lost", cfg_albumName: ["Old name", "Rome"] };
        const page = connected("album", stored);
        tryVerify(function() { return grid(page).count === 3; });

        compare(tiles(page)[0].name, "Rome");
        compare(tiles(page)[0].subtitle, "No longer there");
        verify(tiles(page)[0].isChosen);
        // Loading writes nothing, not even a new name.
        compare(page.cfg_albumId, stored.cfg_albumId);
        compare(page.cfg_albumName, stored.cfg_albumName);

        tiles(page)[0].clicked();
        compare(page.cfg_albumId, "shared");
        compare(page.cfg_albumName, ["Old name"]);
        verify(!tiles(page)[0].isChosen);
    }

    function test_search() {
        change("albums=9");
        const page = connected("album", { cfg_albumId: "album-001", cfg_albumName: ["Album 001"] });
        const search = findAll(picker(page), function(i) { return i.placeholderText !== undefined; })[0];
        verify(search.visible);

        search.text = "ALBUM 00";
        tryCompare(grid(page), "count", 9);
        search.text = "m 004";
        tryCompare(grid(page), "count", 1);
        tiles(page)[0].clicked();
        compare(page.cfg_albumId, "album-001,album-004");

        search.text = "nothing like it";
        tryVerify(function() { return says(page, "Nothing found."); });
        search.text = "";
        tryCompare(grid(page), "count", 9);
        verify(tile(page, "Album 001").isChosen);
    }

    function test_noSearchForFew() {
        change("albums=8");
        const page = connected("album");
        verify(!findAll(picker(page), function(i) { return i.placeholderText !== undefined; })[0].visible);
    }

    function test_manyAlbums() {
        change("albums=300");
        const before = requests().length;
        const page = connected("album");
        compare(grid(page).count, 300);
        tryVerify(function() { return tiles(page)[0]._uri !== ""; });
        wait(500);

        const first = asked(before, /thumbnail/).length;
        verify(first > 0 && first <= 20, first);
        verify(grid(page).height < page.height);

        // Further down: only what is there now is asked for.
        grid(page).positionViewAtEnd();
        tryVerify(function() {
            const last = tile(page, "Album 299");
            return last !== undefined && last._uri !== "";
        });
        wait(300);
        verify(asked(before, /thumbnail/).length <= first * 2 + 4);
    }

    // A picture that does not come leaves the icon and says nothing.
    function test_noPicture() {
        const page = connected("album");
        picker(page)._rows = [{ entryId: "a", entryName: "a", count: 1, pictureId: "missing-a" }];
        wait(300);
        compare(tiles(page)[0]._uri, "");
        compare(tiles(page)[0].iconName, "folder-pictures");
    }

    function test_tileKeys() {
        change("albums=12");
        const page = connected("album");
        const columns = grid(page).columns;
        const first = tiles(page)[0];
        compare(first.Accessible.role, Accessible.CheckBox);
        compare(first.Accessible.name, "Album 000");
        compare(first.Accessible.description, "0 photos");

        first.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Space);
        verify(first.Accessible.checked);
        keyClick(Qt.Key_Right);
        verify(tile(page, "Album 001").activeFocus);
        keyClick(Qt.Key_Return);
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Enter);
        compare(page.cfg_albumName, ["Album 000", "Album 001", "Album 00" + (1 + columns)]);

        // Tab leaves the grid, Shift+Tab comes back to the same tile.
        const last = tile(page, "Album 00" + (1 + columns));
        keyClick(Qt.Key_Tab);
        verify(!tiles(page).some(function(t) { return t.activeFocus; }));
        keyClick(Qt.Key_Backtab, Qt.ShiftModifier);
        verify(last.activeFocus);
        keyClick(Qt.Key_Backtab, Qt.ShiftModifier);
        verify(!tiles(page).some(function(t) { return t.activeFocus; }));
    }

    function names(page) {
        return tiles(page).map(function(t) { return t.name; });
    }

    function test_albumsOfOthers_data() {
        return [{ tag: "v2" }, { tag: "v3" }, { tag: "v4" }];
    }

    // Each album once, also one shared with me.
    function test_albumsOfOthers(data) {
        const url = server.replace("v4", data.tag);
        const got = { ok: null };
        createTemporaryObject(stores, test).save(url, "key", function(ok) { got.ok = ok; });
        tryVerify(function() { return got.ok; });
        change("theirs=1");

        const page = openPage({ cfg_contentSource: "album", cfg_serverUrl: url, cfg_keyRevision: 1 });
        tryVerify(function() { return picker(page)._isReady; });
        compare(names(page), ["second", "shared", "theirs"]);
    }

    // Up to v2 the list takes two requests; without one it is not complete.
    function test_sharedListFails() {
        const url = server.replace("v4", "v2");
        const got = { ok: null };
        createTemporaryObject(stores, test).save(url, "key", function(ok) { got.ok = ok; });
        tryVerify(function() { return got.ok; });
        change("fail=503&only=shared%3Dtrue");

        const page = openPage({ cfg_contentSource: "album", cfg_serverUrl: url, cfg_keyRevision: 1 });
        tryVerify(function() { return errors(page, "has a problem") === 1; });
        compare(picker(page)._rows, []);
    }

    // Sorted as the system's language sorts; choosing moves nothing.
    function test_sortedByName() {
        const page = connected("album");
        picker(page).fetch = function(url, callback) {
            callback(null, ["Rome", "öl", "berlin", "Zoo"].map(function(name) {
                return { id: name, albumName: name };
            }));
        };
        page.cfg_keyRevision = 2;
        tryCompare(grid(page), "count", 4);
        // Whatever language the tests run in
        const sorted = ["Rome", "öl", "berlin", "Zoo"].sort(function(a, b) { return a.localeCompare(b); });
        compare(names(page), sorted);

        tile(page, "Rome").clicked();
        compare(names(page), sorted);
    }

    function test_loadFails_data() {
        return [
            { tag: "no key", key: "", isLocked: false, says: "Connect to your photo server" },
            { tag: "locked", key: "key", isLocked: true, says: "wallet with the API key is locked" },
            { tag: "wrong key", key: "typo", isLocked: false, says: "does not accept the API key" },
        ];
    }

    function errors(page, text) {
        return findAll(page, function(i) {
            return i instanceof QQC2.Label && i.visible && i.text.includes(text);
        }).length;
    }

    function test_loadFails(data) {
        if (data.key !== "") {
            store(data.key);
        }
        DBus.SessionBus.isLocked = data.isLocked;

        const page = openPage({ cfg_contentSource: "album", cfg_serverUrl: server, cfg_keyRevision: 1 });
        tryVerify(function() { return errors(page, data.says) === 1; });
        verify(says(page, "Try again"));
    }

    // Each list has its own error, and "Try again" loads it anew.
    function test_retry() {
        store("key");
        change("fail=503&only=albums&once=1");
        const page = openPage({ cfg_contentSource: "album", cfg_serverUrl: server, cfg_keyRevision: 1 });
        tryVerify(function() { return errors(page, "has a problem") === 1; });

        page.cfg_contentSource = "people";
        tryVerify(function() { return picker(page)._isReady; });
        compare(errors(page, "has a problem"), 0);

        page.cfg_contentSource = "album";
        compare(errors(page, "has a problem"), 1);
        findAll(page, function(i) { return i.visible && i.text === "Try again"; })[0].clicked();
        tryVerify(function() { return picker(page)._isReady; });
        compare(errors(page, "has a problem"), 0);
    }

    // Answers that come too late are dropped.
    function test_lateAnswer() {
        const page = openPage({ cfg_contentSource: "album" });
        const list = picker(page);
        const answers = [];
        list.fetch = function(url, callback) { answers.push(callback); };
        page.cfg_serverUrl = server;
        page.cfg_keyRevision = 1;
        tryCompare(answers, "length", 1);
        page.cfg_serverUrl = server + "0";
        tryCompare(answers, "length", 2);

        answers[0](null, [{ id: "old", albumName: "old" }]);
        verify(!list._isReady);
        answers[1](null, [{ id: "new", albumName: "new" }]);
        answers[0]({ kind: Errors.ErrorKind.SERVER }, null);
        verify(list._isReady);
        compare(grid(page).count, 1);
    }

    function test_closedWhileLoading() {
        store("key");
        change("albums=20");
        const page = openPage({ cfg_contentSource: "album", cfg_serverUrl: server, cfg_keyRevision: 1 });
        tryVerify(function() { return picker(page)._isReady; });
        failOnWarning(/TypeError|ReferenceError/);
        page.destroy();
        wait(300);
    }
}
