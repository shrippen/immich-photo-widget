import QtQuick
import QtQuick.Templates as T
import org.kde.kirigami as Kirigami
import org.kde.plasma.components 3.0 as PlasmaComponents3

import "ErrorKinds.js" as Errors

/**
 * Says over the widget what is wrong. Photos on screen stay: only what the settings solve covers
 * them, a lost connection is just noted in the corner.
 *
 *   +----------------+      +----------------+
 *   |     (icon)     |      |                |
 *   |    Heading     |      |     photo      |
 *   |  One sentence. |      |                |
 *   |    [Button]    |      |  [x No conn.]  |
 *   +----------------+      +----------------+
 */
Item {
    id: view

    property string problem: Errors.ErrorKind.NONE
    property bool hasPhoto: false
    property bool loading: false
    // The list is empty only because every photo in it was hidden.
    property bool allHidden: false

    signal settingsRequested()
    signal retryRequested()
    signal showHiddenRequested()

    // Dark ground and light text read on every photo, whatever the theme.
    readonly property color noteBackground: "#b0000000"
    readonly property color noteForeground: "white"
    readonly property int narrowWidth: Kirigami.Units.gridUnit * 12

    // The height the note in the corner takes from the photo's caption.
    readonly property real noteRoom: _offline ? note.height + Kirigami.Units.smallSpacing : 0

    readonly property bool _needsSettings: texts.needsSettings(problem)
    // Trying again would not help then.
    readonly property bool _unhides: allHidden && problem === Errors.ErrorKind.EMPTY
    readonly property bool _covers: problem !== Errors.ErrorKind.NONE
                                    && (_needsSettings || (!hasPhoto && !loading))
    // Told by the state of the list or after the view gave up, never for a single broken photo.
    readonly property bool _offline: hasPhoto && (problem === Errors.ErrorKind.UNREACHABLE
                                                  || problem === Errors.ErrorKind.SERVER)

    // Too small for everything: first the icon goes, then the sentence.
    readonly property real _room: height - 2 * Kirigami.Units.smallSpacing
    readonly property real _core: heading.implicitHeight + button.implicitHeight + content.spacing
    readonly property real _text: sentence.implicitHeight + content.spacing
    readonly property bool _fitsSentence: _core + _text <= _room
    readonly property bool _fitsIcon: _core + _text + icon.height + content.spacing <= _room

    ErrorTexts {
        id: texts
    }

    // Keeps the message readable on a photo.
    Rectangle {
        anchors.fill: content
        anchors.margins: -Kirigami.Units.smallSpacing
        visible: content.visible && view.hasPhoto
        radius: Kirigami.Units.cornerRadius
        color: Kirigami.Theme.backgroundColor
    }

    Column {
        id: content
        anchors.centerIn: parent
        width: parent.width - 2 * Math.min(Kirigami.Units.gridUnit, parent.width / 20)
        spacing: Kirigami.Units.smallSpacing
        visible: view._covers

        Accessible.role: Accessible.AlertMessage
        Accessible.name: heading.text + ". " + sentence.text

        Kirigami.Icon {
            id: icon
            anchors.horizontalCenter: parent.horizontalCenter
            width: Kirigami.Units.iconSizes.huge
            height: width
            source: texts.icon(view.problem)
            visible: view._fitsIcon
        }

        Kirigami.Heading {
            id: heading
            width: parent.width
            level: 3
            font.weight: Font.Bold
            text: texts.title(view.problem)
            wrapMode: Text.Wrap
            horizontalAlignment: Text.AlignHCenter
        }

        PlasmaComponents3.Label {
            id: sentence
            width: parent.width
            text: texts.sentence(view.problem)
            wrapMode: Text.Wrap
            horizontalAlignment: Text.AlignHCenter
            visible: view._fitsSentence
        }

        PlasmaComponents3.Button {
            id: button
            anchors.horizontalCenter: parent.horizontalCenter
            // In a narrow widget the text needs the room of the icon and of the margins.
            width: Math.min(implicitWidth, view.width)
            display: view.width < view.narrowWidth ? T.AbstractButton.TextOnly
                                                   : T.AbstractButton.TextBesideIcon
            Keys.onReturnPressed: clicked()
            Keys.onEnterPressed: clicked()
            icon.name: view._needsSettings ? "configure" : view._unhides ? "view-visible" : "view-refresh"
            text: view._needsSettings ? i18n("Open settings")
                : view._unhides ? i18n("Show hidden photos again") : i18n("Try again")
            onClicked: {
                if (view._unhides) {
                    view.showHiddenRequested();
                    return;
                }
                if (view._needsSettings) {
                    view.settingsRequested();
                    return;
                }
                view.retryRequested();
            }
        }
    }

    Rectangle {
        id: note
        anchors {
            right: parent.right
            bottom: parent.bottom
            margins: Kirigami.Units.smallSpacing
        }
        width: noteRow.width + 2 * Kirigami.Units.smallSpacing
        height: noteRow.height + 2 * Kirigami.Units.smallSpacing
        visible: view._offline
        radius: Kirigami.Units.cornerRadius
        color: view.noteBackground

        Accessible.role: Accessible.StaticText
        Accessible.name: noteText.text

        Row {
            id: noteRow
            anchors.centerIn: parent
            spacing: Kirigami.Units.smallSpacing

            Kirigami.Icon {
                anchors.verticalCenter: parent.verticalCenter
                width: Kirigami.Units.iconSizes.small
                height: width
                source: texts.icon(Errors.ErrorKind.UNREACHABLE)
                isMask: true
                color: view.noteForeground
            }

            PlasmaComponents3.Label {
                id: noteText
                text: texts.title(Errors.ErrorKind.UNREACHABLE)
                color: view.noteForeground
            }
        }
    }
}
