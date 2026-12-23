pragma Singleton
import QtQuick

// Stands in for Plasmoid. A test sets configuration and formFactor before it loads main.qml.
QtObject {
    property var configuration
    property int formFactor: 0
    property int status: 0

    function internalAction(name) {
        return null;
    }
}
