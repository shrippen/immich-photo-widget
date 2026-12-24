import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

import "Permissions.js" as Permissions

/** The rights to tick for a new key: Immich's names, to copy, and what each is for. */
ColumnLayout {
    id: list
    objectName: "rights"

    // The purpose goes below the name where less than this is left beside the longest one.
    readonly property int _purposeRoom: Kirigami.Units.gridUnit * 8
    readonly property bool _isStacked: width < longest.implicitWidth + Kirigami.Units.largeSpacing + _purposeRoom

    spacing: 0

    // The label says the text; the field inside would be met as an empty one beside it.
    function _quiet(label) {
        label.contentItem.Accessible.ignored = true;
    }

    // As wide as the widest name, whatever the font.
    Kirigami.SelectableLabel {
        id: longest
        visible: false
        // Only measured, but a screen reader would meet it.
        Accessible.ignored: true
        Component.onCompleted: list._quiet(this)
        text: Permissions.NEEDED.concat(Permissions.OPTIONAL).join("\n")
        font.bold: true
    }

    RightTexts {
        id: texts
    }

    Repeater {
        model: Permissions.NEEDED.concat(Permissions.OPTIONAL)

        GridLayout {
            required property string modelData

            columns: list._isStacked ? 1 : 2
            columnSpacing: Kirigami.Units.largeSpacing
            rowSpacing: 0

            Kirigami.SelectableLabel {
                Layout.preferredWidth: longest.implicitWidth
                Layout.alignment: Qt.AlignTop
                text: modelData
                font.bold: true
                Accessible.name: modelData
                Component.onCompleted: list._quiet(this)
            }

            Kirigami.SelectableLabel {
                Layout.fillWidth: true
                // Stacked, a gap keeps each purpose with its own name.
                Layout.bottomMargin: list._isStacked ? Kirigami.Units.smallSpacing : 0
                text: Permissions.OPTIONAL.includes(modelData)
                      ? i18n("%1 (optional)", texts.purpose(modelData)) : texts.purpose(modelData)
                wrapMode: Text.Wrap
                Accessible.name: text
                Component.onCompleted: list._quiet(this)
            }
        }
    }
}
