import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components 3.0 as PlasmaComponents3

/** A short note on the photo that goes away by itself, after hiding a photo with "Undo". */
Rectangle {
    id: note

    required property var actions
    // The width there is for the note.
    property real room: 0
    property int duration: 8000

    property int _notice: PhotoActions.Notice.HIDDEN
    readonly property string _text: {
        switch (_notice) {
        case PhotoActions.Notice.NOT_ALLOWED:
            return i18n("The API key may not change photos.");
        case PhotoActions.Notice.NOT_OWN:
            return i18n("Only your own photos can be favorites.");
        case PhotoActions.Notice.FAILED:
            return i18n("That did not work. Please try again later.");
        default:
            return i18n("This photo is no longer shown.");
        }
    }

    visible: false
    width: Math.min(room, row.implicitWidth + Kirigami.Units.largeSpacing * 2)
    height: row.implicitHeight + Kirigami.Units.largeSpacing * 2
    radius: Kirigami.Units.cornerRadius
    color: Kirigami.Theme.backgroundColor

    Connections {
        target: note.actions
        function onNoticed(notice) {
            note._notice = notice;
            note.visible = true;
            timer.restart();
        }
    }

    // Stays while somebody is about to press "Undo".
    HoverHandler {
        id: hover
    }

    Timer {
        id: timer
        interval: note.duration
        running: false
        onTriggered: {
            if (hover.hovered || undo.activeFocus) {
                restart();
                return;
            }
            note.visible = false;
        }
    }

    RowLayout {
        id: row
        anchors.fill: parent
        anchors.margins: Kirigami.Units.largeSpacing
        spacing: Kirigami.Units.largeSpacing

        PlasmaComponents3.Label {
            objectName: "noticeText"
            Layout.fillWidth: true
            text: note._text
            wrapMode: Text.Wrap
            Accessible.role: Accessible.AlertMessage
            Accessible.name: text
        }

        PlasmaComponents3.Button {
            id: undo
            objectName: "undo"
            visible: note._notice === PhotoActions.Notice.HIDDEN
            text: i18n("Undo")
            icon.name: "edit-undo"
            // A click with the mouse must not keep the note.
            focusPolicy: Qt.TabFocus
            Keys.onReturnPressed: undo.clicked()
            Keys.onEnterPressed: undo.clicked()
            onClicked: {
                note.actions.undo();
                note.visible = false;
            }
        }
    }
}
