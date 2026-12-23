import QtQuick
import QtQuick.Templates as T
import org.kde.kirigami as Kirigami
import org.kde.plasma.components 3.0 as PlasmaComponents3

import "ErrorKinds.js" as Errors

/**
 * Says over the widget what is wrong. Photos on screen stay: only what the settings solve covers
 * them, a lost connection or a server error is just noted in the corner.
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
    // Taken at the bottom by the buttons on the photo.
    property real lift: 0

    signal settingsRequested()
    signal retryRequested()
    signal showHiddenRequested()

    // Dark ground and light text read on every photo, whatever the theme.
    readonly property color noteBackground: "#b0000000"
    readonly property color noteForeground: "white"
    readonly property int narrowWidth: Kirigami.Units.gridUnit * 12

    // What the photo's caption has to stay clear of: the height the corner note takes at the
    // bottom, or the message over the whole photo.
    readonly property real noteRoom: visible && _offline && note.opacity > 0
        ? note.height + Kirigami.Units.smallSpacing + lift : 0
    readonly property bool covers: visible && _covers

    readonly property bool _needsSettings: texts.needsSettings(problem)
    readonly property bool _allHidden: problem === Errors.ErrorKind.ALL_HIDDEN
    readonly property bool _covers: problem !== Errors.ErrorKind.NONE
                                    && (_needsSettings || (!hasPhoto && !loading))
    // Told by the state of the list or after the view gave up. A broken photo is skipped without
    // it, but one without an answer for 30 s counts as a lost connection.
    readonly property bool _offline: hasPhoto && Errors.isOutage(problem)

    // Too low for everything, the words stay as long as they can: first the icon goes, then the
    // sentence, then the heading, and the icon comes back where there is room.
    readonly property real _room: height - 2 * Kirigami.Units.smallSpacing
    readonly property real _core: heading.implicitHeight + button.implicitHeight + content.spacing
    readonly property real _text: sentence.implicitHeight + content.spacing
    // Never broken inside a word.
    readonly property bool _fitsHeading: heading.contentWidth <= heading.width && _core <= _room
    readonly property bool _fitsSentence: _fitsHeading && _core + _text <= _room
    // The room the icon may take instead of the words.
    readonly property real _iconRoom: _room - button.implicitHeight - content.spacing
    readonly property bool _fitsIcon: _fitsHeading
        ? _core + _text + icon.height + content.spacing <= _room : _iconRoom >= Kirigami.Units.iconSizes.small
    // Whole words only, else the corner note is its icon.
    readonly property bool _fitsNoteText: noteText.contentWidth <= noteText.width
        && noteText.implicitHeight + 4 * Kirigami.Units.smallSpacing <= height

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
            objectName: "icon"
            anchors.horizontalCenter: parent.horizontalCenter
            // Never wider than the view, never taller than the room the words leave.
            width: Math.min(Kirigami.Units.iconSizes.huge, view.width,
                            view._fitsHeading ? Kirigami.Units.iconSizes.huge : view._iconRoom)
            height: width
            source: texts.icon(view.problem)
            visible: view._fitsIcon
        }

        Kirigami.Heading {
            id: heading
            objectName: "heading"
            width: parent.width
            level: 3
            font.weight: Font.Bold
            text: texts.title(view.problem)
            wrapMode: Text.WordWrap
            horizontalAlignment: Text.AlignHCenter
            visible: view._fitsHeading
        }

        PlasmaComponents3.Label {
            id: sentence
            objectName: "sentence"
            width: parent.width
            text: texts.sentence(view.problem)
            wrapMode: Text.Wrap
            horizontalAlignment: Text.AlignHCenter
            visible: view._fitsSentence
        }

        PlasmaComponents3.Button {
            id: button
            objectName: "button"
            anchors.horizontalCenter: parent.horizontalCenter
            // In a narrow widget the text needs the room of the icon and of the margins.
            width: Math.min(implicitWidth, view.width)
            display: {
                // Long words would be cut: the icon says more than half a sentence.
                if (wordButton.implicitWidth > view.width) {
                    return T.AbstractButton.IconOnly;
                }
                return view.width < view.narrowWidth ? T.AbstractButton.TextOnly
                                                     : T.AbstractButton.TextBesideIcon;
            }
            Keys.onReturnPressed: clicked()
            Keys.onEnterPressed: clicked()
            icon.name: {
                if (view._allHidden) {
                    return "view-visible";
                }
                return view._needsSettings ? "configure" : "view-refresh";
            }
            text: {
                if (view._allHidden) {
                    return i18n("Show hidden photos again");
                }
                return view._needsSettings ? i18n("Open settings") : i18n("Try again");
            }
            Accessible.name: text
            PlasmaComponents3.ToolTip {
                text: button.text
                visible: button.hovered && button.display === T.AbstractButton.IconOnly
            }
            onClicked: {
                if (view._allHidden) {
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

    // What the button would need with its words.
    PlasmaComponents3.Button {
        id: wordButton
        visible: false
        text: button.text
        icon.name: button.icon.name
    }

    Rectangle {
        id: note
        objectName: "cornerNote"
        anchors {
            right: parent.right
            bottom: parent.bottom
            margins: Kirigami.Units.smallSpacing
            bottomMargin: Kirigami.Units.smallSpacing + view.lift
        }
        width: noteRow.width + 2 * Kirigami.Units.smallSpacing
        height: noteRow.height + 2 * Kirigami.Units.smallSpacing
        visible: view._offline
        // Above the buttons; where the widget is too low for both, they go first.
        opacity: view.lift === 0 || height + view.lift + 2 * Kirigami.Units.smallSpacing <= view.height ? 1 : 0
        radius: Kirigami.Units.cornerRadius
        color: view.noteBackground

        Accessible.role: Accessible.StaticText
        Accessible.name: noteText.text

        Row {
            id: noteRow
            anchors.centerIn: parent
            spacing: Kirigami.Units.smallSpacing

            Kirigami.Icon {
                id: noteIcon
                anchors.verticalCenter: parent.verticalCenter
                width: Kirigami.Units.iconSizes.small
                height: width
                source: texts.icon(view.problem)
                isMask: true
                color: view.noteForeground
            }

            PlasmaComponents3.Label {
                id: noteText
                objectName: "noteText"
                visible: view._fitsNoteText
                width: Math.min(implicitWidth, view.width - noteIcon.width - noteRow.spacing
                                               - 4 * Kirigami.Units.smallSpacing)
                text: texts.title(view.problem)
                wrapMode: Text.WordWrap
                color: view.noteForeground
            }
        }

        HoverHandler {
            id: noteHover
        }

        PlasmaComponents3.ToolTip {
            objectName: "noteTip"
            text: noteText.text
            visible: noteHover.hovered && !noteText.visible
        }
    }
}
