import QtQuick
import QtQuick.Templates as T
import org.kde.kirigami as Kirigami
import org.kde.plasma.components 3.0 as PlasmaComponents3

/**
 * A short note on the photo that goes away by itself, after hiding a photo with "Undo". It never
 * leaves the widget:
 *
 *   [Text  (Undo)]  ->  [ Text ]  ->  [(Undo)]        a text alone wraps, then ends with "…"
 *                       [(Undo)]
 */
Rectangle {
    id: note

    required property var actions
    // The most the note may take.
    property real room: 0
    property real roomHeight: 0
    property int duration: 8000
    readonly property bool offersUndo: _notice === PhotoActions.Notice.HIDDEN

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

    readonly property real _pad: Kirigami.Units.largeSpacing
    readonly property real _gap: Kirigami.Units.largeSpacing
    readonly property real _inner: room - _pad * 2
    readonly property real _innerHeight: roomHeight - _pad * 2
    // Too narrow for the word on the button: only its icon.
    readonly property bool _iconOnly: wordButton.implicitWidth > _inner
    readonly property real _buttonWidth: offersUndo ? Math.min(undo.implicitWidth, _inner) : 0
    readonly property real _buttonHeight: offersUndo ? undo.implicitHeight : 0
    readonly property bool _beside: offersUndo && oneLine.implicitWidth + _gap + _buttonWidth <= _inner
    // Too low for both: the button says enough.
    readonly property bool _showsText: !offersUndo || _beside
                                       || wrapped.implicitHeight + _gap + _buttonHeight <= _innerHeight
    readonly property real _textWidth: _showsText ? Math.min(oneLine.implicitWidth, _inner) : 0
    readonly property real _textHeight: _showsText ? Math.min(wrapped.implicitHeight, _innerHeight) : 0

    visible: false
    width: _pad * 2 + (_beside ? _textWidth + _gap + _buttonWidth : Math.max(_textWidth, _buttonWidth))
    height: _pad * 2 + (_beside ? Math.max(_textHeight, _buttonHeight)
                                : _textHeight + _buttonHeight + (_showsText && offersUndo ? _gap : 0))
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

    // What the text and the button would need, to choose how they lie.
    PlasmaComponents3.Label {
        id: oneLine
        visible: false
        text: note._text
    }

    PlasmaComponents3.Label {
        id: wrapped
        visible: false
        width: note._inner
        text: note._text
        wrapMode: Text.Wrap
    }

    PlasmaComponents3.Button {
        id: wordButton
        visible: false
        text: undo.text
        icon.name: undo.icon.name
    }

    Item {
        anchors.fill: parent
        anchors.margins: note._pad

        PlasmaComponents3.Label {
            objectName: "noticeText"
            visible: note._showsText
            width: note._textWidth
            height: note._textHeight
            x: note._beside ? 0 : (parent.width - width) / 2
            y: note._beside ? (parent.height - height) / 2 : 0
            text: note._text
            wrapMode: Text.Wrap
            elide: Text.ElideRight
            Accessible.role: Accessible.AlertMessage
            Accessible.name: note._text
        }

        PlasmaComponents3.Button {
            id: undo
            objectName: "undo"
            visible: note.offersUndo
            width: note._buttonWidth
            x: note._beside ? parent.width - width : (parent.width - width) / 2
            y: note._beside ? (parent.height - height) / 2 : parent.height - height
            text: i18n("Undo")
            icon.name: "edit-undo"
            display: note._iconOnly ? T.AbstractButton.IconOnly : T.AbstractButton.TextBesideIcon
            // A click with the mouse must not keep the note.
            focusPolicy: Qt.TabFocus
            Accessible.name: text
            // Also heard where the note has no room for its text.
            Accessible.description: note._text
            Keys.onReturnPressed: undo.clicked()
            Keys.onEnterPressed: undo.clicked()
            onClicked: {
                note.actions.undo();
                note.visible = false;
            }

            PlasmaComponents3.ToolTip {
                text: undo.text
                visible: undo.hovered && note._iconOnly
            }
        }
    }
}
