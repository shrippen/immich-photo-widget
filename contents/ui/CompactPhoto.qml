import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T
import org.kde.kirigami as Kirigami

/** The widget in a panel: the current photo in small, a click opens it. */
T.AbstractButton {
    id: compact

    // The photo on screen as a data URI, "" while there is none.
    property string photo: ""
    property int orientation: Qt.Horizontal

    // Square: as wide as the panel is high, or the other way round.
    Layout.minimumWidth: orientation === Qt.Horizontal ? height : Kirigami.Units.iconSizes.small
    Layout.minimumHeight: orientation === Qt.Vertical ? width : Kirigami.Units.iconSizes.small

    focusPolicy: Qt.TabFocus
    padding: Kirigami.Units.smallSpacing / 2
    Accessible.role: Accessible.Button
    Accessible.name: i18n("Show photo")
    Accessible.onPressAction: clicked()
    Keys.onReturnPressed: clicked()
    Keys.onEnterPressed: clicked()

    MouseArea {
        anchors.fill: parent
        onClicked: compact.clicked()
    }

    contentItem: Item {
        readonly property real side: Math.min(width, height)

        PhotoFrame {
            objectName: "thumbnail"
            anchors.centerIn: parent
            width: parent.side
            height: parent.side
            visible: compact.photo !== ""

            Image {
                anchors.fill: parent
                source: compact.photo
                // Decoded small, for sharp screens twice the size.
                sourceSize: Qt.size(width * 2, height * 2)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: false
            }
        }

        Kirigami.Icon {
            anchors.centerIn: parent
            width: parent.side
            height: parent.side
            visible: compact.photo === ""
            source: "image-x-generic"
        }
    }

    // Keyboard focus
    background: Rectangle {
        visible: compact.visualFocus
        color: "transparent"
        radius: Kirigami.Units.cornerRadius
        border.width: 2
        border.color: Kirigami.Theme.focusColor
    }
}
