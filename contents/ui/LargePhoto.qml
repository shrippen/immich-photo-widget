import QtQuick
import org.kde.kirigami as Kirigami
import org.kde.plasma.components 3.0 as PlasmaComponents3

import "Sizes.js" as Sizes

/**
 * The photo of the widget, whole and large, with its buttons around it. It shows what the view of
 * the widget shows and browses that one; what lies on it leaves while nothing moves.
 *
 *   +-------------------------------+
 *   |          [note]           [x] |
 *   |             photo             |
 *   | caption                       |
 *   |            [bar]              |
 *   |      [..][..][##][..][..]     |
 *   +-------------------------------+
 */
FocusScope {
    id: large

    required property var actions
    required property var feed

    signal closeRequested()

    // Without movement the buttons and the pointer leave after this long.
    property int idleTime: 3000
    // A button with the keyboard focus keeps them.
    readonly property bool isAwake: idle.running || chrome.activeFocus

    // Almost black, whatever the theme: the photo counts.
    readonly property color ground: "#101010"
    readonly property string _photoId: actions.photoId
    // Nothing left to show, e.g. the last photo was hidden.
    readonly property bool _isBare: !actions.hasPhoto && feed.photos.length === 0 && !note.visible
    property point _pointer: Qt.point(-1, -1)

    function wake() {
        idle.restart();
    }

    // Later: a hidden photo leaves the list just before its note shows.
    function _closeIfBare() {
        if (_isBare) {
            closeRequested();
        }
    }

    on_IsBareChanged: Qt.callLater(_closeIfBare)
    Component.onCompleted: wake()

    // What a key does; false for one that is none of these.
    function _press(key) {
        switch (key) {
        case Qt.Key_Escape:
            closeRequested();
            return true;
        case Qt.Key_Left:
        case Qt.Key_Right:
            if (actions.canBrowse) {
                key === Qt.Key_Left ? actions.back() : actions.next();
            }
            return true;
        case Qt.Key_Space:
            if (actions.canBrowse) {
                actions.togglePause();
            }
            return true;
        case Qt.Key_H:
            if (actions.hasPhoto) {
                actions.toggleFavorite();
            }
            return true;
        case Qt.Key_Delete:
            actions.hide();
            return true;
        default:
            return false;
        }
    }

    Keys.onPressed: function(event) {
        wake();
        // A key held down would hide or flip one photo after the other.
        const isRepeat = event.isAutoRepeat && event.key !== Qt.Key_Left && event.key !== Qt.Key_Right;
        const isPlain = !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier));
        event.accepted = isPlain && !isRepeat && _press(event.key);
    }

    Connections {
        target: large.actions
        // The settings would open behind this window.
        function onSettingsRequested() {
            large.closeRequested();
        }
    }

    Timer {
        id: idle
        interval: large.idleTime
    }

    // Also comes without movement, when something changes under a resting pointer.
    HoverHandler {
        onPointChanged: {
            const at = point.position;
            if (at.x !== large._pointer.x || at.y !== large._pointer.y) {
                large._pointer = Qt.point(at.x, at.y);
                large.wake();
            }
        }
    }

    TapHandler {
        onTapped: large.wake()
    }

    Rectangle {
        anchors.fill: parent
        color: large.ground
    }

    // The picture of the widget's view: nothing is loaded twice.
    Image {
        objectName: "largePhoto"
        anchors.fill: parent
        source: large.actions.view ? large.actions.view.shownSource : ""
        fillMode: Image.PreserveAspectFit
        cache: false
        Accessible.role: Accessible.Graphic
        Accessible.name: caption.text
    }

    FocusScope {
        id: chrome
        objectName: "chrome"
        anchors.fill: parent
        // Transparent, not invisible: Tab must still reach the buttons.
        opacity: large.isAwake ? 1 : 0

        Behavior on opacity {
            NumberAnimation {
                duration: Kirigami.Units.longDuration
            }
        }

        PhotoCaption {
            id: caption
            info: large.actions.info
            detail: Sizes.Detail.FULL
            showDateAndPlace: large.actions.settings.showDateAndPlace === true
            showPeople: large.actions.settings.showPeople === true
            bottomRoom: parent.height - bar.y
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        }

        // Declared first: Tab reaches the buttons before the strip.
        PhotoBar {
            id: bar
            actions: large.actions
            pointed: true
            canEnlarge: false
            room: large.width - Kirigami.Units.largeSpacing * 2
            anchors {
                horizontalCenter: parent.horizontalCenter
                bottom: strip.visible ? strip.top : parent.bottom
                bottomMargin: Kirigami.Units.largeSpacing
            }
        }

        PhotoStrip {
            id: strip
            objectName: "strip"
            feed: large.feed
            currentId: large._photoId
            visible: large.actions.canBrowse
            anchors {
                left: parent.left
                right: parent.right
                bottom: parent.bottom
                margins: Kirigami.Units.largeSpacing
            }
            onPicked: function(photoId) { large.actions.show(photoId); }
        }

        // Its own ground: readable on any photo.
        Rectangle {
            anchors.fill: close
            radius: Kirigami.Units.cornerRadius
            color: Kirigami.Theme.backgroundColor
            opacity: 0.85
        }

        PlasmaComponents3.ToolButton {
            id: close
            objectName: "close"
            anchors { top: parent.top; right: parent.right; margins: Kirigami.Units.largeSpacing }
            width: bar.buttonSize
            height: bar.buttonSize
            text: i18n("Close")
            icon.name: "window-close"
            display: PlasmaComponents3.ToolButton.IconOnly
            focusPolicy: Qt.TabFocus
            Accessible.name: text
            Accessible.role: Accessible.Button
            Keys.onReturnPressed: clicked()
            Keys.onEnterPressed: clicked()
            onClicked: large.closeRequested()

            PlasmaComponents3.ToolTip {
                text: close.text
            }
        }
    }

    // A click must not press what nobody sees; it only brings it back.
    MouseArea {
        objectName: "sleeper"
        anchors.fill: parent
        visible: !large.isAwake
        cursorShape: Qt.BlankCursor
        onClicked: large.wake()
    }

    PhotoNotice {
        id: note
        objectName: "notice"
        actions: large.actions
        roomHeight: large.height - Kirigami.Units.largeSpacing * 2
        // Beside the close button.
        room: large.width - (bar.buttonSize + Kirigami.Units.largeSpacing * 2) * 2
        anchors {
            horizontalCenter: parent.horizontalCenter
            top: parent.top
            topMargin: Kirigami.Units.largeSpacing
        }
    }
}
