import QtQuick
import org.kde.kirigami as Kirigami

/** What lies on the photo: the bar while pointing at it. */
Item {
    id: controls

    required property var actions

    HoverHandler {
        id: hover
    }

    PhotoBar {
        actions: controls.actions
        pointed: hover.hovered
        room: controls.width - Kirigami.Units.largeSpacing * 2
        anchors {
            horizontalCenter: parent.horizontalCenter
            bottom: parent.bottom
            bottomMargin: Kirigami.Units.largeSpacing
        }
    }
}
