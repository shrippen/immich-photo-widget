import QtQuick

// Stands in for the root of a wallpaper. A test sets configuration when it creates it.
Item {
    property var configuration
    property bool loading: false
    property list<QtObject> contextualActions
}
