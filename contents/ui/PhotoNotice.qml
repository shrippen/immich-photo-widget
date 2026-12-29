import QtQuick
import QtQuick.Templates as T
import org.kde.kirigami as Kirigami
import org.kde.plasma.components 3.0 as PlasmaComponents3

import "Kante"
import "KantePlasma"

/**
 * A short note on the photo that goes away by itself. Some have a button: "Undo" after hiding a
 * photo, one that leads to the settings when the key may not change photos. It never leaves the widget:
 *
 *   callout  ->  [Text  (Button)]  ->  [  Text  ]  ->  [(Button)]     a text alone wraps, then "…"
 *   [i Text  ]                         [(Button)]
 *   [  (Btn) ]   where there is room for Kante's callout, else the tighter forms
 */
Item {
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
        case PhotoActions.Notice.SHOWN:
            return i18n("Hidden photos are shown again.");
        default:
            return i18n("This photo is no longer shown.");
        }
    }

    // With the way back once the note is gone, where the callout has room for it.
    readonly property string _longText: offersUndo
        ? i18n("This photo is no longer shown. Right-click the widget to show hidden photos again.") : _text
    readonly property string _calloutText: longGauge.implicitHeight <= roomHeight ? _longText : _text

    // Which form it takes hangs on sizes that the form does not change, else it would flip for
    // ever: the gauges, wordButton and iconButton, never what is on screen.
    readonly property bool _isInfo: [PhotoActions.Notice.HIDDEN, PhotoActions.Notice.SHOWN,
                                     PhotoActions.Notice.NOT_OWN].includes(_notice)
    readonly property bool _wantsButton: offersUndo || _notice === PhotoActions.Notice.NOT_ALLOWED
    // Kante's callout needs this much width, and the height its text and button take there.
    // What a callout takes beside its button: margins and sign.
    readonly property real _aside: KanteStyle.unit(64)
    readonly property real _buttonTakes: _wantsButton ? wordButton.implicitWidth + _aside : 0
    // Wider than usual where a large font or a long word needs it.
    readonly property real _calloutWidth: Math.min(room, Math.max(KanteStyle.unit(320), _buttonTakes))
    readonly property bool _isRoomy: room >= Math.max(KanteStyle.unit(240), _buttonTakes)
        && (_wantsButton ? fullGauge.implicitHeight : bareGauge.implicitHeight) <= roomHeight
    // The button as it is where the callout does not fit.
    readonly property Item _tightButton: wordButton.implicitWidth > _inner ? iconButton : wordButton
    readonly property bool _roomForBoth: oneLine.implicitWidth + _gap + _tightButton.implicitWidth <= _inner
                                         || wrapped.implicitHeight + _gap + _tightButton.implicitHeight
                                            <= _innerHeight
    // "Open settings" only helps next to its sentence; "Undo" says enough on its own.
    readonly property bool _hasButton: offersUndo || _wantsButton && (_isRoomy || _roomForBoth)
    readonly property real _pad: Kirigami.Units.largeSpacing
    readonly property real _gap: Kirigami.Units.largeSpacing
    readonly property real _inner: room - _pad * 2
    readonly property real _innerHeight: roomHeight - _pad * 2
    // Too narrow for the word on the button: only its icon.
    readonly property bool _iconOnly: !_isRoomy && wordButton.implicitWidth > _inner
    readonly property real _buttonWidth: _hasButton ? Math.min(button.implicitWidth, _inner) : 0
    readonly property real _buttonHeight: _hasButton ? button.implicitHeight : 0
    readonly property bool _beside: _hasButton && oneLine.implicitWidth + _gap + _buttonWidth <= _inner
    // Too low for both: the button says enough.
    readonly property bool _showsText: !_hasButton || _beside
                                       || wrapped.implicitHeight + _gap + _buttonHeight <= _innerHeight
    readonly property real _textWidth: _showsText ? Math.min(oneLine.implicitWidth, _inner) : 0
    readonly property real _textHeight: _showsText ? Math.min(wrapped.implicitHeight, _innerHeight) : 0

    visible: false
    width: _isRoomy ? _calloutWidth : _pad * 2 + (_beside ? _textWidth + _gap + _buttonWidth : Math.max(_textWidth, _buttonWidth))
    height: _isRoomy ? (_wantsButton ? callout : plain).implicitHeight : _pad * 2 + (_beside ? Math.max(_textHeight, _buttonHeight)
                                : _textHeight + _buttonHeight + (_showsText && _hasButton ? _gap : 0))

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

    // The ground on the photo: the callout itself is almost clear.
    KanteFloatingCard {
        anchors.fill: parent
    }

    component Shown: KanteCallout {
        width: note._calloutWidth
        height: implicitHeight
        kind: note._isInfo ? KanteCallout.Kind.Info : KanteCallout.Kind.Warn
        text: note._calloutText
        Accessible.role: Accessible.AlertMessage
        Accessible.name: text
    }

    // Two callouts, as one may not lose its button: hidden while the callout is, the callout would
    // not hear of it and keep the row.
    Shown {
        id: callout
        objectName: "noticeCallout"
        visible: note._isRoomy && note._wantsButton

        // The button moves in here; it is one, so focus and hover stay with it.
        Item {
            id: slot
            implicitWidth: button.implicitWidth
            implicitHeight: button.implicitHeight
        }
    }

    Shown {
        id: plain
        objectName: "plainCallout"
        visible: note._isRoomy && !note._wantsButton
    }

    // The callout as it would be, without and with its button.
    component Gauge: KanteCallout {
        visible: false
        width: note._calloutWidth
        text: note._text
    }

    Gauge {
        id: bareGauge
    }

    component ButtonGauge: Gauge {
        Item {
            implicitWidth: wordButton.implicitWidth
            implicitHeight: wordButton.implicitHeight
        }
    }

    ButtonGauge {
        id: fullGauge
    }

    ButtonGauge {
        id: longGauge
        text: note._longText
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

    KantePlasmaButton {
        id: wordButton
        visible: false
        text: button.text
        icon.name: button.icon.name
    }

    KantePlasmaButton {
        id: iconButton
        visible: false
        text: button.text
        icon.name: button.icon.name
        display: T.AbstractButton.IconOnly
    }

    Item {
        id: tight
        anchors.fill: parent
        anchors.margins: note._pad

        PlasmaComponents3.Label {
            objectName: "noticeText"
            visible: !note._isRoomy && note._showsText
            width: note._textWidth
            height: note._textHeight
            x: note._beside ? 0 : (parent.width - width) / 2
            y: note._beside ? (parent.height - height) / 2 : 0
            text: note._text
            wrapMode: Text.Wrap
            // Smaller where the sentence does not fit; cut only when even that is too little.
            fontSizeMode: Text.Fit
            minimumPointSize: KanteStyle.smallFont.pointSize
            elide: Text.ElideRight
            Accessible.role: Accessible.AlertMessage
            Accessible.name: note._text
        }

        KantePlasmaButton {
            id: button
            objectName: "noticeButton"
            parent: note._isRoomy ? slot : tight
            visible: note._hasButton
            width: note._isRoomy ? implicitWidth : note._buttonWidth
            x: note._isRoomy ? 0 : note._beside ? tight.width - width : (tight.width - width) / 2
            y: note._isRoomy ? 0 : note._beside ? (tight.height - height) / 2 : tight.height - height
            text: note.offersUndo ? i18n("Undo") : i18n("Open settings")
            icon.name: note.offersUndo ? "edit-undo" : "configure"
            display: note._iconOnly ? T.AbstractButton.IconOnly : T.AbstractButton.TextBesideIcon
            // A click with the mouse must not keep the note.
            focusPolicy: Qt.TabFocus
            Accessible.name: text
            // Also heard where the note has no room for its text.
            Accessible.description: note._text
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
