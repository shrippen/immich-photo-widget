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
        cards.focusChosen();
    }

    // By source: what the key does not allow.
    function _notes(rights) {
        const notes = {};
        Source.SOURCES.filter(function(source) { return rights.includes(source.right); })
            .forEach(function(source) { notes[source.kind] = texts.missing([source.right]); });
        return notes;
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
                 || (step._source.setting !== Source.Setting.NONE && !step.choice[step._source.setting])
        kind: lacksRight ? KanteCallout.Kind.Warn : KanteCallout.Kind.Info
        text: {
            if (lacksRight) {
                return texts.missing([step._source.right]);
            }
            return step._source.setting === Source.Setting.ALBUM
                   ? i18n("Choose at least one album.") : i18n("Choose at least one person.");
        }
        Accessible.role: Accessible.AlertMessage
        Accessible.name: text
    }

    SourceCards {
        id: cards
        Layout.fillWidth: true
        kind: step.choice.contentSource || ""
        notes: step._notes(step.lacking)
        onChosen: function(kind) {
            step.picked({ contentSource: kind });
        }
    }

    AlbumPicker {
        link: step.link
        wanted: step._source.setting === Source.Setting.ALBUM && !step.lacking.includes(step._source.right)
        serverUrl: step.serverUrl
        revision: step.revision
        idText: step.choice.albumId || ""
        names: step.choice.albumName || []
        onChosen: function(idText, names) {
            step.picked({ albumId: idText, albumName: names });
        }
    }

    PeoplePicker {
        link: step.link
        wanted: step._source.setting === Source.Setting.PERSON && !step.lacking.includes(step._source.right)
        serverUrl: step.serverUrl
        revision: step.revision
        idText: step.choice.personId || ""
        names: step.choice.personName || []
        onChosen: function(idText, names) {
            step.picked({ personId: idText, personName: names });
        }
    }
}
