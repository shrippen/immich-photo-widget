pragma Singleton
import QtQuick

// Stands in for Plasmoid. A test sets configuration and formFactor before it loads main.qml.
QtObject {
    property var configuration
    property int formFactor: 0
    property int status: 0
    property string icon: ""

    // Told by Plasma just before the context menu opens.
    signal contextualActionsAboutToShow()

    // How often the settings were asked for.
    property int configured: 0

    function internalAction(name) {
        return { trigger: function() { configured++; } };
    }
}
