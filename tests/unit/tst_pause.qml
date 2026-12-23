import QtQuick
import QtTest
import "../../contents/ui"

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
        return text;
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
        tryCompare(view, "shownId", "a");
        const seen = where === "widget" ? make(widgets, { actions: actions })
            : make(larges, { actions: actions, feed: feed, widgetState: make(states, { feed: feed }) });
        return { feed: feed, view: view, settings: settings, actions: actions, seen: seen, list: list };
    }

    function press(s, name) {
        const button = findChild(s.seen, name);
        mouseMove(s.seen, s.seen.width / 2, s.seen.height / 2);
        tryVerify(function() { return button.visible && button.width > 0; }, 5000, name + " is missing");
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
            tryCompare(s.view, "shownId", "b");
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
            tryVerify(function() { return s.view.shownId !== ""; });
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
        tryVerify(function() { return s.view.shownId !== before && isListed(s, s.view.shownId); },
                  5000, "stuck on " + before);
    }

    // Every row with every value of one more column.
    function crossed(rows, column, values) {
        return [].concat.apply([], rows.map(function(row) {
            return values.map(function(value) {
                const next = Object.assign({}, row);
                next[column] = value;
                next.tag = (row.tag ? row.tag + ", " : "") + column + " " + value;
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

    // The same with the real list: the shown photo is archived, one other stays.
    Component { id: realFeeds; PhotoFeed {} }

    function test_archivedInPause_data() {
        return [{ tag: "in order", shuffle: false }, { tag: "random", shuffle: true }];
    }

    function test_archivedInPause(data) {
        const server = "http://127.0.0.1:18283/v4";
        const feed = make(realFeeds, { serverUrl: server, apiKey: "key", kind: "album",
                                       ids: ["shared"], shuffle: data.shuffle,
                                       // Else a shuffled list waits for its end to change.
                                       keepsPlace: false });
        const settings = make(configs);
        const view = make(slideshows, { feed: feed });
        const actions = make(actionSets, { feed: feed, settings: settings, view: view });
        tryVerify(function() { return view.shownId !== "" && feed.photos.length === 2; });
        const shown = view.shownId;
        actions.togglePause();

        change("archived=" + shown);
        feed.refresh();
        tryVerify(function() { return feed.photos.length === 1; });
        compare(view.shownId, shown);
        compare(actions.canBrowse, true);
        compare(actions.paused, true);
        actions.togglePause();
        actions.next();
        tryVerify(function() { return view.shownId !== shown; });
    }

    function change(query) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", "http://127.0.0.1:18283/v4/api/change?" + query, false);
        xhr.send();
    }
}
