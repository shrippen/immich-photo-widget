import QtQuick
import QtQuick.Window
import QtTest
import "../../contents/ui"
import "../unit"

// Needs the two screens of two.json; tests/run.sh sets them up.
TestCase {
    id: test
    name: "Screens"
    when: windowShown

    function i18n(text) {
        const args = Array.from(arguments).slice(1);
        return (text).replace(/%(\d)/g, function(all, n) { return args[n - 1]; });
    }

    Component { id: feeds; FakeFeed {} }
    Component { id: actionSets; PhotoActions {} }
    Component { id: windows; LargeWindow {} }
    // The window the widget is in, e.g. the desktop of one screen.
    Component { id: homes; Window { width: 100; height: 100; visible: true; property Item spot: Item { parent: contentItem } } }

    function screenNamed(name) {
        return Qt.application.screens.find(function(s) { return s.name === name; });
    }

    function test_opensOnWidgetScreen() {
        const feed = createTemporaryObject(feeds, test);
        feed.list(["one"]);
        const actions = createTemporaryObject(actionSets, test, {
            feed: feed, settings: { hiddenPhotos: [], showDateAndPlace: false, showPeople: false }
        });
        const home = createTemporaryObject(homes, test);
        const large = createTemporaryObject(windows, test, {
            actions: actions, feed: feed, widgetState: { error: "", status: 2 }
        });

        // There and back: the widget can move.
        for (const name of ["right", "left", "right"]) {
            const screen = screenNamed(name);
            home.screen = screen;
            home.x = screen.virtualX + 10;
            home.y = screen.virtualY + 10;
            tryVerify(function() { return home.spot.Screen.name === name; });

            large.open(home.spot);
            tryVerify(function() { return large.visible; });
            compare(large.screen.name, name);
            compare(Qt.rect(large.x, large.y, large.width, large.height),
                    Qt.rect(screen.virtualX, screen.virtualY, screen.width, screen.height));
            large.close();
            tryCompare(large, "visible", false);
        }
    }
}
