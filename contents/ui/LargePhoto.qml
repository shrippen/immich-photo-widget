import QtQuick
import org.kde.kirigami as Kirigami
import org.kde.plasma.components 3.0 as PlasmaComponents3

import "Kante"
import "Sizes.js" as Sizes

/**
 * The photo of the widget, whole and large, with its buttons around it. It shows what the view of
 * the widget shows and browses that one; what lies on it leaves while nothing moves.
 *
 * What is wrong is said as on the widget: see MessageView.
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
    // WidgetState: what is wrong and whether something is on its way.
    required property var widgetState

    signal closeRequested()

    // Without movement the buttons and the pointer leave after this long.
    property int idleTime: 3000
    // A button with the keyboard focus keeps them, and so do a message over everything and a
    // missing photo: the way out must be seen.
    readonly property bool isAwake: idle.running || chrome.activeFocus || close.activeFocus
                                    || message.covers || !message.hasPhoto

    readonly property string _photoId: actions.photoId
    property point _pointer: Qt.point(-1, -1)

    function wake() {
        idle.restart();
    }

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
                // As in KDE's viewers: right to left, the left arrow leads on.
                const onward = large.LayoutMirroring.enabled ? Qt.Key_Left : Qt.Key_Right;
                key === onward ? actions.next() : actions.back();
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
        watch.keyPressed();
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
        // The widget is set up again: there is nothing left to show large.
        function onIsSettingUpChanged() {
            if (large.actions.isSettingUp) {
                large.closeRequested();
            }
        }
    }

    KeyWatch {
        id: watch
        objectName: "keyWatch"
        actions: large.actions
        area: large
        photo: picture
        // H and Del mean the photo that was told.
        turns: KeyWatch.Turns.TOLD
        // Without a caption another photo is news, too; the caption itself comes a moment later.
        spoken: caption.spoken || (large.actions.info ? i18n("Photo") : "")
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
        // Dark, whatever the theme: the photo counts.
        color: KanteStyle.stageColor
    }

    // The picture of the widget's view: nothing is loaded twice.
    Image {
        id: picture
        objectName: "largePhoto"
        anchors.fill: parent
        // Told when the view opens; its keys go on to the view.
        focus: true
        source: large.actions.view ? large.actions.view.shownSource : ""
        fillMode: Image.PreserveAspectFit
        cache: false
        Accessible.role: Accessible.Graphic
        // Without date and place to tell, it is at least called a photo.
        Accessible.name: caption.spoken || i18n("Photo")
        Accessible.ignored: String(source) === ""
    }

    PauseMark {
        objectName: "pauseMark"
        actions: large.actions
        opacity: message.covers ? 0 : 1
        anchors { left: parent.left; top: parent.top; margins: Kirigami.Units.largeSpacing }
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
            // Here is room for it, and who asks why this photo is here looks closer.
            showAlbum: true
            bottomRoom: parent.height - bar.y
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        }

        // Declared first: Tab reaches the buttons before the strip.
        PhotoBar {
            id: bar
            actions: large.actions
            pointed: true
            canEnlarge: false
            covered: message.covers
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
            anchorId: large.actions.anchorId
            visible: large.actions.canBrowse
            anchors {
                left: parent.left
                right: parent.right
                bottom: parent.bottom
                margins: Kirigami.Units.largeSpacing
            }
            onPicked: function(photoId) { large.actions.show(photoId); }
        }
    }

    // The way out: it stays while a message is up.
    Item {
        id: closer
        objectName: "closer"
        anchors { top: parent.top; right: parent.right; margins: Kirigami.Units.largeSpacing }
        width: bar.buttonSize
        height: bar.buttonSize
        // Above the sleeper only while the note keeps it: else a click must not press it unseen.
        z: message.noteRoom > 0 ? 1 : 0
        opacity: large.isAwake || message.noteRoom > 0 ? 1 : 0

        Behavior on opacity {
            NumberAnimation {
                duration: Kirigami.Units.longDuration
            }
        }

        KanteOverlayButton {
            id: close
            objectName: "close"
            anchors.fill: parent
            // Its own dark ground: readable on any photo.
            minHeight: bar.buttonSize
            text: i18n("Close")
            focusPolicy: Qt.TabFocus
            onClicked: large.closeRequested()

            sign: Component {
                Kirigami.Icon {
                    width: Kirigami.Units.iconSizes.smallMedium
                    height: width
                    source: "window-close"
                    isMask: true
                }
            }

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

    MessageView {
        id: message
        objectName: "message"
        anchors.fill: parent
        // "Undo" first, as on the widget.
        visible: !(note.visible && note.offersUndo)
        problem: large.widgetState.error
        hasPhoto: large.actions.hasPhoto && large.feed.photos.length > 0
        loading: large.widgetState.status === WidgetState.Status.LOADING
        word: large.feed.word || ""
        isBacked: true
        lostToNewKey: large.feed.lostToNewKey === true
        lift: large.isAwake ? large.height - bar.y : 0
        onSettingsRequested: large.actions.openSettings()
        onRetryRequested: large.widgetState.retry()
        onShowHiddenRequested: large.actions.showHidden()
    }

    PhotoNotice {
        id: note
        objectName: "notice"
        actions: large.actions
        roomHeight: large.height - Kirigami.Units.largeSpacing * 2
        // Beside the close button.
        room: large.width - (close.width + Kirigami.Units.largeSpacing * 2) * 2
        anchors {
            horizontalCenter: parent.horizontalCenter
            top: parent.top
            topMargin: Kirigami.Units.largeSpacing
        }
    }
}
