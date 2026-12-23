import QtQuick
import QtTest
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid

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

    function i18n(text) {
        return text;
    }

    function i18np(one, many, count) {
        return count === 1 ? one : many;
    }

    // The page as shipped, without what only Plasma itself can attach.
    function load(formFactor) {
        // Stays: the widget, destroyed after the test, still reads it.
        Plasmoid.configuration = configs.createObject(test);
        Plasmoid.formFactor = formFactor;

        const request = new XMLHttpRequest();
        request.open("GET", "http://127.0.0.1:18283/v4/api/source?file=main.qml");
        request.send();
        tryCompare(request, "readyState", XMLHttpRequest.DONE);

        const code = request.responseText
            .replace(/Plasmoid\.backgroundHints:[^\n]*\n[^\n]*\n/, "")
            .replace(/Plasmoid\.contextualActions:[^\n]*\n/, "");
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

    // The desktop gives a new widget the size of its root item.
    function test_newSize() {
        const widget = load(PlasmaCore.Types.Planar);
        compare(widget.width, 22 * unit);
        compare(widget.height, 18 * unit);
    }
}
