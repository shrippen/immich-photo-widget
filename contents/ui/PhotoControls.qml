import QtQuick
import org.kde.kirigami as Kirigami

import "Sizes.js" as Sizes

/** What lies on the photo: the caption, the bar while pointing at it, and short notes. */
Item {
    id: controls

    required property var actions
    // How much there is room for; the context menu has everything at any size.
    property string detail: Sizes.Detail.FULL
    // The corners of the photo, and the height taken at its bottom by something else.
    property real cornerRadius: 0
    property real bottomTaken: 0

    HoverHandler {
        id: hover
    }

    PhotoCaption {
        info: controls.actions.info
        detail: controls.detail
        showDateAndPlace: controls.actions.settings.showDateAndPlace === true
        showPeople: controls.actions.settings.showPeople === true
        cornerRadius: controls.cornerRadius
        // Above the bar while it shows.
        bottomRoom: Math.max(controls.bottomTaken,
                             bar.isShown && bar.visible ? bar.height + Kirigami.Units.largeSpacing : 0)
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
    }

    PhotoBar {
        id: bar
        actions: controls.actions
        visible: controls.actions.hasPhoto && controls.detail === Sizes.Detail.FULL
        pointed: hover.hovered
        room: controls.width - Kirigami.Units.largeSpacing * 2
        anchors {
            horizontalCenter: parent.horizontalCenter
            bottom: parent.bottom
            bottomMargin: Kirigami.Units.largeSpacing
        }
    }

    PhotoNotice {
        actions: controls.actions
        room: controls.width - Kirigami.Units.largeSpacing * 2
        anchors {
            horizontalCenter: parent.horizontalCenter
            top: parent.top
            topMargin: Kirigami.Units.largeSpacing
        }
    }
}
