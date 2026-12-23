import QtQuick
import QtTest

// main.qml as it sits in a panel. What only Plasma can attach is replaced by plain objects.
TestCase {
    id: test
    name: "Main"
    when: windowShown
    width: 400
    height: 300
    visible: true

    function i18n(text, value) {
        return text.replace("%1", value);
    }

    function i18np(one, many, count) {
        return i18n(count === 1 ? one : many, count);
    }

    // The shipped file, changed only where it needs Plasma. The full view is not created.
    function load() {
        const request = new XMLHttpRequest();
        request.open("GET", "http://127.0.0.1:18283/v4/api/source?file=main.qml");
        request.send();
        tryCompare(request, "readyState", XMLHttpRequest.DONE);

        const fake = [
            "Item {",
            "property Component compactRepresentation",
            "property Component fullRepresentation",
            "property var preferredRepresentation",
            "property bool expanded",
            "property int configured: 0",
            "property alias spiedActions: photoActions",
            "property var plasmoid: ({ formFactor: 2, id: 1, containment: null,",
            "    configuration: settings,",
            "    internalAction: function(name) { return { trigger: function() { root.configured++; } }; } })",
            "property QtObject settings: QtObject {",
            "    property string serverUrl: ''; property string contentSource: 'recent'",
            "    property string viewMode: 'slideshow'; property string frameStyle: 'rounded'",
            "    property int slideshowInterval: 3600; property int refreshInterval: 3600",
            "    property int photoCount: 30; property int keyRevision: 0; property int dailyResetHour: 0",
            "    property bool useAllPhotos: false; property bool shufflePhotos: false",
            "    property bool showDateAndPlace: false; property bool showPeople: false",
            "    property double widgetOpacity: 1; property var hiddenPhotos: []",
            "}"
        ].join("\n");
        const code = request.responseText
            .replace(/^import org\.kde\.plasma\..*$/gm, "")
            .replace(/^\s*Plasmoid\.(backgroundHints|contextualActions):.*\n(\s*\?.*\n)?/gm, "")
            .replace(/PlasmaCore\.Types\.\w+/g, "2")
            .replace(/\bPlasmoid\./g, "root.plasmoid.")
            .replace("PlasmoidItem {", fake);
        return createTemporaryQmlObject(code, test, String(Qt.resolvedUrl("../../contents/ui/page.qml")));
    }

    // Also from the large view of a panel widget that was never opened.
    function test_settingsOnce() {
        const main = load();
        main.spiedActions.openSettings();
        compare(main.configured, 1);

        const full = createTemporaryObject(main.fullRepresentation, test, { width: 400, height: 300 });
        verify(full);
        main.spiedActions.openSettings();
        compare(main.configured, 2);
    }
}
