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

    Component { id: stores; KeyStore {} }

    function init() {
        DBus.SessionBus.reset();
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
        if (item instanceof ListView) {
            return found;
        }
        for (const child of item.children) {
            findAll(child, accepts, found);
        }
        return found;
    }

    // What the line above the list says is chosen.
    function summary(page) {
        return findAll(page, function(i) {
            return i instanceof QQC2.Label && i.visible && i.elide === Text.ElideRight;
        })[0].text;
    }

    // Puts rows into the visible list, as "Load" does, and returns the way to click one.
    function fill(page, which, names) {
        const list = findAll(page, function(i) { return i instanceof ListView; })[which];
        names.forEach(function(name, row) {
            list.model.append({ entryId: "id" + row, entryName: name });
        });
        tryCompare(list, "count", names.length);

        return function(name) {
            list.forceLayout();
            list.itemAtIndex(names.indexOf(name)).clicked();
        };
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
            { tag: "album", source: "album", list: 0, cfg: "cfg_albumName" },
            { tag: "person", source: "people", list: 1, cfg: "cfg_personName" },
        ];
    }

    function test_commaInName(data) {
        const page = openPage({ cfg_contentSource: data.source });
        const click = fill(page, data.list, ["Oslo, 2024", "Rome"]);

        click("Oslo, 2024");
        compare(summary(page), "Oslo, 2024");

        click("Rome");
        click("Oslo, 2024");
        compare(summary(page), "Rome");
        compare(page[data.cfg], ["Rome"]);
    }

    function test_counted_data() {
        return [
            { tag: "album", source: "album", list: 0, one: "1 album", two: "2 albums selected" },
            { tag: "person", source: "people", list: 1, one: "1 person", two: "2 people selected" },
        ];
    }

    // Entries without a name are counted.
    function test_counted(data) {
        const page = openPage({ cfg_contentSource: data.source });
        const click = fill(page, data.list, ["", "Rome"]);

        click("");
        compare(summary(page), data.one);

        click("Rome");
        compare(summary(page), data.two);
    }

    function store(key) {
        const got = { ok: null };
        createTemporaryObject(stores, test).save(server, key, function(ok) { got.ok = ok; });
        tryVerify(function() { return got.ok; });
    }

    function test_load_data() {
        return [
            { tag: "album", source: "album", list: 0, rows: 2, summary: "shared" },
            // The fifth has no name, so it is not offered.
            { tag: "person", source: "people", list: 1, rows: 4, summary: "Person 1" },
        ];
    }

    function test_load(data) {
        store("key");

        const page = openPage({ cfg_contentSource: data.source, cfg_serverUrl: server });
        findAll(page, function(i) { return i.visible && i.text === "Load"; })[0].clicked();

        const list = findAll(page, function(i) { return i instanceof ListView; })[data.list];
        tryCompare(list, "count", data.rows);
        list.forceLayout();
        list.itemAtIndex(0).clicked();
        compare(summary(page), data.summary);
    }

    function lists(page) {
        return findAll(page, function(i) { return i instanceof ListView; });
    }

    function test_loadTwice() {
        store("key");
        const page = openPage({ cfg_contentSource: "album", cfg_serverUrl: server });
        const load = findAll(page, function(i) { return i.visible && i.text === "Load"; })[0];
        load.clicked();
        load.clicked();

        // Long enough for both answers.
        wait(500);
        compare(lists(page)[0].count, 2);
    }

    // Asks for a list and keeps the answer for later: fetch(url, callback).
    function ask(page, which) {
        const asked = {};
        const model = lists(page)[which].model;
        page._loadList(function(url, callback) { asked.answer = callback; }, model, function(name) {
            model.append({ entryId: name, entryName: name });
        });
        asked.model = model;
        return asked;
    }

    function test_lateAnswer() {
        const page = openPage({ cfg_serverUrl: server });
        const first = ask(page, 0);
        const second = ask(page, 0);

        second.answer(null, ["new"]);
        first.answer(null, ["old"]);
        compare(second.model.count, 1);

        first.answer({ kind: Errors.ErrorKind.SERVER }, null);
        compare(page._loadError, Errors.ErrorKind.NONE);
    }

    function test_answerOfOldAddress() {
        const page = openPage({ cfg_serverUrl: server });
        const old = ask(page, 0);
        page.cfg_serverUrl = server + "0";

        old.answer(null, ["old"]);
        compare(old.model.count, 0);
        old.answer({ kind: Errors.ErrorKind.SERVER }, null);
        compare(page._loadError, Errors.ErrorKind.NONE);
    }

    // One list does not cancel the other.
    function test_bothLists() {
        const page = openPage({ cfg_serverUrl: server });
        const albums = ask(page, 0);
        const people = ask(page, 1);

        albums.answer(null, ["album"]);
        people.answer(null, ["person"]);
        compare(albums.model.count, 1);
        compare(people.model.count, 1);
    }

    function test_loadFails_data() {
        return [
            { tag: "no key", key: "", isLocked: false, says: "Connect to your photo server" },
            { tag: "locked", key: "key", isLocked: true, says: "wallet with the API key is locked" },
            { tag: "wrong key", key: "typo", isLocked: false, says: "does not accept the API key" },
        ];
    }

    function test_loadFails(data) {
        if (data.key !== "") {
            store(data.key);
        }
        DBus.SessionBus.isLocked = data.isLocked;

        const page = openPage({ cfg_contentSource: "album", cfg_serverUrl: server });
        findAll(page, function(i) { return i.visible && i.text === "Load"; })[0].clicked();
        tryVerify(function() {
            return findAll(page, function(i) {
                return i instanceof QQC2.Label && i.visible && i.text.includes(data.says);
            }).length === 1;
        });
    }
}
