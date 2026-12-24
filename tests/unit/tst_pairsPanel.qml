import QtQuick
import QtTest
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.workspace.dbus as DBus
import org.kde.plasma.plasmoid
import "../../contents/ui"

// A panel widget: two portraits only while its popup is open, else one, with all that can be done
// with it. As main.qml wires it.
TestCase {
    id: test
    name: "PairsPanel"
    when: windowShown
    width: 700
    height: 500
    visible: true

    Component {
        id: configs
        QtObject {
            property string serverUrl: ""
            property int keyRevision: 0
            property bool setupOpen: false
            property string frameStyle: "rounded"
            property string viewMode: "slideshow"
            property int slideshowInterval: 3600
            property int refreshInterval: 300
            property int dailyResetHour: 0
            property bool pauseOnBattery: false
            property double widgetOpacity: 1.0
            property var hiddenPhotos: []
            property string contentSource: "recent"
            property string albumId: ""
            property var albumName: []
            property string personId: ""
            property var personName: []
            property int photoCount: 30
            property bool useAllPhotos: false
            property bool shufflePhotos: false
            property bool showDateAndPlace: true
            property bool showPeople: true
        }
    }

    Component { id: stores; KeyStore {} }
    Component { id: spies; SignalSpy {} }

    function i18n(text) {
        const args = Array.from(arguments).slice(1);
        return (text).replace(/%(\d)/g, function(all, n) { return args[n - 1]; });
    }

    function i18np(one, many, count) {
        return count === 1 ? one : many;
    }

    // The page as shipped, without what only Plasma itself can attach.
    function load(formFactor, changes) {
        // Stays: the widget, destroyed after the test, still reads it.
        Plasmoid.configuration = configs.createObject(test, changes || {});
        Plasmoid.formFactor = formFactor;

        const request = new XMLHttpRequest();
        request.open("GET", "http://127.0.0.1:18283/v4/api/source?file=main.qml");
        request.send();
        tryCompare(request, "readyState", XMLHttpRequest.DONE);

        const code = request.responseText
            .replace(/Plasmoid\.backgroundHints:[^\n]*\n[^\n]*\n/, "")
            .replace("Plasmoid.icon:", "property string logoUrl:").replace("logo: Plasmoid.icon", "logo: root.logoUrl")
            .replace(/Plasmoid\.contextualActions:[^\n]*\n/, "")
            .replace("PlasmoidItem {", "PlasmoidItem { property alias spiedActions: photoActions; "
                     + "property alias spiedMenu: photoMenu; property alias spiedLarge: largeWindow");
        return createTemporaryQmlObject(code, test, String(Qt.resolvedUrl("../../contents/ui/page.qml")));
    }

    function seen(actions) {
        return [actions.photoId, actions.partnerId].filter(Boolean).join("+");
    }

    function step(actions, expected) {
        actions.next();
        tryVerify(function() { return seen(actions) === expected; }, 5000, expected + ", not " + seen(actions));
    }

    function entry(widget, text) {
        return Array.from(widget.spiedMenu.entries).find(function(e) { return e.text === text; });
    }

    function test_popup() {
        const server = "http://127.0.0.1:18283/v4";
        DBus.SessionBus.reset();
        const got = { done: false };
        createTemporaryObject(stores, test).save(server, "key", function() { got.done = true; });
        tryVerify(function() { return got.done; });

        // tall-a, broad-b and turned-c, the first and the last are portraits.
        const widget = load(PlasmaCore.Types.Horizontal,
                            { serverUrl: server, keyRevision: 1, contentSource: "people", personId: "models" });
        const actions = widget.spiedActions;
        tryVerify(function() { return seen(actions) === "tall-a"; });
        const full = createTemporaryObject(widget.fullRepresentation, test, { width: 640, height: 360 });
        widget.expanded = true;
        step(actions, "broad-b");
        step(actions, "turned-c");
        step(actions, "tall-a+turned-c");
        verify(!entry(widget, "Don't show this photo again").visible);

        widget.expanded = false;
        compare(seen(actions), "tall-a");
        verify(entry(widget, "Don't show this photo again").visible);
        verify(entry(widget, "Add to favorites").visible);
        // Each has its own turn.
        step(actions, "broad-b");
        step(actions, "turned-c");
        step(actions, "tall-a");

        // Open again: the next change may pair.
        widget.expanded = true;
        compare(seen(actions), "tall-a");
        step(actions, "broad-b");
    }
}
