import QtQuick
import QtQuick.Layouts

import "Kante"
import "Permissions.js" as Permissions
import "PhotoSource.js" as Source

/** Step 3: which photos, as on the settings page "Photos". */
SetupStep {
    id: step

    // The ServerLink that lists albums and people
    required property var link
    property string serverUrl
    property int revision
    // { contentSource, albumId, albumName, personId, personName }
    property var choice: ({})
    property var lacking: []

    // The settings that change with a click
    signal picked(var changes)

    readonly property var _source: Source.row(choice.contentSource)

    function focusFirst() {
        picking.focusChosen();
    }

    heading: i18n("Choose your photos, then press “Done”.")

    RightTexts {
        id: texts
    }

    KanteCallout {
        objectName: "heartNote"
        Layout.fillWidth: true
        visible: step.lacking.includes(Permissions.Right.HEART)
        kind: KanteCallout.Kind.Warn
        text: texts.missing([Permissions.Right.HEART])
        Accessible.role: Accessible.AlertMessage
        Accessible.name: text
    }

    // Why "Done" is not ready: a missing right, else nothing chosen yet.
    KanteCallout {
        objectName: "chooseNote"
        readonly property bool lacksRight: step.lacking.includes(step._source.right)
        Layout.fillWidth: true
        visible: lacksRight
                 || (picking.ask !== "" && Source.chosen(step._source.kind, step.choice).length === 0)
        kind: lacksRight ? KanteCallout.Kind.Warn : KanteCallout.Kind.Info
        text: lacksRight ? texts.missing([step._source.right]) : picking.ask
        Accessible.role: Accessible.AlertMessage
        Accessible.name: text
    }

    SourceChoice {
        id: picking
        link: step.link
        serverUrl: step.serverUrl
        revision: step.revision
        values: step.choice
        lacking: step.lacking
        // The note above says what is missing.
        unallowed: SourceChoice.Unallowed.HIDDEN
        onPicked: function(changes) {
            step.picked(changes);
        }
    }
}
