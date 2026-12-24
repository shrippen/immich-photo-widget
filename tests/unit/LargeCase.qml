import QtQuick
import QtTest
import "../../contents/ui"
import "../../contents/ui/PictureFormat.js" as Pictures

// Base of the tests of the large view: photos, the actions over them and the view itself.
TestCase {
    id: test
    when: windowShown
    width: 800
    height: 600
    visible: true

    // Units of the stubs
    readonly property int unit: 18

    Component {
        id: configs
        QtObject {
            property var hiddenPhotos: []
            property bool showDateAndPlace: true
            property bool showPeople: true
        }
    }

    readonly property Component feeds: Component { PhotoFeed {} }
    Component { id: fakeFeeds; FakeFeed {} }
    Component { id: slideshows; SlideshowView { width: 200; height: 150; intervalSeconds: 3600 } }
    readonly property Component dailies: Component { DailyPhotoView { width: 200; height: 150 } }
    Component { id: actionSets; PhotoActions {} }
    Component { id: controlSets; PhotoControls { width: 360; height: 270 } }
    Component { id: larges; LargePhoto { anchors.fill: parent; focus: true } }

    // As WidgetState: what is wrong, here with what the feed says.
    readonly property Component states: Component {
        QtObject {
            property var feed
            property string error: feed.error || feed.photoError
            property int status: WidgetState.Status.READY
            property int retries: 0
            function retry() {
                retries++;
            }
        }
    }

    readonly property Component spies: Component { SignalSpy {} }

    function i18n(text) {
        const args = Array.from(arguments).slice(1);
        return text.replace(/%(\d)/g, function(all, n) { return args[n - 1]; });
    }

    function i18np(one, many, count) {
        return (count === 1 ? one : many).replace("%1", count);
    }

    // Views go first: what they look at must still be there.
    property var views: []

    function cleanup() {
        views.forEach(function(v) {
            if (v) {
                v.destroy();
            }
        });
        views = [];
        wait(0);
        change("");
        Pictures.webp.isReadable = null;
    }

    function keep(view) {
        views.unshift(view);
        return view;
    }

    function change(query) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", "http://127.0.0.1:18283/v4/api/change?" + query, false);
        xhr.send();
    }

    // Actions over a view over this feed.
    function setUp(feed, viewType, settings) {
        const view = keep(createTemporaryObject(viewType || slideshows, test, viewType === dailies
            ? { feed: feed, widgetId: "large" + Math.random(), sourceId: feed.listSource }
            : { feed: feed }));
        const actions = createTemporaryObject(actionSets, test,
                                              { feed: feed, settings: settings, view: view });
        tryVerify(function() { return view.shownId !== ""; });
        return { feed: feed, view: view, settings: settings, actions: actions };
    }

    // Photos by hand.
    function listed(ids, viewType) {
        const settings = createTemporaryObject(configs, test);
        const feed = createTemporaryObject(fakeFeeds, test);
        const all = ids.map(function(id) { return { id: id }; });
        feed.hidden = Qt.binding(function() { return settings.hiddenPhotos; });
        feed.photos = Qt.binding(function() {
            return all.filter(function(p) { return !settings.hiddenPhotos.includes(p.id); });
        });
        return setUp(feed, viewType, settings);
    }

    // The real feed: favorite-0000 and on, so the heart can be changed.
    function connected() {
        const settings = createTemporaryObject(configs, test);
        const feed = createTemporaryObject(feeds, test, {
            serverUrl: "http://127.0.0.1:18283/v4", apiKey: "key", kind: "favorites", count: 5
        });
        feed.hidden = Qt.binding(function() { return settings.hiddenPhotos; });
        tryVerify(function() { return feed.photos.length === 5; });
        return setUp(feed, slideshows, settings);
    }

    function openLarge(s) {
        s.state = createTemporaryObject(states, test, { feed: s.feed });
        const large = keep(createTemporaryObject(larges, test,
                                                 { actions: s.actions, feed: s.feed, widgetState: s.state }));
        large.forceActiveFocus();
        verify(waitForRendering(large));
        s.closes = createTemporaryObject(spies, test, { target: large, signalName: "closeRequested" });
        return large;
    }

    function controlsFor(s, size) {
        const controls = keep(createTemporaryObject(controlSets, test,
            Object.assign({ actions: s.actions }, size || {})));
        verify(waitForRendering(controls));
        s.opened = createTemporaryObject(spies, test, { target: s.actions, signalName: "largeRequested" });
        return controls;
    }

    function tap(item) {
        const touch = touchEvent(item);
        touch.press(0, item).commit();
        touch.release(0, item).commit();
    }

    // Sends the view to sleep and waits for its state, not for a time: the buttons are unseen
    // before they fade in, too. From then on whatever wakes it stays awake.
    function doze(large) {
        large.idleTime = 1;
        large.wake();
        tryCompare(large, "isAwake", false);
        tryCompare(findChild(large, "chrome"), "opacity", 0);
        large.idleTime = 60000;
    }
}
