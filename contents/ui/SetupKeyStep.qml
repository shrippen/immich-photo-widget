import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components 3.0 as PlasmaComponents3
import org.kde.plasma.extras as PlasmaExtras

import "Kante"
import "KantePlasma"
import "Addresses.js" as Addresses

/** Step 2: the key, and below it how to make one in Immich, for who has none yet. */
SetupStep {
    id: step

    property string server
    property bool isBusy: false
    // A key is saved already, the field may stay empty.
    property bool isKept: false
    // The server is at home and reached over http.
    property bool isPlain: false
    readonly property alias key: field.text
    readonly property bool isFilled: field.text.trim() !== "" || isKept

    // The page of the API keys, in Immich v2 to v4
    readonly property string keyPage: server + "/user-settings?isOpen=api-keys"

    signal accepted()

    input: field

    function focusFirst() {
        field.forceActiveFocus(Qt.TabFocusReason);
    }

    // A key is for the address it was typed for, never for another one.
    onServerChanged: field.clear()

    heading: i18n("Enter your key.")

    PlasmaExtras.PasswordField {
        id: field
        objectName: "key"
        Layout.fillWidth: true
        readOnly: step.isBusy
        placeholderText: step.isKept ? i18n("Saved in the wallet") : i18n("Paste the key here")
        onAccepted: step.accepted()
        Accessible.name: step.heading
        Accessible.description: step.stepText
    }

    // A hint, not a message: nothing to do about it, so it stands below the field.
    PlasmaComponents3.Label {
        objectName: "plainNote"
        Layout.fillWidth: true
        visible: step.isPlain
        text: i18n("Connected in your own network, without encryption as is usual there.")
        wrapMode: Text.Wrap
        font: KanteStyle.smallFont
        color: KanteStyle.mutedTextColor
    }

    PlasmaComponents3.Label {
        Layout.fillWidth: true
        text: i18n("No key yet? Make one in Immich:")
        wrapMode: Text.Wrap
    }

    KantePlasmaButton {
        objectName: "openImmich"
        text: i18n("Open Immich")
        icon.name: "internet-services"
        onClicked: Qt.openUrlExternally(step.keyPage)
    }

    KeyDrawing {
        Layout.fillWidth: true
        host: Addresses.shownAddress(step.server)
    }

    PlasmaComponents3.Label {
        Layout.fillWidth: true
        text: i18n("Tick these permissions for the key:")
        wrapMode: Text.Wrap
    }

    RightsList {
        Layout.fillWidth: true
    }
}
