import QtQuick

// Stands in for the frame of a settings page: its content scrolls, as in Plasma.
Item {
    default property alias content: scroller.flickableData
    readonly property alias flickable: scroller

    Flickable {
        id: scroller
        anchors.fill: parent
        contentWidth: width
        contentHeight: contentItem.childrenRect.height
    }
}
