import QtQuick
import QtQuick.Window
import org.kde.kirigami as Kirigami
import org.kde.plasma.components 3.0 as PlasmaComponents3

import "Sizes.js" as Sizes

/**
 * The setup, where the widget has room for it. A smaller one shows a button which opens it in a
 * window of its own: Plasma offers no way to open the settings on the "Connection" page.
 */
Item {
    id: entry

    required property var settings

    readonly property bool _fits: Sizes.fitsSetup(width, height, Kirigami.Units.gridUnit)

    Loader {
        anchors.fill: parent
        active: entry._fits
        sourceComponent: SetupView {
            settings: entry.settings
        }
    }

    // Readable on every wallpaper, also without a frame of Plasma.
    Rectangle {
        anchors.fill: parent
        visible: opener.visible
        color: Kirigami.Theme.backgroundColor
        radius: Kirigami.Units.cornerRadius
    }

    PlasmaComponents3.ToolButton {
        id: opener
        objectName: "setupButton"
        anchors.fill: parent
        visible: !entry._fits
        display: PlasmaComponents3.ToolButton.TextUnderIcon
        icon.name: "network-connect"
        text: i18n("Set up photos")
        Accessible.name: text
        onClicked: {
            popup.show();
            popup.requestActivate();
        }
        Keys.onReturnPressed: clicked()
        Keys.onEnterPressed: clicked()

        PlasmaComponents3.ToolTip {
            text: opener.text
            visible: opener.hovered
        }
    }

    Window {
        id: popup
        objectName: "setupWindow"
        title: i18n("Set up photos")
        flags: Qt.Dialog
        width: Kirigami.Units.gridUnit * 24
        height: Kirigami.Units.gridUnit * 24
        minimumWidth: Kirigami.Units.gridUnit * Sizes.SETUP.width
        minimumHeight: Kirigami.Units.gridUnit * Sizes.SETUP.height
        color: Kirigami.Theme.backgroundColor

        Loader {
            anchors.fill: parent
            active: popup.visible
            sourceComponent: SetupView {
                settings: entry.settings
            }
        }
    }
}
