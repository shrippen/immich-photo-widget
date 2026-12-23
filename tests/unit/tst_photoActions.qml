import QtQuick
import QtTest
import "../../contents/ui"

// Pause and the bar.
TestCase {
    id: test
    name: "PhotoActions"
    when: windowShown
    width: 300
    height: 200
    visible: true

    readonly property string run: String(Date.now())

    Component { id: feeds; PhotoFeed {} }
    Component { id: fakeFeeds; FakeFeed {} }
    Component { id: slideshows; SlideshowView { anchors.fill: parent; intervalSeconds: 3600 } }
    Component { id: dailies; DailyPhotoView { anchors.fill: parent } }
    Component { id: actionSets; PhotoActions {} }
    Component { id: overlays; PhotoControls { anchors.fill: parent } }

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
        const feed = createTemporaryObject(feeds, test, Object.assign({
            serverUrl: "http://127.0.0.1:18283/" + version, apiKey: "key"
        }, extra || {}));
        const view = createTemporaryObject(viewType || slideshows, test, viewType === dailies
            ? { feed: feed, widgetId: run + version + Math.random(), sourceId: feed.chosenSource }
            : { feed: feed });
        const actions = createTemporaryObject(actionSets, test,
                                              { view: view });
        return { feed: feed, view: view, actions: actions };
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

    function shownButtons(overlay) {
        return ["back", "pause", "next"].filter(function(name) {
            const button = findChild(overlay, name);
            return button.visible;
        });
    }

    function test_bar() {
        const s = connectTo("v4");
        overlay = overlays.createObject(test, { actions: s.actions });
        tryCompare(s.view, "shownId", "own");
        compare(shownButtons(overlay), ["back", "pause", "next"]);
        const bar = findChild(overlay, "back").parent.parent;
        mouseMove(test, 1, 1);
        mouseMove(overlay, overlay.width / 2, overlay.height / 2);
        tryCompare(bar, "opacity", 1);

        const pause = findChild(overlay, "pause");
        mouseClick(pause);
        compare(s.view.paused, true);
        verify(!pause.activeFocus);

        // Keyboard: the bar stays without the mouse, and Return presses.
        pause.forceActiveFocus(Qt.TabFocusReason);
        verify(bar.isShown);
        keyClick(Qt.Key_Return);
        compare(s.view.paused, false);
        keyClick(Qt.Key_Space);
        compare(s.view.paused, true);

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
        compare(shownButtons(overlay), []);
    }

}
