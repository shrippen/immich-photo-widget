import QtQuick
import org.kde.kirigami as Kirigami

import "Kante"
import "FrameStyles.js" as Frames

/**
 * The frame around the photo. The content is cut to round corners after the two photos of a
 * crossfade were put together, so no edge of the old one shines through.
 *
 *   +- card (passepartout only) -+
 *   |  +- content ------------+  |   PLASMA: the card is Plasma's own background
 *   |  |  photo, overlay on it|  |
 *   |  +----------------------+  |   ROUNDED has no card: while there is no photo, a surface
 *   +----------------------------+   in the theme's colour carries the overlay
 *
 * The software renderer has no shaders: there the corners stay square.
 */
Item {
    id: frame

    property string style: Frames.Frame.ROUNDED
    default property alias content: photo.data
    // Lies on the photo and is not cut.
    property alias overlay: above.data
    // Of the content as a whole. Set here, not inside: the shader of the round corners would apply
    // it a second time to anything see-through, and 50 % would look like 25 %.
    property real contentOpacity: 1
    // No photo covers the frame: texts would lie on the wallpaper, unreadable there.
    property bool lacksPhoto: false

    readonly property bool isMatted: style === Frames.Frame.PASSEPARTOUT
    // Room for the shadow inside the widget, and the width of the mat.
    readonly property real shadowRoom: isMatted ? Kirigami.Units.smallSpacing : 0
    readonly property real matWidth: isMatted ? Math.min(Kirigami.Units.gridUnit, width / 12) : 0
    readonly property real photoRadius: {
        switch (style) {
        case Frames.Frame.PASSEPARTOUT:
            return 0;
        case Frames.Frame.PLASMA:
            return Kirigami.Units.cornerRadius;
        default:
            return Kirigami.Units.cornerRadius * 2;
        }
    }

    // The mat and Plasma's background are such a surface already.
    Rectangle {
        id: ground
        objectName: "ground"
        anchors.fill: parent
        visible: frame.style === Frames.Frame.ROUNDED && opacity > 0
        radius: frame.photoRadius
        color: Kirigami.Theme.backgroundColor

        // At once when the photo goes; it leaves softly, the photo may be see-through.
        states: State {
            name: "covered"
            when: !frame.lacksPhoto
            PropertyChanges {
                ground.opacity: 0
            }
        }
        transitions: Transition {
            to: "covered"
            NumberAnimation {
                property: "opacity"
                duration: Kirigami.Units.longDuration
            }
        }
    }

    Kirigami.ShadowedRectangle {
        objectName: "mat"
        anchors.fill: parent
        anchors.margins: frame.shadowRoom
        visible: frame.isMatted
        radius: Kirigami.Units.cornerRadius
        color: Kirigami.Theme.backgroundColor
        shadow.size: Kirigami.Units.largeSpacing
        shadow.yOffset: Kirigami.Units.smallSpacing / 2
    }

    Item {
        id: area
        objectName: "photoArea"
        anchors.fill: parent
        anchors.margins: frame.shadowRoom + frame.matWidth
        // A passepartout is wider at the bottom.
        anchors.bottomMargin: frame.shadowRoom + frame.matWidth * 1.5

        Item {
            id: photo
            objectName: "rounded"
            anchors.fill: parent
            opacity: frame.contentOpacity
            // Also without corners when see-through: the two photos of a crossfade are one.
            layer.enabled: (frame.photoRadius > 0 || frame.contentOpacity < 1)
                           && GraphicsInfo.api !== GraphicsInfo.Software
            layer.effect: Kirigami.ShadowedTexture {
                radius: frame.photoRadius
                // Nothing where there is no photo.
                color: "transparent"
            }
        }

        // The fine line inside the passepartout
        Rectangle {
            objectName: "line"
            anchors.fill: parent
            anchors.margins: -Kirigami.Units.smallSpacing
            visible: frame.isMatted
            color: "transparent"
            border.width: KanteStyle.borderWidth
            border.color: KanteStyle.frameColor
        }

        Item {
            id: above
            anchors.fill: parent
        }
    }
}
