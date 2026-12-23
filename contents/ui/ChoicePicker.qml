import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

import "Choice.js" as Choice

/** Chooses several albums or people: what is chosen, "Load" and the list with check marks. */
ColumnLayout {
    id: picker

    // The stored choice
    property string idText: ""
    property var names: []

    property string noneText
    // For a single entry whose name is unknown
    property string oneText
    property string manyText

    readonly property int chosenCount: _choice.ids.length
    // The rows to choose from, { entryId, entryName }; filled by who answers loadRequested
    readonly property alias entries: entryModel
    readonly property var _choice: Choice.read(idText, names)

    signal loadRequested()
    // The new choice after a click, to be stored
    signal chosen(string idText, var names)

    function _toggle(id, name) {
        const next = Choice.toggle(_choice, id, name);
        chosen(Choice.idText(next), next.names);
    }

    spacing: Kirigami.Units.smallSpacing
    Layout.fillWidth: true

    ListModel { id: entryModel }

    // Summary line
    RowLayout {
        Layout.fillWidth: true

        QQC2.Label {
            Layout.fillWidth: true
            text: picker.chosenCount === 0
                  ? picker.noneText
                  : picker.chosenCount === 1
                    ? (picker._choice.names[0] || picker.oneText)
                    : picker.manyText
            elide: Text.ElideRight
        }

        QQC2.Button {
            text: i18n("Load")
            icon.name: "view-refresh"
            onClicked: picker.loadRequested()
        }
    }

    // Multi-select list (shown after loading)
    QQC2.ScrollView {
        visible: entryModel.count > 0
        Layout.fillWidth: true
        implicitHeight: Math.min(entryModel.count * Kirigami.Units.gridUnit * 2.5, 250)
        clip: true

        ListView {
            model: entryModel
            delegate: QQC2.CheckDelegate {
                width: ListView.view.width
                text: model.entryName
                // checkable:false keeps the binding alive — clicking won't
                // auto-toggle; we manage the state manually in onClicked.
                checkable: false
                checked: picker._choice.ids.indexOf(model.entryId) >= 0
                onClicked: picker._toggle(model.entryId, model.entryName)
            }
        }
    }
}
