import QtQuick
import QtTest
import org.kde.plasma.workspace.dbus as DBus
import "../../contents/ui"
import "../../contents/ui/Database.js" as Database

// What the tests of the kept photos share: widgets, their photos and their rows.
FeedCase {
    id: test
    when: windowShown
    width: 200
    height: 150
    visible: true

    // Longer than the feed waits before it writes.
    readonly property int written: 1300

    // Never the user's own widget.
    property int widgets: 0

    property string widget: ""

    function i18n(text) {
        return text;
    }

    readonly property Component feeds: Component { PhotoFeed {} }
    readonly property Component slideshows: Component { SlideshowView { anchors.fill: parent; intervalSeconds: 3600 } }
    readonly property Component dailies: Component { DailyPhotoView { anchors.fill: parent; widgetId: test.widget; sourceId: feed.chosenSource } }
    readonly property Component stores: Component { KeyStore {} }
    readonly property Component links: Component { ServerLink {} }
    readonly property Component states: Component { WidgetState {} }

    readonly property Component configs: Component {
        QtObject {
            property string serverUrl: test.server
            property int keyRevision: 1
            property string viewMode: "slideshow"
            property int refreshInterval: 300
            property int photoCount: 30
            property string contentSource: "favorites"
            property string albumId: ""
            property string personId: ""
            property bool shufflePhotos: false
            property bool useAllPhotos: false
            property var hiddenPhotos: []
        }
    }

    function newFeed(changes) {
        return createTemporaryObject(feeds, test,
            Object.assign({ serverUrl: server, apiKey: "key", kind: "favorites", widgetId: widget }, changes));
    }

    function start(changes) {
        const feed = newFeed(changes);
        const view = createTemporaryObject(slideshows, test, { feed: feed });
        return { feed: feed, view: view };
    }

    function next(s) {
        const before = s.view.shownId;
        s.view.advance();
        tryVerify(function() { return s.view.shownId !== before; });
        return s.view.shownId;
    }

    // Shows so many photos and stops the widget, as a shut down does.
    function seen(count, changes) {
        const s = start(changes);
        tryVerify(function() { return s.view.shownId !== ""; });
        const ids = [s.view.shownId];
        while (ids.length < count) {
            ids.push(next(s));
        }
        wait(written);
        s.view.destroy();
        s.feed.destroy();
        wait(0);
        return ids;
    }

    // A widget of its own for each test.
    function initTestCase() {
        widgets = Date.now() % 1000000;
    }

    function setWidget() {
        widget = "offline-" + ++widgets;
        DBus.SessionBus.reset();
    }

    function daily(changes) {
        const feed = newFeed(Object.assign({ keepsPlace: false, shuffle: true }, changes));
        return { feed: feed, view: createTemporaryObject(dailies, test, { feed: feed }) };
    }

    // Every column of what a widget keeps, one line per photo.
    function rows(of) {
        let found = null;
        verify(Database.run(function(tx) {
            found = tx.executeSql("SELECT * FROM widget_photo WHERE widget = ? ORDER BY photo", [of]).rows;
        }));
        const lines = [];
        for (let i = 0; i < found.length; i++) {
            lines.push(JSON.stringify(found.item(i)));
        }
        return lines.join("\n");
    }

    function keptIds(source, of) {
        return rows(of || widget).split("\n").filter(function(line) { return line !== ""; })
            .map(function(line) { return JSON.parse(line); })
            .filter(function(row) { return row.source.endsWith(" " + source); })
            .map(function(row) { return row.photo; }).join();
    }

    // As the setup or the settings page does it.
    function connect(address, key) {
        let done = false;
        createTemporaryObject(links, test).connectTo(address, key, function(err) {
            verify(!err);
            done = true;
        });
        tryVerify(function() { return done; });
    }

    // A widget with the real state, showing one photo that stays.
    function standing(changes) {
        const settings = createTemporaryObject(configs, test, changes);
        const state = createTemporaryObject(states, test, { settings: settings, widgetId: widget });
        const view = createTemporaryObject(slideshows, test, { feed: state.feed });
        tryVerify(function() { return view.shownId !== ""; });
        wait(written);
        return { settings: settings, state: state, view: view };
    }

    // Stops a standing() widget, as a shut down does.
    function stop(s) {
        s.view.destroy();
        s.state.destroy();
        wait(0);
    }
}
