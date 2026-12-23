import QtQuick

// Stands in for the root of a plasmoid. Plasma sets these defaults.
Item {
    property Component compactRepresentation
    property Component fullRepresentation
    property Component preferredRepresentation
    property int switchWidth: -1
    property int switchHeight: -1
    property bool hideOnWindowDeactivate: true
    property bool expanded: false
}
