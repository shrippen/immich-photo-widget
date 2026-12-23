import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components 3.0 as PlasmaComponents3

/** Step 1: where the photo server is. */
SetupStep {
    id: step

    property alias text: field.text
    property bool isBusy: false
    readonly property alias address: field.text
    readonly property bool isFilled: field.text.trim() !== ""

    signal accepted()

    readonly property string _example: "photos.example.org"

    function focusFirst() {
        field.forceActiveFocus(Qt.TabFocusReason);
    }

    heading: i18n("Type the address of your photo server.")

    PlasmaComponents3.TextField {
        id: field
        objectName: "address"
        Layout.fillWidth: true
        readOnly: step.isBusy
        placeholderText: step._example
        inputMethodHints: Qt.ImhUrlCharactersOnly | Qt.ImhNoAutoUppercase
        onAccepted: step.accepted()
        Accessible.name: step.heading
        Accessible.description: step.stepText
    }

    PlasmaComponents3.Label {
        Layout.fillWidth: true
        text: i18n("For example: %1", step._example)
        wrapMode: Text.Wrap
    }
}
