import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

import "Kante"
import "KantePlasma"

/** A step of the setup: one sentence that says what to do, what is wrong, and below it the rest. */
ColumnLayout {
    id: step

    property string heading
    property string problem
    // e.g. "Step 2 of 3", for the screen reader
    property string stepText
    default property alias content: body.data
    // The message, and the field it is about, if the step has one
    readonly property alias notice: message
    property Item input: null

    spacing: Kirigami.Units.largeSpacing

    // The sentence labels the field: Qt tells no name of its own for a password field.
    Component.onCompleted: {
        // An older Qt does not know this.
        if (input && "labelledBy" in input.Accessible) {
            input.Accessible.labelledBy = sentence;
        }
    }

    KantePlasmaHeading {
        id: sentence
        objectName: "stepHeading"
        Layout.fillWidth: true
        level: 3
        text: step.heading
        wrapMode: Text.Wrap
    }

    // Kante shows it as plain text: it may name a computer that a server redirects to.
    KanteCallout {
        id: message
        objectName: "problem"
        Layout.fillWidth: true
        visible: step.problem !== ""
        kind: KanteCallout.Kind.Danger
        text: step.problem
        Accessible.role: Accessible.AlertMessage
        Accessible.name: text
    }

    ColumnLayout {
        id: body
        Layout.fillWidth: true
        spacing: Kirigami.Units.largeSpacing
    }
}
