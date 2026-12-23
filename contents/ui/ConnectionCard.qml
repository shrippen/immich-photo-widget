import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

import "ErrorKinds.js" as Errors

/** The stored connection as a state: a sign, a sentence and what to do about it. */
Rectangle {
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

    implicitHeight: parts.implicitHeight + 2 * Kirigami.Units.largeSpacing
    radius: Kirigami.Units.cornerRadius
    color: Kirigami.Theme.backgroundColor
    border.color: Qt.alpha(Kirigami.Theme.textColor, 0.2)

    ErrorTexts {
        id: errorTexts
    }

    // The buttons stand beside the sentence, or below it when there are two.
    GridLayout {
        id: parts
        anchors.fill: parent
        anchors.margins: Kirigami.Units.largeSpacing
        columns: card._isAway ? 1 : 2
        columnSpacing: Kirigami.Units.largeSpacing

        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.largeSpacing

            QQC2.BusyIndicator {
                visible: card.check === ConnectionCard.Check.CHECKING
                Layout.preferredWidth: Kirigami.Units.iconSizes.medium
                Layout.preferredHeight: Kirigami.Units.iconSizes.medium
            }

            Kirigami.Icon {
                source: "checkmark"
                visible: card.check === ConnectionCard.Check.CONNECTED
                isMask: true
                color: Kirigami.Theme.positiveTextColor
                Layout.preferredWidth: Kirigami.Units.iconSizes.medium
                Layout.preferredHeight: Kirigami.Units.iconSizes.medium
            }

            Kirigami.Icon {
                source: "dialog-warning"
                visible: card._isAway || card._isLocked
                isMask: true
                color: Kirigami.Theme.neutralTextColor
                Layout.preferredWidth: Kirigami.Units.iconSizes.medium
                Layout.preferredHeight: Kirigami.Units.iconSizes.medium
            }

            QQC2.Label {
                Layout.fillWidth: true
                Layout.preferredWidth: Kirigami.Units.gridUnit * 10
                text: card._sentence
                font.bold: true
                wrapMode: Text.Wrap
            }
        }

        RowLayout {
            Layout.alignment: Qt.AlignRight

            QQC2.Button {
                text: i18n("Check again")
                icon.name: "view-refresh"
                visible: card._isAway || card._isLocked
                onClicked: card.retryRequested()
                Keys.onReturnPressed: clicked()
                Keys.onEnterPressed: clicked()
            }

            QQC2.Button {
                text: i18n("Change")
                icon.name: "document-edit"
                visible: !card._isLocked
                onClicked: card.changeRequested()
                Keys.onReturnPressed: clicked()
                Keys.onEnterPressed: clicked()
            }
        }
    }
}
