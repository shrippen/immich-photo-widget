import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

import "Kante"
import "ErrorKinds.js" as Errors

/** The stored connection as a state: a sign, a sentence and what to do about it. */
KanteCallout {
    id: card

    // What asking the server found. REFUSED has no card: the fields show instead.
    enum Check { CHECKING, CONNECTED, AWAY, LOCKED, REFUSED }

    property int check: ConnectionCard.Check.CHECKING
    property string host

    signal changeRequested()
    signal retryRequested()

    readonly property bool _isAway: check === ConnectionCard.Check.AWAY
    readonly property bool _isLocked: check === ConnectionCard.Check.LOCKED
    readonly property string _sentence: {
        switch (check) {
        case ConnectionCard.Check.CONNECTED:
            return i18n("Connected to %1", host);
        case ConnectionCard.Check.AWAY:
            return i18n("%1 is not answering right now.", host);
        case ConnectionCard.Check.LOCKED:
            return errorTexts.settingsText(Errors.ErrorKind.LOCKED);
        default:
            return i18n("Checking the connection…");
        }
    }

    kind: {
        if (_isAway || _isLocked) {
            return KanteCallout.Kind.Warn;
        }
        return check === ConnectionCard.Check.CONNECTED ? KanteCallout.Kind.Ok : KanteCallout.Kind.Info;
    }
    text: _sentence
    Accessible.role: Accessible.AlertMessage
    Accessible.name: _sentence

    ErrorTexts {
        id: errorTexts
    }

    QQC2.BusyIndicator {
        visible: card.check === ConnectionCard.Check.CHECKING
        Accessible.name: i18n("Checking the connection…")
        Layout.preferredWidth: Kirigami.Units.iconSizes.medium
        Layout.preferredHeight: Kirigami.Units.iconSizes.medium
    }

    KanteButton {
        text: i18n("Check again")
        icon.name: "view-refresh"
        visible: card._isAway || card._isLocked
        onClicked: card.retryRequested()
    }

    KanteButton {
        text: i18n("Change")
        icon.name: "document-edit"
        visible: !card._isLocked
        onClicked: card.changeRequested()
    }
}
