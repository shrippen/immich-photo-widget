import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

/** One album or person: picture, name, a line below and a check mark. A click toggles it. */
QQC2.AbstractButton {
    id: tile

    // How the picture is cut: an album's cover as it is, a face round
    enum Shape { Cover, Face }

    property string name
    property string subtitle
    property int shape: ChoiceTile.Shape.Cover
    // Stands in while there is no picture
    property string iconName
    property bool isChosen: false

    // For ThumbnailQueue: "" has no picture, a pooled tile is off screen
    property string pictureId
    property bool isPooled: false
    property ThumbnailQueue pictures
    property string _uri: ""

    readonly property bool _isFace: shape === ChoiceTile.Shape.Face
    // Height of the picture, 3:4 of the width
    readonly property real _pictureHeight: Math.round(availableWidth * 0.75)

    function showPicture() {
        if (!pictures) {
            return;
        }
        _uri = pictures.uri(pictureId);
        pictures.ask(tile);
    }

    onPictureIdChanged: showPicture()
    Component.onCompleted: showPicture()

    Connections {
        target: tile.pictures
        function onArrived(pictureId, uri) {
            if (pictureId === tile.pictureId) {
                tile._uri = uri;
            }
        }
    }

    padding: Kirigami.Units.smallSpacing * 2

    Accessible.role: Accessible.CheckBox
    Accessible.name: name
    Accessible.description: subtitle
    Accessible.checkable: true
    Accessible.checked: isChosen
    Accessible.onPressAction: clicked()
    Accessible.onToggleAction: clicked()

    Keys.onReturnPressed: clicked()
    Keys.onEnterPressed: clicked()

    // A cut name can be read on hover or focus. Its own label: names are no markup, and the
    // attached tooltip would read them as such.
    readonly property QQC2.ToolTip hint: QQC2.ToolTip {
        parent: tile
        visible: title.truncated && (tile.hovered || tile.activeFocus)
        delay: Kirigami.Units.toolTipDelay
        contentWidth: Math.min(hintText.implicitWidth, Kirigami.Units.gridUnit * 14)

        contentItem: QQC2.Label {
            id: hintText
            text: tile.name
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
        }
    }

    background: Rectangle {
        radius: Kirigami.Units.cornerRadius
        color: tile.isChosen ? Qt.alpha(Kirigami.Theme.highlightColor, 0.3)
                             : Kirigami.Theme.backgroundColor
        border.width: tile.activeFocus ? 2 : 1
        border.color: tile.activeFocus ? Kirigami.Theme.focusColor
                    : tile.isChosen || tile.hovered ? Kirigami.Theme.highlightColor
                    : Qt.alpha(Kirigami.Theme.textColor, 0.2)
    }

    contentItem: ColumnLayout {
        spacing: 0

        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: tile._pictureHeight
            Layout.bottomMargin: Kirigami.Units.smallSpacing

            Kirigami.ShadowedImage {
                id: picture
                anchors.centerIn: parent
                width: tile._isFace ? Math.min(parent.width, parent.height) : parent.width
                height: parent.height
                radius: tile._isFace ? width / 2 : Kirigami.Units.cornerRadius
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                source: tile._uri
                visible: status === Image.Ready
            }

            Kirigami.Icon {
                anchors.centerIn: parent
                width: Kirigami.Units.iconSizes.huge
                height: width
                source: tile.iconName
                visible: !picture.visible
            }
        }

        QQC2.Label {
            id: title
            Layout.fillWidth: true
            text: tile.name
            textFormat: Text.PlainText
            font.bold: true
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
        }

        QQC2.Label {
            Layout.fillWidth: true
            text: tile.subtitle
            visible: text !== ""
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
        }

        Item { Layout.fillHeight: true }
    }

    // Only shows the state; a click on it is a click on the tile.
    QQC2.CheckBox {
        anchors { top: parent.top; right: parent.right; margins: Kirigami.Units.smallSpacing * 2 }
        focusPolicy: Qt.NoFocus
        checkable: false
        checked: tile.isChosen
        onClicked: tile.clicked()
        Accessible.ignored: true
    }
}
