import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components 3.0 as PlasmaComponents3

import "Kante"

/**
 * A sketch of Immich's account settings, with its own words, showing where a key is made:
 *
 *   | photos.example.org     |
 *   | Account                |
 *   | [API Keys]             |
 *   |      [New API Key]     |
 *   | Authorized devices     |
 */
Rectangle {
    id: drawing

    property string host

    implicitHeight: rows.implicitHeight + 2 * Kirigami.Units.smallSpacing
    radius: Kirigami.Units.cornerRadius
    color: "transparent"
    border.color: KanteStyle.frameColor

    Accessible.role: Accessible.Graphic
    Accessible.name: [i18n("Account"), i18n("API Keys"), i18n("New API Key")].join(" → ")

    component Line: PlasmaComponents3.Label {
        property bool isMarked: false

        Layout.fillWidth: true
        padding: Kirigami.Units.smallSpacing
        elide: Text.ElideRight
        // Set, so it mirrors with the sketch: English words would stay left beside the indented one.
        horizontalAlignment: Text.AlignLeft
        font: KanteStyle.smallFont
        color: isMarked ? Kirigami.Theme.highlightedTextColor : Kirigami.Theme.textColor

        Rectangle {
            objectName: "mark"
            anchors.fill: parent
            z: -1
            visible: parent.isMarked
            radius: Kirigami.Units.cornerRadius
            color: Kirigami.Theme.highlightColor
        }
    }

    ColumnLayout {
        id: rows
        anchors.fill: parent
        anchors.margins: Kirigami.Units.smallSpacing
        spacing: 0

        Line {
            text: drawing.host
            color: KanteStyle.mutedTextColor
        }

        Kirigami.Separator {
            Layout.fillWidth: true
        }

        Line {
            text: i18n("Account")
        }

        Line {
            objectName: "keysLine"
            text: i18n("API Keys")
            isMarked: true
        }

        Line {
            text: i18n("New API Key")
            isMarked: true
            Layout.leftMargin: Kirigami.Units.gridUnit * 2
            Layout.fillWidth: false
        }

        Line {
            text: i18n("Authorized devices")
        }
    }
}
