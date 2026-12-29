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
 *   | ▌API Keys              |
 *   |     ▌New API Key       |
 *   | Authorized devices     |
 */
Rectangle {
    id: drawing

    property string host
    readonly property font _markFont: {
        const small = KanteStyle.smallFont;
        // One of the two is -1, which Qt.font() refuses.
        const size = small.pointSize > 0 ? { pointSize: small.pointSize } : { pixelSize: small.pixelSize };
        return Qt.font(Object.assign({ family: small.family, bold: true }, size));
    }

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
        leftPadding: Kirigami.Units.smallSpacing * 2
        font: isMarked ? drawing._markFont : KanteStyle.smallFont
        color: Kirigami.Theme.textColor

        // A bar, no filled row: that passed for a button to press here.
        Rectangle {
            objectName: "mark"
            anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
            width: KanteStyle.unit(3)
            visible: parent.isMarked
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
