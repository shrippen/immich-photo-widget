import QtQuick
import QtQuick.Effects

import "Kante"
import "Framing.js" as Framing

/**
 * One photo in its area, see Framing: cut around the faces, or whole above a blurred copy of
 * itself. It clips itself, so one area can carry more than one.
 *
 *   +- framed ------------------------+
 *   |  blurred  |   photo   | blurred |   the software renderer has no shaders: stage colour only
 *   +---------------------------------+
 */
Item {
    id: framed

    property alias source: picture.source
    readonly property alias status: picture.status
    // The size of the photo as read, for its shape.
    readonly property size shape: Qt.size(picture.implicitWidth, picture.implicitHeight)
    property var faces: []
    property string unfit: Framing.Unfit.WHOLE
    // The size to read the photo at; unset: as it is.
    property alias decodeSize: picture.sourceSize

    readonly property var place: Framing.place({ width: picture.implicitWidth, height: picture.implicitHeight },
                                               { width: width, height: height }, faces, unfit)
    readonly property bool isWhole: place.mode === Framing.Mode.WHOLE

    // The blur is computed once at this size and scaled up: cheap, and it blurs far.
    readonly property int _blurEdge: 96
    readonly property int _blurRadius: 16
    // A blur fades out at its edges; drawn this much larger, they lie outside.
    readonly property real _blurOverlap: 1.2
    // The rest is the stage colour, so the photo stands out.
    readonly property real _blurStrength: 0.45

    clip: true

    Loader {
        anchors.fill: parent
        active: framed.isWhole

        sourceComponent: Rectangle {
            objectName: "backdrop"
            color: KanteStyle.stageColor

            Loader {
                id: blur

                readonly property real shrink: framed._blurEdge / Math.max(1, framed.width, framed.height)

                anchors.centerIn: parent
                width: framed.width * shrink
                height: framed.height * shrink
                scale: framed._blurOverlap / shrink
                opacity: framed._blurStrength
                active: GraphicsInfo.api !== GraphicsInfo.Software
                // Kept as one texture until something in it changes.
                layer.enabled: active
                layer.smooth: true

                sourceComponent: Item {
                    Image {
                        id: small
                        anchors.fill: parent
                        visible: false
                        source: picture.source
                        sourceSize: Qt.size(framed._blurEdge, framed._blurEdge)
                        fillMode: Image.PreserveAspectCrop
                        // There with the photo, before it fades in; so small it costs no frame.
                        asynchronous: false
                        cache: false
                    }

                    MultiEffect {
                        anchors.fill: parent
                        source: small
                        autoPaddingEnabled: false
                        blurEnabled: true
                        blur: 1
                        blurMax: framed._blurRadius
                    }
                }
            }
        }
    }

    Image {
        id: picture
        objectName: "picture"
        x: framed.place.x
        y: framed.place.y
        width: framed.place.width
        height: framed.place.height
        // The place has the photo's own shape, so this cuts nothing but rounding.
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
    }
}
