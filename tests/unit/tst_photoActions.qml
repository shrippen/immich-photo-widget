import QtQuick
import QtTest
import "../../contents/ui"
import "../../contents/ui/ErrorKinds.js" as Errors
import "../../contents/ui/ImmichApi.js" as API

// Pause, the bar, the menu and favorites.
TestCase {
    id: test
    name: "PhotoActions"
    when: windowShown
    width: 300
    height: 200
    visible: true

    readonly property string run: String(Date.now())

    // As Plasmoid.configuration.
    Component {
        id: configs
        QtObject {}
    }
    Component { id: feeds; PhotoFeed {} }
    Component { id: fakeFeeds; FakeFeed {} }
    Component { id: slideshows; SlideshowView { anchors.fill: parent; intervalSeconds: 3600 } }
    Component { id: dailies; DailyPhotoView { anchors.fill: parent } }
    Component { id: actionSets; PhotoActions {} }
    Component { id: menus; PhotoMenu {} }
    Component { id: overlays; PhotoControls { anchors.fill: parent } }
    Component { id: spies; SignalSpy {} }

    function i18n(text, value) {
        return text.replace("%1", value);
    }

    // Goes first: what it looks at must still be there.
    property Item overlay: null

    function cleanup() {
        if (overlay) {
            overlay.destroy();
            wait(0);
        }
        change("");
    }

    function change(query) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", "http://127.0.0.1:18283/v4/api/change?" + query, false);
        xhr.send();
    }

    // A widget with a slideshow over these photos.
    function start(ids) {
        const feed = createTemporaryObject(fakeFeeds, test);
        feed.list(ids);
        const view = createTemporaryObject(slideshows, test, { feed: feed });
        return { feed: feed, view: view };
    }

    // The same with the real feed against the fake server.
    function connectTo(version, extra, viewType) {
        const settings = createTemporaryObject(configs, test);
        const feed = createTemporaryObject(feeds, test, Object.assign({
            serverUrl: "http://127.0.0.1:18283/" + version, apiKey: "key"
        }, extra || {}));
        const view = createTemporaryObject(viewType || slideshows, test, viewType === dailies
            ? { feed: feed, widgetId: run + version + Math.random(), sourceId: feed.chosenSource }
            : { feed: feed });
        const actions = createTemporaryObject(actionSets, test,
                                              { feed: feed, settings: settings, view: view });
        const notices = createTemporaryObject(spies, test, { target: actions, signalName: "noticed" });
        return { feed: feed, view: view, settings: settings, actions: actions, notices: notices };
    }

    // What the server says about a photo.
    function serverMark(version, id) {
        let answer;
        API.readFavorite("http://127.0.0.1:18283/" + version, "key", id, function(err, mark) {
            answer = mark;
        });
        tryVerify(function() { return answer !== undefined; });
        return answer;
    }

    function test_pauseHolds() {
        const s = start(["one", "two", "three"]);
        s.view.intervalSeconds = 1;
        tryCompare(s.view, "shownId", "one");
        s.view.togglePause();
        wait(1300);
        compare(s.view.shownId, "one");

        // Next and back work, and the photo stays.
        s.view.advance();
        tryCompare(s.view, "shownId", "two");
        wait(1300);
        compare(s.view.shownId, "two");
        s.view.goBack();
        tryCompare(s.view, "shownId", "one");

        s.view.togglePause();
        tryCompare(s.view, "shownId", "two", 2500);
    }

    function test_favorite_data() {
        return [{ tag: "v2" }, { tag: "v3" }, { tag: "v4" }];
    }

    function test_favorite(data) {
        const s = connectTo(data.tag);
        tryCompare(s.view, "shownId", "own");
        compare(s.actions.isFavorite, false);

        s.actions.toggleFavorite();
        compare(s.actions.isFavorite, true);
        tryVerify(function() { return Object.keys(s.feed._changing).length === 0; });
        compare(s.actions.isFavorite, true);
        compare(serverMark(data.tag, "own"), true);

        s.actions.toggleFavorite();
        compare(s.actions.isFavorite, false);
        tryVerify(function() { return Object.keys(s.feed._changing).length === 0; });
        compare(serverMark(data.tag, "own"), false);
        compare(s.notices.count, 0);
    }

    function test_favoriteFromList() {
        const s = connectTo("v4", { kind: "favorites" });
        tryVerify(function() { return s.view.shownId !== ""; });
        compare(s.actions.isFavorite, true);
    }

    function test_withoutRight_data() {
        return test_favorite_data();
    }

    function test_withoutRight(data) {
        const s = connectTo(data.tag, { apiKey: "key-read-only" });
        tryCompare(s.view, "shownId", "own");

        s.actions.toggleFavorite();
        compare(s.actions.isFavorite, true);
        tryCompare(s.notices, "count", 1);
        compare(s.notices.signalArguments[0][0], PhotoActions.Notice.NOT_ALLOWED);
        compare(s.actions.isFavorite, false);
        // The photos stay.
        compare(s.feed.error, Errors.ErrorKind.NONE);
    }

    // A deleted photo must not be taken for a server without PATCH, and then changed.
    function test_deletedPhotoFavorite() {
        let failed;
        API.setFavorite("http://127.0.0.1:18283/v4", "key", "missing-one", API.Favorite.YES,
                        function(err) { failed = err; });
        tryVerify(function() { return failed !== undefined; });
        compare(failed.status, 400);
    }

    function entries(menu) {
        const out = [];
        for (let i = 0; i < menu.entries.length; i++) {
            const entry = menu.entries[i];
            if (entry.visible && !entry.isSeparator) {
                out.push(entry.text);
            }
        }
        return out;
    }

    function test_menu() {
        const s = connectTo("v4");
        const menu = createTemporaryObject(menus, test, { actions: s.actions });
        tryCompare(s.view, "shownId", "own");
        compare(entries(menu), ["Next photo", "Pause", "Favorite", "Choose photos…"]);
        s.actions.togglePause();
        compare(entries(menu)[1], "Resume");
    }

    function test_menuDaily() {
        const s = connectTo("v4", {}, dailies);
        const menu = createTemporaryObject(menus, test, { actions: s.actions });
        tryVerify(function() { return s.view.shownId !== ""; });
        compare(entries(menu), ["Favorite", "Choose photos…"]);
    }

    function shownButtons(overlay) {
        return ["back", "pause", "next", "favorite"].filter(function(name) {
            const button = findChild(overlay, name);
            return button.visible;
        });
    }

    function test_bar() {
        const s = connectTo("v4");
        overlay = overlays.createObject(test, { actions: s.actions });
        tryCompare(s.view, "shownId", "own");
        compare(shownButtons(overlay), ["back", "pause", "next", "favorite"]);
        const bar = findChild(overlay, "back").parent.parent;
        mouseMove(test, 1, 1);
        mouseMove(overlay, overlay.width / 2, overlay.height / 2);
        tryCompare(bar, "opacity", 1);

        const pause = findChild(overlay, "pause");
        mouseClick(pause);
        compare(s.view.paused, true);
        verify(!pause.activeFocus);

        // Keyboard: the bar stays without the mouse, and Return presses.
        const favorite = findChild(overlay, "favorite");
        favorite.forceActiveFocus(Qt.TabFocusReason);
        verify(bar.isShown);
        keyClick(Qt.Key_Return);
        compare(s.actions.isFavorite, true);
        compare(favorite.checked, true);
        tryVerify(function() { return Object.keys(s.feed._changing).length === 0; });
        keyClick(Qt.Key_Space);
        compare(favorite.checked, false);

        overlay.anchors.fill = undefined;
        overlay.width = 3 * bar.buttonSize + 30;
        compare(shownButtons(overlay), ["back", "pause", "next"]);
        overlay.width = 2 * bar.buttonSize + 30;
        compare(shownButtons(overlay), ["back", "next"]);
    }

    function test_barDaily() {
        const s = connectTo("v4", {}, dailies);
        overlay = overlays.createObject(test, { actions: s.actions });
        tryVerify(function() { return s.view.shownId !== ""; });
        compare(shownButtons(overlay), ["favorite"]);
    }

    function test_notice() {
        const s = connectTo("v4");
        overlay = overlays.createObject(test, { actions: s.actions });
        const text = findChild(overlay, "noticeText");
        const note = text.parent.parent;
        compare(note.visible, false);

        note.duration = 100;
        s.actions.noticed(PhotoActions.Notice.NOT_ALLOWED);
        compare(text.text, "The API key may not change photos.");
        verify(note.visible);
        tryCompare(note, "visible", false);
    }
}
