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
    // The settings of Source.valuesOf()
    property var choice: ({})
    property var lacking: []
    // See SourceChoice.Limit
    property int limit: SourceChoice.Limit.NAMED

    // The settings that change with a click
    signal picked(var changes)
    // A tile of a long list got the focus and the list moved; the step has to show it.
    signal focused(Item tile)

    // The source "Done" waits for, or null
    readonly property var _unready: Source.unready(choice, lacking)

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

    // What "Done" still needs, "" for nothing. The setup says it beside "Done", as this page is
    // mostly scrolled down to the tiles.
    readonly property string waitsFor: _unready && _unready.right === "" ? picking.askFor(_unready.kind) : ""

    // Why "Done" is not ready: a missing right
    KanteCallout {
        objectName: "chooseNote"
        readonly property string lackedRight: step._unready ? step._unready.right : ""
        Layout.fillWidth: true
        visible: lackedRight !== ""
        kind: KanteCallout.Kind.Warn
        text: visible ? texts.missing([lackedRight]) : ""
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
        limit: step.limit
        extent: TilePicker.Extent.WHOLE
        // The note above says what is missing.
        unallowed: SourceChoice.Unallowed.HIDDEN
        onFocused: function(tile) {
            step.focused(tile);
        }
        onPicked: function(changes) {
            step.picked(changes);
        }
    }
}
