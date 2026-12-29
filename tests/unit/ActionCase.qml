import QtQuick
import QtTest
import "../../contents/ui"
import "../../contents/ui/ImmichApi.js" as API

// What the tests of the photo actions share: a slideshow or photo of the day and its actions.
TestCase {
    id: test
    when: windowShown
    width: 300
    height: 200
    visible: true

    readonly property string run: String(Date.now())

    // As Plasmoid.configuration.
    readonly property Component configs: Component {
        QtObject {
            property var hiddenPhotos: []
            property bool showDateAndPlace: false
            property bool showPeople: false
        }
    }
    readonly property Component feeds: Component { PhotoFeed {} }
    readonly property Component fakeFeeds: Component { FakeFeed {} }
    readonly property Component slideshows: Component { SlideshowView { anchors.fill: parent; intervalSeconds: 3600 } }
    readonly property Component dailies: Component { DailyPhotoView { anchors.fill: parent } }
    readonly property Component actionSets: Component { PhotoActions {} }
    readonly property Component menus: Component { PhotoMenu {} }
    readonly property Component overlays: Component { PhotoControls { anchors.fill: parent } }
    readonly property Component spies: Component { SignalSpy {} }
    readonly property Component layers: Component { PhotoOverlay {} }

    function i18n(text) {
        const args = Array.from(arguments).slice(1);
        return (text).replace(/%(\d)/g, function(all, n) { return args[n - 1]; });
    }

    function i18np(one, many, count) {
        return (count === 1 ? one : many).replace("%1", count);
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
        const settings = createTemporaryObject(configs, test);
        feed.hidden = Qt.binding(function() { return settings.hiddenPhotos; });
        const all = ids.map(function(id) { return { id: id }; });
        feed.photos = Qt.binding(function() {
            return all.filter(function(p) { return !settings.hiddenPhotos.includes(p.id); });
        });
        const view = createTemporaryObject(slideshows, test, { feed: feed });
        return { feed: feed, view: view, settings: settings };
    }

    // The same with the real feed against the fake server.
    function connectTo(version, extra, viewType, hidden) {
        const settings = createTemporaryObject(configs, test, { hiddenPhotos: hidden || [] });
        const feed = createTemporaryObject(feeds, test, Object.assign({
            serverUrl: "http://127.0.0.1:18283/" + version, apiKey: "key"
        }, extra || {}));
        feed.hidden = Qt.binding(function() { return settings.hiddenPhotos; });
        const view = createTemporaryObject(viewType || slideshows, test, viewType === dailies
            ? { feed: feed, widgetId: run + version + Math.random(), sourceId: feed.chosenSource }
            : { feed: feed });
        const actions = createTemporaryObject(actionSets, test,
                                              { feed: feed, settings: settings, view: view });
        const notices = createTemporaryObject(spies, test, { target: actions, signalName: "noticed" });
        return { feed: feed, view: view, settings: settings, actions: actions, notices: notices };
    }

    function ids(feed) {
        return feed.photos.map(function(p) { return p.id; });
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
}
