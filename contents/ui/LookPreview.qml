import QtQuick
import org.kde.kirigami as Kirigami

import "Kante"
import "FrameStyles.js" as Frames

/**
 * The widget in small on a stretch of desktop, with a drawn photo, so frame and opacity are
 * seen at once. Colours come from the theme; no picture is loaded.
 */
Rectangle {
    id: preview

    property string frameStyle: Frames.Frame.ROUNDED
    property double photoOpacity: 1.0
    property bool showDateAndPlace: true
    property bool showPeople: true

    // What the caption looks like, with a made-up photo.
    readonly property var _sample: ({
        taken: "2019-06-15T12:00:00.000Z", place: "Hamburg", people: ["Lina", "Ruth"]
    })

    implicitHeight: Kirigami.Units.gridUnit * 12
    radius: Kirigami.Units.cornerRadius

    // The desktop behind the widget, which shows through a faint photo.
    gradient: Gradient {
        GradientStop { position: 0; color: Kirigami.Theme.highlightColor }
        GradientStop { position: 1; color: Kirigami.Theme.alternateBackgroundColor }
    }

    Accessible.role: Accessible.Graphic
    Accessible.name: i18n("Preview")

    Item {
        anchors.centerIn: parent
        width: Kirigami.Units.gridUnit * 16
        height: Kirigami.Units.gridUnit * 10
        // Smaller where there is less room, e.g. in a tile.
        scale: Math.min(1, preview.width / (width + Kirigami.Units.gridUnit),
                        preview.height / (height + Kirigami.Units.gridUnit))

        // Plasma draws this around the widget.
        Rectangle {
            id: plasmaFrame
            objectName: "frame"
            anchors.fill: parent
            visible: preview.frameStyle === Frames.Frame.PLASMA
            radius: Kirigami.Units.cornerRadius
            color: Kirigami.Theme.backgroundColor
        }

        PhotoFrame {
            anchors.fill: parent
            anchors.margins: plasmaFrame.visible ? Kirigami.Units.largeSpacing : 0
            id: photoFrame
            style: preview.frameStyle
            contentOpacity: preview.photoOpacity

            overlay: PhotoCaption {
                info: preview._sample
                showDateAndPlace: preview.showDateAndPlace
                showPeople: preview.showPeople
                cornerRadius: photoFrame.photoRadius
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            }

            // Sky, sun and two hills
            Rectangle {
                objectName: "photo"
                anchors.fill: parent
                color: Kirigami.Theme.backgroundColor
                clip: true

                Rectangle {
                    anchors.fill: parent
                    color: KanteStyle.tint(KanteStyle.highlightColor, KanteStyle.strongFillLevel)
                }

                Rectangle {
                    x: parent.width * 0.7
                    y: parent.height * 0.15
                    width: parent.height * 0.25
                    height: width
                    radius: width / 2
                    color: Kirigami.Theme.neutralTextColor
                }

                Repeater {
                    model: [-0.3, 0.45]

                    Rectangle {
                        required property double modelData

                        x: parent.width * modelData
                        y: parent.height * 0.6
                        width: parent.width
                        height: width
                        radius: width / 2
                        color: Kirigami.Theme.positiveTextColor
                    }
                }
            }
        }
    }
}
