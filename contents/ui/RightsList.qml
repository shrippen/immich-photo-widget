import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

import "Permissions.js" as Permissions

/** The rights to tick for a new key: Immich's names, to copy, and what each is for. */
ColumnLayout {
    id: list
    objectName: "rights"

    spacing: 0

    RightTexts {
        id: texts
    }

    Repeater {
        model: Permissions.NEEDED.concat(Permissions.OPTIONAL)

        RowLayout {
            required property string modelData

            spacing: Kirigami.Units.largeSpacing

            Kirigami.SelectableLabel {
                Layout.preferredWidth: Kirigami.Units.gridUnit * 6
                Layout.alignment: Qt.AlignTop
                text: modelData
                font.bold: true
                Accessible.name: modelData
            }

            Kirigami.SelectableLabel {
                Layout.fillWidth: true
                text: Permissions.OPTIONAL.includes(modelData)
                      ? i18n("%1 (optional)", texts.purpose(modelData)) : texts.purpose(modelData)
                wrapMode: Text.Wrap
                Accessible.name: text
            }
        }
    }
}
