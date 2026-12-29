import QtQuick
import QtTest
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.workspace.dbus as DBus
import org.kde.plasma.plasmoid
import "../../contents/ui"

// main.qml itself: the size of a new widget, and which view Plasma shows at which size.
TestCase {
    id: test
    name: "Main"
    when: windowShown
    width: 600
    height: 500
    visible: true

    // Units.gridUnit of the stubs
    readonly property int unit: 18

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
                     + "property alias spiedMenu: photoMenu; property alias spiedLarge: largeWindow; "
                     + "property alias spiedStage: photoStage");
        return createTemporaryQmlObject(code, test, String(Qt.resolvedUrl("../../contents/ui/page.qml")));
    }

    // Plasma's rule, AppletQuickItemPrivate::appletShouldBeExpanded() from 6.2 to 6.8
    function shown(widget, width, height) {
        if (widget.switchWidth > 0 && widget.switchHeight > 0) {
            return width > widget.switchWidth && height > widget.switchHeight
                ? widget.fullRepresentation : widget.compactRepresentation;
        }
        return widget.preferredRepresentation;
    }

    function test_desktop_data() {
        return [
            { tag: "large", width: 600, height: 500 },
            { tag: "old default", width: 360, height: 270 },
            { tag: "square", width: 200, height: 200 },
            { tag: "tiny", width: 100, height: 100 }
        ];
    }

    // The full view in every size; the small photo is for panels only.
    function test_desktop(data) {
        const widget = load(PlasmaCore.Types.Planar);
        compare(shown(widget, data.width, data.height), widget.fullRepresentation);
    }

    function test_panel() {
        const widget = load(PlasmaCore.Types.Horizontal);
        compare(shown(widget, 600, 500), widget.compactRepresentation);
    }

    // No photo in the panel: the logo of the package stands there. That the package
    // holds the file is in tests/test_package.py.
    function test_logoInPanel() {
        const widget = load(PlasmaCore.Types.Horizontal);
        const compact = createTemporaryObject(widget.compactRepresentation, test);
        const logo = findChild(compact, "logo");
        verify(logo.visible);
        verify(String(logo.source).endsWith("/contents/icons/widget.svg"), logo.source);
    }

    // Also from the large view of a panel widget that was never opened.
    function test_settingsOnce() {
        const widget = load(PlasmaCore.Types.Horizontal);
        const before = Plasmoid.configured;
        widget.spiedActions.openSettings();
        compare(Plasmoid.configured, before + 1);

        const full = createTemporaryObject(widget.fullRepresentation, test, { width: 400, height: 300 });
        verify(full);
        widget.spiedActions.openSettings();
        compare(Plasmoid.configured, before + 2);
    }

    function test_openMenuHolds() {
        const widget = load(PlasmaCore.Types.Planar);
        verify(!widget.spiedStage.isResting);
        Plasmoid.contextualActionsAboutToShow();
        verify(widget.spiedStage.isResting);
    }

    // Somebody is at the buttons with the keyboard (QA round 2, Q2-01).
    function test_keysHold() {
        const widget = load(PlasmaCore.Types.Planar);
        widget.spiedActions.keysHere();
        verify(widget.spiedStage.isResting);
        widget.spiedActions.keysGone();
        verify(!widget.spiedStage.isResting);
    }

    // While the widget is set up (again), there is nothing to do with a photo, and the large view
    // of the one before goes.
    function test_setupTakesThePhoto() {
        const server = "http://127.0.0.1:18283/v4";
        DBus.SessionBus.reset();
        const got = { done: false };
        createTemporaryObject(stores, test).save(server, "key", function() { got.done = true; });
        tryVerify(function() { return got.done; });

        const widget = load(PlasmaCore.Types.Planar, { serverUrl: server, keyRevision: 1 });
        const actions = widget.spiedActions;
        tryVerify(function() { return actions.hasPhoto && actions.canBrowse; });
        const full = createTemporaryObject(widget.fullRepresentation, test, { width: 400, height: 300 });
        const content = findChild(widget.spiedLarge, "content");
        actions.showLarge();
        tryVerify(function() { return content.item !== null; });

        Plasmoid.configuration.setupOpen = true;
        tryVerify(function() { return content.item === null; });
        verify(!actions.hasPhoto);
        verify(!actions.canBrowse);
        // "View large", "Next", "Pause", the heart and hiding
        for (let i = 0; i < 5; i++) {
            verify(!widget.spiedMenu.entries[i].visible, widget.spiedMenu.entries[i].text);
        }
        verify(!findChild(full, "next").visible);
        mouseClick(full);
        actions.hide();
        wait(50);
        compare(content.item, null);
        compare(Plasmoid.configuration.hiddenPhotos.length, 0);

        Plasmoid.configuration.setupOpen = false;
        tryVerify(function() { return actions.hasPhoto; });
    }

    // Started on battery without a network: the battery holds the change of photos only.
    function test_batteryKeepsTrying() {
        const server = "http://127.0.0.1:1";
        DBus.SessionBus.reset();
        DBus.UPower.set({ onBattery: true });
        const got = { done: false };
        createTemporaryObject(stores, test).save(server, "key", function() { got.done = true; });
        tryVerify(function() { return got.done; });

        const widget = load(PlasmaCore.Types.Planar, { serverUrl: server, keyRevision: 1, pauseOnBattery: true });
        const feed = widget.spiedActions.feed;
        feed.firstRetry = 100;
        feed.reload();
        const spy = createTemporaryObject(spies, test, { target: feed, signalName: "loadingChanged" });
        // Two tries, each begins and ends.
        tryVerify(function() { return spy.count >= 4; });
        DBus.UPower.reset();
    }

    function test_lockedScreenRests() {
        DBus.SessionBus.reset();
        const widget = load(PlasmaCore.Types.Planar);
        const feed = widget.spiedActions.feed;
        verify(!feed.isUnwatched);

        DBus.SessionBus.lockScreen(true);
        verify(feed.isUnwatched);
        DBus.SessionBus.lockScreen(false);
        verify(!feed.isUnwatched);
    }

    // The desktop gives a new widget the size of its root item.
    function test_newSize() {
        const widget = load(PlasmaCore.Types.Planar);
        compare(widget.width, 22 * unit);
        compare(widget.height, 18 * unit);
    }
}
