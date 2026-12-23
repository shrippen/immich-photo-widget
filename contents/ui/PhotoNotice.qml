import QtQuick
import QtQuick.Templates as T
import org.kde.kirigami as Kirigami
import org.kde.plasma.components 3.0 as PlasmaComponents3

/**
 * A short note on the photo that goes away by itself. Some have a button: "Undo" after hiding a
 * photo, one that leads to the settings when the key may not change photos. It never leaves the widget:
 *
 *   [Text  (Button)]  ->  [  Text  ]  ->  [(Button)]     a text alone wraps, then ends with "…"
 *                         [(Button)]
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
            return i18n("Your key may not change photos. The settings show which permission is missing.");
        case PhotoActions.Notice.NOT_OWN:
            return i18n("Only your own photos can be favorites.");
        case PhotoActions.Notice.FAILED:
            return i18n("That did not work. Please try again later.");
        default:
            return i18n("This photo is no longer shown.");
        }
    }

    readonly property bool _roomForBoth: oneLine.implicitWidth + _gap + button.implicitWidth <= _inner
                                         || wrapped.implicitHeight + _gap + button.implicitHeight
                                            <= _innerHeight
    // "Open settings" only helps next to its sentence; "Undo" says enough on its own.
    readonly property bool _hasButton: offersUndo
                                       || _notice === PhotoActions.Notice.NOT_ALLOWED && _roomForBoth
    readonly property real _pad: Kirigami.Units.largeSpacing
    readonly property real _gap: Kirigami.Units.largeSpacing
    readonly property real _inner: room - _pad * 2
    readonly property real _innerHeight: roomHeight - _pad * 2
    // Too narrow for the word on the button: only its icon.
    readonly property bool _iconOnly: wordButton.implicitWidth > _inner
    readonly property real _buttonWidth: _hasButton ? Math.min(button.implicitWidth, _inner) : 0
    readonly property real _buttonHeight: _hasButton ? button.implicitHeight : 0
    readonly property bool _beside: _hasButton && oneLine.implicitWidth + _gap + _buttonWidth <= _inner
    // Too low for both: the button says enough.
    readonly property bool _showsText: !_hasButton || _beside
                                       || wrapped.implicitHeight + _gap + _buttonHeight <= _innerHeight
    readonly property real _textWidth: _showsText ? Math.min(oneLine.implicitWidth, _inner) : 0
    readonly property real _textHeight: _showsText ? Math.min(wrapped.implicitHeight, _innerHeight) : 0

    visible: false
    width: _pad * 2 + (_beside ? _textWidth + _gap + _buttonWidth : Math.max(_textWidth, _buttonWidth))
    height: _pad * 2 + (_beside ? Math.max(_textHeight, _buttonHeight)
                                : _textHeight + _buttonHeight + (_showsText && _hasButton ? _gap : 0))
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
            if (hover.hovered || button.activeFocus) {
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
        text: button.text
        icon.name: button.icon.name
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
            id: button
            objectName: "noticeButton"
            visible: note._hasButton
            width: note._buttonWidth
            x: note._beside ? parent.width - width : (parent.width - width) / 2
            y: note._beside ? (parent.height - height) / 2 : parent.height - height
            text: note.offersUndo ? i18n("Undo") : i18n("Open settings")
            icon.name: note.offersUndo ? "edit-undo" : "configure"
            display: note._iconOnly ? T.AbstractButton.IconOnly : T.AbstractButton.TextBesideIcon
            // A click with the mouse must not keep the note.
            focusPolicy: Qt.TabFocus
            Accessible.name: text
            // Also heard where the note has no room for its text.
            Accessible.description: note._text
            Keys.onReturnPressed: button.clicked()
            Keys.onEnterPressed: button.clicked()
            onClicked: {
                note.visible = false;
                if (note.offersUndo) {
                    note.actions.undo();
                    return;
                }
                note.actions.openSettings();
            }

            PlasmaComponents3.ToolTip {
                text: button.text
                visible: button.hovered && note._iconOnly
            }
        }
    }
}
