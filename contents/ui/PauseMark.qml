import QtQuick
import org.kde.kirigami as Kirigami

import "Kante"

/** In the corner of the photo while the slideshow is paused: the bar is gone without the mouse. */
Rectangle {
    required property var actions

    visible: actions.paused
    width: Kirigami.Units.iconSizes.small + Kirigami.Units.smallSpacing * 2
    height: width
    radius: width / 2
    // As the shade of the caption: readable on any photo.
    color: Qt.alpha(KanteStyle.stageColor, 0.8)

    Accessible.role: Accessible.Graphic
    Accessible.name: i18n("Slideshow paused")
    Accessible.ignored: !visible

    Kirigami.Icon {
        anchors.centerIn: parent
        width: Kirigami.Units.iconSizes.small
        height: width
        source: "media-playback-pause"
        color: KanteStyle.stageTextColor
        isMask: true
    }
}
