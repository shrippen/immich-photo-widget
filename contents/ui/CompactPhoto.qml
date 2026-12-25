import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T
import org.kde.kirigami as Kirigami

import "Kante"
import "Framing.js" as Framing

/** The widget in a panel: the current photo in small, a click opens it. */
T.AbstractButton {
    id: compact

    // The photo on screen as a data URI, "" while there is none.
    property string photo: ""
    // Its faces, see Framing
    property var faces: []
    // Of this photo, see PhotoCaption
    property var info: null
    // Shown while there is no photo
    property string logo: ""
    property int orientation: Qt.Horizontal
    // Whether the full view is open, and whether it was when the press began: Plasma closes it as
    // soon as it loses the focus, and the click that follows would open it again.
    property bool expanded: false
    property bool wasExpanded: false

    function _remember() {
        wasExpanded = expanded;
    }

    // Square: as wide as the panel is high, or the other way round.
    Layout.minimumWidth: orientation === Qt.Horizontal ? height : Kirigami.Units.iconSizes.small
    Layout.minimumHeight: orientation === Qt.Vertical ? width : Kirigami.Units.iconSizes.small

    focusPolicy: Qt.TabFocus
    padding: Kirigami.Units.smallSpacing / 2
    Accessible.role: Accessible.Button
    // With date and place where known, e.g. "Show photo, Hamburg, June 2019".
    Accessible.name: words.spoken ? i18n("%1, %2", i18n("Show photo"), words.spoken) : i18n("Show photo")
    Accessible.onPressAction: {
        _remember();
        clicked();
    }
    onPressed: _remember()
    Keys.onReturnPressed: {
        _remember();
        clicked();
    }
    Keys.onEnterPressed: {
        _remember();
        clicked();
    }

    // For its words alone: the date and place as the caption writes them.
    PhotoCaption {
        id: words
        visible: false
        info: compact.info
        showPeople: false
    }

    MouseArea {
        anchors.fill: parent
        onPressed: compact._remember()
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

            // Too small for a whole photo and a backdrop.
            FramedPhoto {
                anchors.fill: parent
                source: compact.photo
                faces: compact.faces
                unfit: Framing.Unfit.CUT
                // Decoded small, for sharp screens twice the size.
                decodeSize: Qt.size(width * 2, height * 2)
            }
        }

        Kirigami.Icon {
            objectName: "logo"
            anchors.centerIn: parent
            width: parent.side
            height: parent.side
            visible: compact.photo === ""
            source: compact.logo
        }
    }

    // Keyboard focus
    background: Rectangle {
        visible: compact.visualFocus
        color: "transparent"
        radius: Kirigami.Units.cornerRadius
        border.width: KanteStyle.lineWidth
        border.color: KanteStyle.focusColor
    }
}
