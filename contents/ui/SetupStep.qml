import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components 3.0 as PlasmaComponents3

/** A step of the setup: one sentence that says what to do, what is wrong, and below it the rest. */
ColumnLayout {
    id: step

    property string heading
    property string problem
    // e.g. "Step 2 of 3", for the screen reader
    property string stepText
    default property alias content: body.data

    spacing: Kirigami.Units.largeSpacing

    Kirigami.Heading {
        objectName: "stepHeading"
        Layout.fillWidth: true
        level: 3
        text: step.heading
        wrapMode: Text.Wrap
    }

    PlasmaComponents3.Label {
        objectName: "problem"
        Layout.fillWidth: true
        visible: step.problem !== ""
        text: step.problem
        // May name a computer that a server redirects to.
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        color: Kirigami.Theme.negativeTextColor
        Accessible.role: Accessible.AlertMessage
        Accessible.name: text
    }

    ColumnLayout {
        id: body
        Layout.fillWidth: true
        spacing: Kirigami.Units.largeSpacing
    }
}
