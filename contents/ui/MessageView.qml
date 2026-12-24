import QtQuick
import QtQuick.Templates as T
import org.kde.kirigami as Kirigami
import org.kde.plasma.components 3.0 as PlasmaComponents3

import "Kante"
import "KantePlasma"
import "ErrorKinds.js" as Errors

/**
 * Says over the widget what is wrong. Photos on screen stay: only what the settings solve covers
 * them, a lost connection or a server error is just noted in the corner. Without a photo there is
 * always something: the message, the running indicator, or both while it tries again.
 *
 * Built from Kante's parts and not its KanteEmptyState: that one has no icon and always shows
 * title, text and action, so nothing of it could give way in a small widget.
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
    // See PhotoFeed.word.
    property string word
    // See PhotoFeed.lostToNewKey.
    property bool lostToNewKey: false
    // On a ground that is not the theme's: the words get the theme's below them, photo or not.
    property bool isBacked: false
    // Taken at the bottom by the buttons on the photo.
    property real lift: 0

    signal settingsRequested()
    signal retryRequested()
    signal showHiddenRequested()

    readonly property int narrowWidth: Kirigami.Units.gridUnit * 12

    // What the photo's caption has to stay clear of: the height the corner note takes at the
    // bottom, or the message over the whole photo.
    readonly property real noteRoom: visible && _offline && note.opacity > 0
        ? note.height + Kirigami.Units.smallSpacing + lift : 0
    readonly property bool covers: visible && _covers

    // A retry by hand empties the feed first: its message stays until the answer is there.
    property string _retried: Errors.ErrorKind.NONE
    readonly property string _problem: problem === Errors.ErrorKind.NONE && loading && !hasPhoto
                                       ? _retried : problem

    readonly property bool _needsSettings: texts.needsSettings(_problem)
    readonly property bool _allHidden: _problem === Errors.ErrorKind.ALL_HIDDEN
    readonly property bool _covers: _problem !== Errors.ErrorKind.NONE && (_needsSettings || !hasPhoto)
    // No photo, and either on its way or without a word yet, e.g. while the first one loads.
    readonly property bool _isBusy: !hasPhoto && (loading || !_covers)
    // Told by the state of the list or after the view gave up. A broken photo is skipped without
    // it, but one without an answer for 30 s counts as a lost connection.
    readonly property bool _offline: hasPhoto && Errors.isOutage(_problem)

    // The sentence says what to do, so it stays longest: where there is too little room, first the
    // icon goes, then the heading. Each shows only without a word broken apart.
    readonly property real _room: height - 2 * Kirigami.Units.smallSpacing
    // What the button leaves; each thing above it takes its height and one spacing.
    readonly property real _free: _room - button.implicitHeight
    readonly property real _headingTakes: heading.implicitHeight + content.spacing
    readonly property real _sentenceTakes: sentence.implicitHeight + content.spacing
    readonly property bool _wideHeading: _wordsFit(heading)
    readonly property bool _wideSentence: _wordsFit(sentence)
    readonly property bool _fitsSentence: _wideSentence && _sentenceTakes <= _free
    readonly property real _shownSentence: _fitsSentence ? _sentenceTakes : 0
    readonly property bool _fitsHeading: _wideHeading && _headingTakes <= _free - _shownSentence
    readonly property bool _hasWords: _fitsHeading || _fitsSentence
    readonly property real _iconRoom: _free - _shownSentence - (_fitsHeading ? _headingTakes : 0)
                                      - content.spacing
    // Beside words only in full size, and not while one of them had to go for lack of height.
    readonly property bool _fitsIcon: !_hasWords ? _iconRoom >= Kirigami.Units.iconSizes.small
        : (_fitsHeading || !_wideHeading) && (_fitsSentence || !_wideSentence)
          && _iconRoom >= Kirigami.Units.iconSizes.huge
    // Whole words only, else the corner note is its icon.
    readonly property bool _fitsNoteText: _wordsFit(noteText)
        && noteText.implicitHeight + 4 * Kirigami.Units.smallSpacing <= height

    // Later: the key can arrive within the call, between two states of loading.
    onLoadingChanged: Qt.callLater(_forgetRetried)

    function _forgetRetried() {
        if (!loading) {
            _retried = Errors.ErrorKind.NONE;
        }
    }

    // With word wrap a text is wider than its label only where one word is. Qt gives the width
    // of the text in whole pixels, the label may have half ones.
    function _wordsFit(label) {
        return label.contentWidth <= Math.ceil(label.width);
    }

    ErrorTexts {
        id: texts
    }

    // Keeps the message readable on a photo: opaque, framed as Kante's empty state.
    Rectangle {
        anchors.fill: content
        anchors.margins: -Kirigami.Units.smallSpacing
        visible: content.visible && (view.hasPhoto || view.isBacked)
        color: KanteStyle.backgroundColor
        border.width: KanteStyle.borderWidth
        border.color: KanteStyle.frameColor
    }

    Column {
        id: content
        anchors.centerIn: parent
        width: parent.width - 2 * Math.min(Kirigami.Units.gridUnit, parent.width / 20)
        spacing: Kirigami.Units.smallSpacing
        visible: view._covers

        Accessible.role: Accessible.AlertMessage
        Accessible.name: i18n("%1. %2", heading.text, sentence.text)

        Kirigami.Icon {
            id: icon
            objectName: "icon"
            anchors.horizontalCenter: parent.horizontalCenter
            // Never wider than the view, never taller than the room the words leave.
            width: Math.min(Kirigami.Units.iconSizes.huge, view.width,
                            view._hasWords ? Kirigami.Units.iconSizes.huge : view._iconRoom)
            height: width
            source: texts.icon(view._problem)
            visible: view._fitsIcon
        }

        KantePlasmaHeading {
            id: heading
            objectName: "heading"
            width: parent.width
            level: 3
            font.weight: Font.Bold
            text: texts.title(view._problem)
            wrapMode: Text.WordWrap
            horizontalAlignment: Text.AlignHCenter
            visible: view._fitsHeading
        }

        PlasmaComponents3.Label {
            id: sentence
            objectName: "sentence"
            width: parent.width
            // The picture search has its own way out; the rest of an outage is the key's matter.
            text: view.lostToNewKey && Errors.isOutage(view._problem)
                  && view._problem !== Errors.ErrorKind.SEARCH_AWAY
                  ? texts.lostToNewKey() : texts.sentence(view._problem, view.word)
            // The own word as typed, not as markup
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            horizontalAlignment: Text.AlignHCenter
            visible: view._fitsSentence
        }

        KantePlasmaButton {
            id: button
            objectName: "button"
            anchors.horizontalCenter: parent.horizontalCenter
            // In a narrow widget the text needs the room of the icon and of the margins.
            width: Math.min(implicitWidth, view.width)
            height: Math.min(implicitHeight, view.height)
            display: {
                // Long words would be cut: the icon says more than half a sentence.
                if (wordButton.implicitWidth > view.width) {
                    return T.AbstractButton.IconOnly;
                }
                return view.width < view.narrowWidth ? T.AbstractButton.TextOnly
                                                     : T.AbstractButton.TextBesideIcon;
            }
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
            // Also told where the sentence has no room.
            Accessible.description: sentence.text
            PlasmaComponents3.ToolTip {
                objectName: "buttonTip"
                // A tooltip reads markup: a space of no width after "<" keeps it plain text.
                text: sentence.visible ? button.text
                                       : (i18n("%1. %2", heading.text, sentence.text) + "\n" + button.text)
                                         .replace(/</g, "<\u200B")
                visible: button.hovered
                         && (!sentence.visible || button.display === T.AbstractButton.IconOnly)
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
                view._retried = view._problem;
                view.retryRequested();
            }
        }
    }

    // In the middle; beside the button while the message stays.
    PlasmaComponents3.BusyIndicator {
        id: busy
        objectName: "busy"
        visible: view._isBusy
        Accessible.name: i18n("Connecting…")
        width: view._covers ? button.height
                            : Math.min(Kirigami.Units.iconSizes.huge, view.width, view.height)
        height: width
        x: view._covers ? Math.min(content.x + button.x + button.width, view.width - width)
                        : (view.width - width) / 2
        y: view._covers ? content.y + button.y : (view.height - height) / 2
    }

    // What the button would need with its words.
    KantePlasmaButton {
        id: wordButton
        visible: false
        text: button.text
        icon.name: button.icon.name
    }

    // As the other notes on the photo: Kante's floating card with the theme's text.
    Item {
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

        Accessible.role: Accessible.StaticText
        Accessible.name: noteText.text

        KanteFloatingCard {
            anchors.fill: parent
        }

        Row {
            id: noteRow
            anchors.centerIn: parent
            spacing: Kirigami.Units.smallSpacing

            Kirigami.Icon {
                id: noteIcon
                anchors.verticalCenter: parent.verticalCenter
                width: Kirigami.Units.iconSizes.small
                height: width
                source: texts.icon(view._problem)
                isMask: true
                color: KanteStyle.textColor
            }

            PlasmaComponents3.Label {
                id: noteText
                objectName: "noteText"
                visible: view._fitsNoteText
                width: Math.min(implicitWidth, view.width - noteIcon.width - noteRow.spacing
                                               - 4 * Kirigami.Units.smallSpacing)
                text: texts.title(view._problem)
                wrapMode: Text.WordWrap
                color: KanteStyle.textColor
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
