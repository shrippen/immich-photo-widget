import QtQuick
import QtTest
import "../../contents/ui"
import "../../contents/ui/ErrorKinds.js" as Errors
import "../../contents/ui/ImmichApi.js" as API

// A pause can always be ended and there is always a way on, whatever happens to the list: in every
// mix of pause, the shown photo still listed or not, how many others are left and how it came to
// that. Once from the widget, once from the large view.
TestCase {
    id: test
    name: "Pause"
    when: windowShown
    width: 500
    height: 400
    visible: true

    Component {
        id: configs
        QtObject {
            property var hiddenPhotos: []
            property bool showDateAndPlace: false
            property bool showPeople: false
        }
    }
    Component {
        id: feeds
        FakeFeed {}
    }
    Component { id: slideshows; SlideshowView { width: 100; height: 80; intervalSeconds: 3600 } }
    Component { id: actionSets; PhotoActions {} }
    Component { id: widgets; PhotoControls { width: 400; height: 300 } }
    Component { id: larges; LargePhoto { width: 500; height: 400; idleTime: 60000 } }
    Component {
        id: states
        QtObject {
            property var feed
            property string error: ""
            property int status: WidgetState.Status.READY
        }
    }

    function i18n(text) {
        const args = Array.from(arguments).slice(1);
        return (text).replace(/%(\d)/g, function(all, n) { return args[n - 1]; });
    }

    function i18np(one, many, count) {
        return (count === 1 ? one : many).replace("%1", count);
    }

    property var made: []

    function make(component, properties) {
        const object = createTemporaryObject(component, test, properties);
        made.unshift(object);
        return object;
    }

    // Views go first: what they look at must still be there.
    function cleanup() {
        made.forEach(function(object) {
            if (object) {
                object.destroy();
            }
        });
        made = [];
        wait(0);
        change("");
    }

    // As tryVerify, which looks every 50 ms only: too slow for tables this long.
    function until(isDone, message) {
        const end = Date.now() + 5000;
        while (!isDone() && Date.now() < end) {
            wait(1);
        }
        verify(isDone(), message);
    }

    function photos(ids) {
        return ids.map(function(id) { return { id: id }; });
    }

    function isListed(s, id) {
        return s.feed.photos.some(function(p) { return p.id === id; });
    }

    function hasOthers(s) {
        return s.feed.photos.some(function(p) { return p.id !== s.view.shownId; });
    }

    function start(where) {
        const settings = make(configs);
        const feed = make(feeds);
        let all = photos(["a", "b", "c"]);
        const list = function(ids) {
            all = photos(ids);
            feed.photos = Qt.binding(function() {
                return all.filter(function(p) { return !settings.hiddenPhotos.includes(p.id); });
            });
        };
        // As in PhotoFeed, "hidden" is there before the list without them.
        feed.hidden = Qt.binding(function() { return settings.hiddenPhotos; });
        list(["a", "b", "c"]);

        const view = make(slideshows, { feed: feed });
        const actions = make(actionSets, { feed: feed, settings: settings, view: view });
        until(function() { return view.shownId === "a"; });
        const seen = where === "widget" ? make(widgets, { actions: actions })
            : make(larges, { actions: actions, feed: feed, widgetState: make(states, { feed: feed }) });
        return { feed: feed, view: view, settings: settings, actions: actions, seen: seen, list: list };
    }

    function press(s, name) {
        const button = findChild(s.seen, name);
        mouseMove(s.seen, s.seen.width / 2, s.seen.height / 2);
        until(function() { return button.visible && button.width > 0; }, name + " is missing");
        wait(20);
        mouseClick(button);
    }

    // The list that remains, e.g. without "a" and with one other: ["b"]
    function remaining(data) {
        const ids = (data.isListed ? ["a"] : []).concat(["b", "c"].slice(0, data.others));
        return data.order === "random" ? ids.reverse() : ids;
    }

    function removed(ids) {
        return ["a", "b", "c"].filter(function(id) { return !ids.includes(id); });
    }

    function apply(s, data) {
        const ids = remaining(data);
        switch (data.way) {
        case "refresh":
            s.list(ids);
            break;
        case "hide":
            s.settings.hiddenPhotos = removed(ids);
            break;
        case "undo":
            s.actions.hide();
            until(function() { return s.view.shownId === "b"; });
            // Meanwhile the server changed the list.
            s.list(ids);
            s.actions.undo();
            break;
        case "source":
            s.list([]);
            s.list(ids);
            break;
        }
    }

    // Until no photo is on its way.
    function settle(s) {
        wait(30);
        if (s.feed.photos.length > 0) {
            until(function() { return s.view.shownId !== ""; });
            wait(30);
        }
    }

    function goOn(s, data) {
        if (s.view.paused) {
            press(s, "pause");
        }
        compare(s.view.paused, false);
        const before = s.view.shownId;
        press(s, "next");
        until(function() { return s.view.shownId !== before && isListed(s, s.view.shownId); }, "stuck on " + before);
    }

    // Every row with every value of one more column.
    function crossed(rows, column, values) {
        return [].concat.apply([], rows.map(function(row) {
            return values.map(function(value) {
                const next = Object.assign({}, row);
                next[column] = value;
                next.tag = (row.tag ? row.tag + ", " : "") + column + " " + (value.name || value);
                return next;
            });
        }));
    }

    function test_everyWay_data() {
        let rows = [{ tag: "" }];
        rows = crossed(rows, "where", ["widget", "large"]);
        rows = crossed(rows, "way", ["refresh", "hide", "undo", "source"]);
        rows = crossed(rows, "order", ["in order", "random"]);
        rows = crossed(rows, "isPaused", [true, false]);
        rows = crossed(rows, "isListed", [true, false]);
        return crossed(rows, "others", [0, 1, 2]);
    }

    function test_everyWay(data) {
        const s = start(data.where);
        if (data.isPaused) {
            press(s, "pause");
            compare(s.view.paused, true);
        }
        apply(s, data);
        settle(s);

        // A pause keeps a photo that left the list by itself.
        if (data.isPaused && !data.isListed && data.others > 0 && data.way === "refresh") {
            compare(s.view.shownId, "a");
        }
        const isShown = s.view.shownId !== "";
        compare(s.actions.canBrowse, isShown && hasOthers(s));
        if (s.actions.canBrowse) {
            goOn(s, data);
            return;
        }

        // Nothing to go to; with new photos the way is open again.
        s.settings.hiddenPhotos = [];
        s.list((isShown ? [s.view.shownId] : []).concat(["d", "e"]));
        settle(s);
        compare(s.actions.canBrowse, true);
        goOn(s, data);
    }

    // ---- With the real list: does the photo on screen stay? ----

    Component { id: realFeeds; PhotoFeed {} }
    Component {
        id: realStates
        QtObject {
            property var feed
            property string error: feed.error || feed.photoError
            property int status: WidgetState.Status.READY
        }
    }

    // What the server does to "own", and whether it may still be shown then.
    readonly property var fates: [
        { name: "archived", param: "archived", isGone: true, kind: "album" },
        { name: "locked", param: "locked", isGone: true, kind: "album" },
        { name: "in the trash", param: "trashed", isGone: true, kind: "album" },
        { name: "deleted", param: "deleted", isGone: true, kind: "album" },
        // The key lacks the right to read the record: that says nothing about the photo.
        { name: "forbidden", param: "forbidden", more: "removed", isGone: false, kind: "album" },
        { name: "out of the album", param: "removed", isGone: false, kind: "album" },
        { name: "no longer among the newest", param: "removed", isGone: false, kind: "recent" }
    ]

    // "own" on screen in a list with so many others. A list that does not reload is a shuffled
    // one in the middle: it waits for its end.
    function connected(data) {
        const all = data.fate.kind === "album" ? ["daughters", "late"] : ["other-album", "late"];
        const unwanted = all.slice(data.others);
        const kept = "added=1&removed=" + unwanted.join();
        change(kept);

        const settings = make(configs);
        const feed = make(realFeeds, {
            serverUrl: "http://127.0.0.1:18283/" + data.version, apiKey: "key",
            kind: data.fate.kind, ids: data.fate.kind === "album" ? ["shared"] : [],
            useAll: data.reloads === false, shuffle: data.reloads === false
        });
        feed.hidden = Qt.binding(function() { return settings.hiddenPhotos; });
        until(function() { return feed.photos.length === 1 + data.others; });
        const view = make(slideshows, { feed: feed });
        const actions = make(actionSets, { feed: feed, settings: settings, view: view });
        until(function() { return view.shownId !== ""; });
        if (view.shownId !== "own") {
            view.showPhoto("own");
        }
        until(function() { return view.shownId === "own"; });
        // A jump to the end asks for more; a refresh during that would be passed over.
        until(function() { return !feed.loading; });
        const state = make(realStates, { feed: feed });
        const seen = data.where === "widget" ? make(widgets, { actions: actions })
            : make(larges, { actions: actions, feed: feed, widgetState: state });
        return { feed: feed, view: view, actions: actions, state: state, seen: seen,
                 unwanted: unwanted };
    }

    function changeOwn(s, fate) {
        const removed = s.unwanted.concat(fate.param === "removed" || fate.more ? ["own"] : []);
        const other = fate.param === "removed" ? "" : "&" + fate.param + "=own";
        change("added=1&removed=" + removed.join() + other);
    }

    function has(feed, id) {
        return feed.photos.some(function(p) { return p.id === id; });
    }

    function test_fate_data() {
        let rows = [{ tag: "" }];
        rows = crossed(rows, "fate", fates);
        rows = crossed(rows, "version", ["v2", "v3", "v4"]);
        rows = crossed(rows, "where", ["widget", "large"]);
        rows = crossed(rows, "others", [0, 1, 2]);
        rows = crossed(rows, "reloads", [true, false]);
        rows = crossed(rows, "isPaused", [true, false]);
        // A running slideshow with other photos leaves at its next turn anyway.
        return rows.filter(function(r) { return r.isPaused || r.others === 0; });
    }

    function test_fate(data) {
        const s = connected(data);
        if (data.isPaused) {
            s.actions.togglePause();
        }
        changeOwn(s, data.fate);
        s.feed.refresh();

        // Nothing left at all: the list says so, whatever became of the photo.
        const isEmptied = data.others === 0 && (data.fate.isGone || data.reloads);
        if (isEmptied) {
            until(function() { return s.view.shownId === ""; });
            until(function() { return s.feed.error === Errors.ErrorKind.EMPTY; });
            return;
        }
        if (!data.fate.isGone) {
            // Long enough for the answer about the photo.
            wait(150);
            compare(s.view.shownId, "own");
            compare(s.view.paused, data.isPaused);
            return;
        }
        until(function() { return s.view.shownId !== "own" && s.view.shownId !== ""; });
        until(function() { return !has(s.feed, "own"); });
        compare(s.view.paused, data.isPaused);
    }

    // No answer about the photo: it stays, and the next refresh asks again.
    function test_fateUnknown() {
        const data = { fate: fates[0], version: "v4", where: "widget", others: 1, reloads: true };
        const s = connected(data);
        s.actions.togglePause();

        change("archived=own&fail=503&only=own");
        s.feed.refresh();
        until(function() { return !has(s.feed, "own"); });
        wait(200);
        compare(s.view.shownId, "own");

        change("archived=own");
        s.feed.refresh();
        until(function() { return s.view.shownId === "daughters"; });
        compare(s.view.paused, true);
    }

    // The answer about a photo the user has left changes nothing.
    function test_fateLate() {
        const data = { fate: fates[0], version: "v4", where: "widget", others: 2, reloads: false };
        const s = connected(data);
        s.actions.togglePause();
        // Not the last one: that would ask for a new list.
        const next = s.feed.photos.slice(0, -1).find(function(p) { return p.id !== "own"; }).id;

        change("added=1&archived=own&slow_record=1");
        s.feed.refresh();
        s.actions.show(next);
        until(function() { return s.view.shownId === next; });
        wait(500);
        compare(s.view.shownId, next);
        verify(has(s.feed, "own"));
    }

    // How often the record of this photo was asked for.
    function asked(id) {
        const got = { count: -1 };
        API._json("http://127.0.0.1:18283/v4", "", "requests", null, function(err, paths) {
            got.count = paths.filter(function(path) { return path === "/v4/api/assets/" + id; }).length;
        });
        until(function() { return got.count >= 0; });
        return got.count;
    }

    // Without asset.read every record is refused: nothing leaves, and each refresh asks once.
    function test_noRightToRead_data() {
        let rows = [{ tag: "" }];
        rows = crossed(rows, "where", ["widget", "large"]);
        rows = crossed(rows, "reloads", [true, false]);
        rows = crossed(rows, "others", [0, 2]);
        rows = crossed(rows, "isPaused", [true, false]);
        rows = crossed(rows, "isListed", [true, false]);
        // A running slideshow asks only where it has no other photo; only a new list drops one.
        return rows.filter(function(r) {
            return (r.isPaused || r.others === 0) && (r.isListed || r.reloads && r.isPaused && r.others > 0);
        });
    }

    function test_noRightToRead(data) {
        const s = connected({ fate: fates[0], version: "v4", where: data.where, others: data.others,
                              reloads: data.reloads });
        if (data.isPaused) {
            s.actions.togglePause();
        }
        const removed = s.unwanted.concat(data.isListed ? [] : ["own"]);
        const shown = ["own", "daughters", "late"];
        change("added=1&removed=" + removed.join() + "&forbidden=" + shown.join());
        const ids = s.feed.photos.map(function(p) { return p.id; });

        const before = asked("own");
        for (let turn = 1; turn <= 3; turn++) {
            s.feed.refresh();
            until(function() { return !s.feed.loading; });
            // Long enough for the answers, and for a question too many.
            wait(100);
            compare(asked("own"), before + turn);
        }
        compare(s.view.shownId, "own");
        compare(s.view.paused, data.isPaused);
        // The tiles of the large view stay, too.
        const kept = data.isListed ? ids : ids.filter(function(id) { return id !== "own"; });
        compare(s.feed.photos.map(function(p) { return p.id; }).sort(), kept.sort());
    }

    // The tile of an archived photo leaves the strip, too.
    function test_fateOfTile() {
        const data = { fate: fates[0], version: "v4", where: "large", others: 2, reloads: false };
        const s = connected(data);
        s.actions.togglePause();

        change("added=1&archived=late");
        s.feed.refresh();
        until(function() { return !has(s.feed, "late"); });
        compare(s.view.shownId, "own");
    }

    // Answers about photos come when the test says so.
    Component {
        id: heldFeeds
        FakeFeed {
            property var held: []

            function checkPhoto(id, callback) {
                held.push({ id: id, answer: callback });
            }
        }
    }

    // The strip asks about a tile, and by the answer its photo is the one on screen.
    function test_goneTileShown_data() {
        return [{ tag: "paused", isPaused: true }, { tag: "running", isPaused: false }];
    }

    function test_goneTileShown(data) {
        const settings = make(configs);
        const feed = make(heldFeeds);
        feed.photos = photos(["a", "b", "c", "d"]);
        const view = make(slideshows, { feed: feed });
        const actions = make(actionSets, { feed: feed, settings: settings, view: view });
        until(function() { return view.shownId === "a"; });
        make(larges, { actions: actions, feed: feed, widgetState: make(states, { feed: feed }) });
        if (data.isPaused) {
            actions.togglePause();
        }

        feed.refreshed();
        const asked = feed.held.find(function(q) { return q.id === "b"; });
        verify(asked !== undefined);
        view.showPhoto("b");
        until(function() { return view.shownId === "b"; });
        asked.answer({ kind: Errors.ErrorKind.GONE });

        // The one that followed it, not the start of the list.
        until(function() { return view.shownId === "c"; });
        verify(!isListed({ feed: feed }, "b"));
        compare(view.paused, data.isPaused);
    }

    // The last photo was gone and is back, e.g. restored from the trash: a photo like any other.
    function test_goneAndBack() {
        const settings = make(configs);
        const feed = make(feeds);
        feed.photos = photos(["a"]);
        const view = make(slideshows, { feed: feed });
        until(function() { return view.shownId === "a"; });

        feed.drop("a");
        compare(view.shownId, "");
        feed.photos = photos(["a", "b"]);
        until(function() { return view.shownId === "a"; });
        feed.photos = photos(["a", "b", "c"]);
        wait(50);
        compare(view.shownId, "a");
    }

    // The strip's answer, or a tile gone, while that very photo is on its way to the screen.
    function test_goneWhileLoading_data() {
        return [{ tag: "paused", isPaused: true }, { tag: "running", isPaused: false }];
    }

    function test_goneWhileLoading(data) {
        const feed = make(feeds);
        feed.photos = photos(["a", "b", "c", "d"]);
        const view = make(slideshows, { feed: feed, paused: data.isPaused });
        until(function() { return view.shownId === "a"; });

        view.showPhoto("c");
        feed.drop("c");
        until(function() { return view.shownId !== "a"; });
        wait(50);
        // The one that followed it, as for a shown one.
        compare(view.shownId, "d");
    }

    function test_goneBehindTheUser() {
        const feed = make(feeds);
        feed.photos = photos(["a", "b", "c", "d"]);
        const view = make(slideshows, { feed: feed });
        until(function() { return view.shownId === "a"; });

        view.showPhoto("b");
        view.showPhoto("d");
        feed.drop("b");
        until(function() { return view.shownId !== "a"; });
        wait(50);
        compare(view.shownId, "d");
    }

    // Pictures come when the test says so.
    Component {
        id: slowFeeds
        FakeFeed {
            property var held: ({})

            function loadPhoto(id, callback) {
                held[id] = callback;
            }
        }
    }

    // Gone when its picture is there already, but not yet read: it must not pass for the next.
    function test_goneWhileRead() {
        // PNG: Qt reads it without another package.
        const picture = "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAQAAAAECAAAAACMmsGiAAAAC0lEQVR42mNgwAQAABQAAe5aaQkAAAAASUVORK5CYII=";
        const feed = make(slowFeeds);
        feed.photos = photos(["a", "b", "c"]);
        const view = make(slideshows, { feed: feed });
        feed.held.a(null, picture);
        until(function() { return view.shownId === "a"; });
        // The fade of the first photo ends.
        wait(1000);

        view.showPhoto("b");
        feed.held.b(null, picture);
        feed.drop("b");
        wait(100);
        compare(view.shownId, "a");
        feed.held.c(null, picture);
        until(function() { return view.shownId === "c"; });
    }

    function change(query) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", "http://127.0.0.1:18283/v4/api/change?" + query, false);
        xhr.send();
    }
}
