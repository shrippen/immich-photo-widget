import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components 3.0 as PlasmaComponents3

import "KantePlasma"

/** Step 1: where the photo server is. */
SetupStep {
    id: step

    property alias text: field.text
    property bool isBusy: false
    readonly property alias address: field.text
    readonly property bool isFilled: field.text.trim() !== ""

    // The server of a widget whose photos can be taken over, "" for none
    property string sharedHost: ""

    signal accepted()
    signal shareRequested()

    input: field

    function focusFirst() {
        field.forceActiveFocus(Qt.TabFocusReason);
    }

    heading: i18n("Type the address of your photo server.")

    PlasmaComponents3.TextField {
        id: field
        objectName: "address"
        Layout.fillWidth: true
        readOnly: step.isBusy
        inputMethodHints: Qt.ImhUrlCharactersOnly | Qt.ImhNoAutoUppercase
        onAccepted: step.accepted()
        Accessible.name: step.heading
        Accessible.description: step.stepText
    }

    PlasmaComponents3.Label {
        Layout.fillWidth: true
        text: i18n("For example: %1", "photos.example.org")
        wrapMode: Text.Wrap
    }

    PlasmaComponents3.Label {
        Layout.fillWidth: true
        visible: step.sharedHost !== ""
        text: i18n("Or take over what your widget shows, from %1:", step.sharedHost)
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
    }

    KantePlasmaButton {
        objectName: "share"
        visible: step.sharedHost !== ""
        enabled: !step.isBusy
        text: i18n("Same photos as in the widget")
        icon.name: "edit-copy"
        onClicked: step.shareRequested()
    }
}
