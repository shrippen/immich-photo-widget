import QtQuick
import QtQuick.Controls as QQC2
import QtTest
import org.kde.plasma.workspace.dbus as DBus
import "../../contents/ui"
import "../../contents/ui/ErrorKinds.js" as Errors
import "../../contents/ui/PhotoSource.js" as Source

TestCase {
    id: test
    name: "ConfigDisplay"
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
        request.open("GET", "http://127.0.0.1:18283/v4/api/source?file=configDisplay.qml");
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

    // The view list, then the source list.
    function combo(page, which) {
        return findAll(page, function(i) { return i instanceof QQC2.ComboBox; })[which];
    }

    // As a click on the row.
    function choose(list, name) {
        list.currentIndex = list.find(name);
        verify(list.currentIndex >= 0, name);
        list.activated(list.currentIndex);
    }

    // The empty-choice text of each picker on screen.
    function pickers(page) {
        return findAll(page, function(i) { return i.noneText !== undefined; }).filter(function(p) {
            return p.visible;
        }).map(function(p) { return p.noneText; }).join();
    }

    function test_source_data() {
        return [
            { tag: "recent", name: "Recent", pickers: "" },
            { tag: "favorites", name: "Favorites", pickers: "" },
            { tag: "random", name: "Random", pickers: "" },
            { tag: "album", name: "Album", pickers: "No albums selected" },
            { tag: "people", name: "People", pickers: "No people selected" }
        ];
    }

    function test_source(data) {
        const page = openPage({ cfg_contentSource: "none yet" });
        choose(combo(page, 1), data.name);
        compare(page.cfg_contentSource, data.tag);
        compare(pickers(page), data.pickers);

        // The stored value comes back as the same row.
        const again = openPage({ cfg_contentSource: data.tag });
        compare(combo(again, 1).currentText, data.name);
    }

    // A new row in the table needs a name here, and a new id a row.
    function test_everySource() {
        compare(Source.SOURCES.map(function(s) { return s.kind; }).sort(),
                Object.values(Source.Kind).sort());

        const page = openPage({ cfg_contentSource: "none yet" });
        const list = combo(page, 1);
        compare(list.count, Source.SOURCES.length);

        const names = new Set();
        Source.SOURCES.forEach(function(source, row) {
            verify(list.textAt(row) !== "", source.kind);
            names.add(list.textAt(row));
            list.currentIndex = row;
            list.activated(row);
            compare(page.cfg_contentSource, source.kind);
        });
        compare(names.size, Source.SOURCES.length);
    }

    function test_view_data() {
        return [
            { tag: "slideshow", name: "Slideshow", other: "daily" },
            { tag: "daily", name: "Daily Photo", other: "slideshow" }
        ];
    }

    function test_view(data) {
        const page = openPage({ cfg_viewMode: data.other });
        choose(combo(page, 0), data.name);
        compare(page.cfg_viewMode, data.tag);

        const again = openPage({ cfg_viewMode: data.other });
        again.cfg_viewMode = data.tag;
        compare(combo(again, 0).currentText, data.name);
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
