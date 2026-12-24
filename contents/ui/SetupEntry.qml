import QtQuick
import QtQuick.Window
import org.kde.kirigami as Kirigami
import org.kde.plasma.components 3.0 as PlasmaComponents3

import "KantePlasma"
import "Sizes.js" as Sizes

/**
 * The setup, where the widget has room for it. A smaller one shows a button which opens it in a
 * window of its own: Plasma offers no way to open the settings on the "Connection" page.
 */
Item {
    id: entry

    required property var settings
    // See SetupView.feed
    property var feed: null

    readonly property bool _fits: Sizes.fitsSetup(width, height, Kirigami.Units.gridUnit)

    Loader {
        anchors.fill: parent
        active: entry._fits
        sourceComponent: SetupView {
            settings: entry.settings
            feed: entry.feed
        }
    }

    // Readable on every wallpaper, also without a frame of Plasma.
    Rectangle {
        anchors.fill: parent
        visible: opener.visible
        color: Kirigami.Theme.backgroundColor
        radius: Kirigami.Units.cornerRadius
    }

    KantePlasmaToolButton {
        id: opener
        objectName: "setupButton"
        anchors.fill: parent
        visible: !entry._fits
        text: i18n("Set up photos")
        Accessible.name: text
        onClicked: {
            popup.show();
            popup.requestActivate();
        }
        Keys.onReturnPressed: clicked()
        Keys.onEnterPressed: clicked()

        // Icon above the words, which wrap; where they do not fit whole, the icon alone.
        contentItem: Item {
            id: face

            readonly property real _iconSide: Math.min(Kirigami.Units.iconSizes.huge, width, height)
            readonly property bool _fitsWords: words.contentWidth <= width
                && words.implicitHeight + Kirigami.Units.iconSizes.small <= height

            Column {
                anchors.centerIn: parent
                width: parent.width

                Kirigami.Icon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: face._fitsWords ? Math.min(face._iconSide, face.height - words.implicitHeight)
                                           : face._iconSide
                    height: width
                    source: "network-connect"
                }

                PlasmaComponents3.Label {
                    id: words
                    objectName: "setupWords"
                    width: parent.width
                    visible: face._fitsWords
                    text: opener.text
                    wrapMode: Text.WordWrap
                    horizontalAlignment: Text.AlignHCenter
                }
            }
        }

        PlasmaComponents3.ToolTip {
            text: opener.text
            visible: opener.hovered && !words.visible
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
            objectName: "setupContent"
            anchors.fill: parent
            active: popup.visible
            // A window of its own inherits no direction.
            LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
            LayoutMirroring.childrenInherit: true
            sourceComponent: SetupView {
                settings: entry.settings
                feed: entry.feed
            }
        }
    }
}
