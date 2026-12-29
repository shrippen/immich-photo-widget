import QtQuick
import org.kde.kirigami as Kirigami

import "Sizes.js" as Sizes

/** What lies on the photo: the caption, the bar while pointing at it, and short notes. */
Item {
    id: controls

    required property var actions
    // How much there is room for; the context menu has everything at any size.
    property string detail: Sizes.Detail.FULL
    // The corners of the photo.
    property real cornerRadius: 0
    // What lies over the photo from outside: the height taken at its bottom, or all of it.
    property real bottomTaken: 0
    property bool covered: false
    // A note with "Undo" is on screen; nothing may cover it.
    readonly property bool undoShown: note.visible && note.offersUndo

    // What the bar takes at the bottom while it is seen.
    readonly property real barSpace: bar.visible && bar.isShown ? bar.height + Kirigami.Units.largeSpacing : 0

    // The keyboard starts at the photo, e.g. after the setup.
    function focusPhoto() {
        spot.forceActiveFocus(Qt.OtherFocusReason);
    }

    Item {
        id: spot
        objectName: "photo"
        anchors.fill: parent
        Accessible.role: Accessible.Graphic
        Accessible.name: watch.spoken || i18n("Photo")
        Accessible.focusable: true
        Accessible.ignored: !controls.actions.hasPhoto
    }

    KeyWatch {
        id: watch
        objectName: "keyWatch"
        actions: controls.actions
        area: controls
        photo: spot
        spoken: controls.actions.isPair ? halves.spoken : caption.spoken
    }

    // A finger does not point: it would leave the bar shown for good.
    HoverHandler {
        id: hover
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad | PointerDevice.Stylus
    }

    // at: where the click was; of two photos that one opens.
    function _enlarge(at) {
        if (actions.hasPhoto && !covered) {
            actions.showLarge(halves.photoAt(at.x));
        }
    }

    // Both watch only, so the photo and the desktop get the tap, too.
    // A click on the photo opens it large; the right button has the menu.
    TapHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad | PointerDevice.Stylus
        acceptedButtons: Qt.LeftButton
        onTapped: controls._enlarge(point.position)
    }

    // A first touch shows the bar, the next one opens the photo.
    TapHandler {
        acceptedDevices: PointerDevice.TouchScreen
        // Told when the finger lands: Qt makes up a hover under a resting one, which shows the
        // bar before the finger is gone.
        property bool isFirst: false
        onPressedChanged: {
            if (pressed) {
                isFirst = bar.visible && !bar.isShown;
            }
        }
        onTapped: {
            bar.reveal();
            if (!isFirst) {
                controls._enlarge(point.position);
            }
        }
    }

    PhotoCaption {
        id: caption
        // Gone where a message or the note at the top lies, or where the widget is too low.
        opacity: !controls.covered && height <= controls.height
                 && (!note.visible || note.y + note.height <= y + textTop) ? 1 : 0
        // Two photos have a line each, see PairControls.
        info: controls.actions.isPair ? null : controls.actions.info
        detail: controls.detail
        showDateAndPlace: controls.actions.settings.showDateAndPlace === true
        showPeople: controls.actions.settings.showPeople === true
        cornerRadius: controls.cornerRadius
        // Above the bar and the corner note.
        bottomRoom: Math.max(controls.bottomTaken, controls.barSpace)
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
    }

    PairControls {
        id: halves
        anchors.fill: parent
        visible: controls.actions.isPair && !controls.covered
        actions: controls.actions
        detail: controls.detail
        cornerRadius: controls.cornerRadius
        bottomRoom: caption.bottomRoom
        topTaken: note.visible ? note.y + note.height : 0
    }

    PhotoBar {
        id: bar
        // The note goes first where there is no room for both.
        covered: note.visible && note.y + note.height > controls.height - anchors.bottomMargin
                                                        - buttonSize - Kirigami.Units.smallSpacing * 2
        actions: controls.actions
        visible: controls.actions.hasPhoto && !covered && !controls.covered
                 && controls.detail !== Sizes.Detail.PHOTO
        pointed: hover.hovered
        room: controls.width - Kirigami.Units.largeSpacing * 2
        anchors {
            horizontalCenter: parent.horizontalCenter
            bottom: parent.bottom
            bottomMargin: Kirigami.Units.largeSpacing
        }
    }

    PauseMark {
        objectName: "pauseMark"
        actions: controls.actions
        opacity: controls.covered || note.visible ? 0 : 1
        anchors { left: parent.left; top: parent.top; margins: Kirigami.Units.largeSpacing }
    }

    PhotoNotice {
        id: note
        objectName: "notice"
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
