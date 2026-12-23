import QtQuick
import org.kde.kirigami as Kirigami

/** What lies on the photo: the bar while pointing at it, and short notes. */
Item {
    id: controls

    required property var actions
    // A note with "Undo" is on screen; nothing may cover it.
    readonly property bool undoShown: note.visible && note.offersUndo

    // What the bar takes at the bottom while it is seen.
    readonly property real barSpace: bar.visible && bar.isShown ? bar.height + Kirigami.Units.largeSpacing : 0

    // A finger does not point: it would leave the bar shown for good.
    HoverHandler {
        id: hover
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad | PointerDevice.Stylus
    }

    // Watches only, so the photo and the desktop get the tap, too.
    TapHandler {
        acceptedDevices: PointerDevice.TouchScreen
        onTapped: bar.reveal()
    }

    PhotoBar {
        id: bar
        // The note goes first where there is no room for both.
        covered: note.visible && note.y + note.height > controls.height - anchors.bottomMargin
                                                        - buttonSize - Kirigami.Units.smallSpacing * 2
        actions: controls.actions
        pointed: hover.hovered
        room: controls.width - Kirigami.Units.largeSpacing * 2
        anchors {
            horizontalCenter: parent.horizontalCenter
            bottom: parent.bottom
            bottomMargin: Kirigami.Units.largeSpacing
        }
    }

    PhotoNotice {
        id: note
        roomHeight: controls.height - Kirigami.Units.largeSpacing * 2
        actions: controls.actions
        room: controls.width - Kirigami.Units.largeSpacing * 2
        anchors {
            horizontalCenter: parent.horizontalCenter
            top: parent.top
            topMargin: Kirigami.Units.largeSpacing
        }
    }
}
