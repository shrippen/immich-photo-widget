import QtQuick
import QtQuick.Controls as QQC2
import QtTest
import org.kde.plasma.workspace.dbus as DBus
import "../../contents/ui"

// Base of the tests of the Photos page: opens it and finds its tiles.
TestCase {
    id: test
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

    function i18n(text) {
        const args = Array.from(arguments).slice(1);
        return (text).replace(/%(\d)/g, function(all, n) { return args[n - 1]; });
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

    function says(page, text) {
        return findAll(page, function(i) { return i.visible && i.text === text; }).length > 0;
    }

    function store(key, url = server) {
        const got = { ok: null };
        createTemporaryObject(stores, test).save(url, key, function(ok) { got.ok = ok; });
        tryVerify(function() { return got.ok; });
    }
}
