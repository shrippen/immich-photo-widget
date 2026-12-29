import QtQuick
import org.kde.kirigami as Kirigami

import "Kante"
import "Sizes.js" as Sizes

/**
 * What lies on two photos side by side: each has its date and place below, and each is reached by
 * keyboard and opens large on its own. Clicks come from PhotoControls, which asks photoAt().
 */
Item {
    id: pair

    required property var actions
    property string detail: Sizes.Detail.FULL
    property real cornerRadius: 0
    // Kept free below the texts, and what a note takes at the top.
    property real bottomRoom: 0
    property real topTaken: 0

    // As PhotoFader lays them out.
    readonly property real _half: (width - Kirigami.Units.smallSpacing) / 2

    // The photo at this place from the left.
    function photoAt(x) {
        const isSecond = actions.isPair && x >= second.x && x < second.x + second.width;
        return isSecond ? actions.partnerId : actions.photoId;
    }

    // What a screen reader says of the two
    readonly property string spoken: [first.caption, second.caption].filter(Boolean).join("; ")

    component Half: Item {
        id: half

        readonly property string caption: words.text

        property string photoId: ""
        property var info: null
        // E.g. "View the first photo large"
        property string action: ""

        function open() {
            pair.actions.showLarge(photoId);
        }

        width: pair._half
        anchors { top: parent.top; bottom: parent.bottom }
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: words.text ? i18n("%1, %2", action, words.text) : action
        Accessible.onPressAction: open()
        Keys.onReturnPressed: open()
        Keys.onEnterPressed: open()
        Keys.onSpacePressed: open()

        PhotoCaption {
            id: words
            opacity: height <= half.height && pair.topTaken <= y + textTop ? 1 : 0
            info: half.info
            lines: PhotoCaption.Lines.ONE
            detail: pair.detail
            showDateAndPlace: pair.actions.settings.showDateAndPlace === true
            showPeople: false
            cornerRadius: pair.cornerRadius
            bottomRoom: pair.bottomRoom
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        }

        // Keyboard focus
        Rectangle {
            anchors.fill: parent
            visible: half.activeFocus
            color: "transparent"
            radius: pair.cornerRadius
            border.width: KanteStyle.lineWidth
            border.color: KanteStyle.focusColor
        }
    }

    Half {
        id: first
        objectName: "firstHalf"
        anchors.left: parent.left
        photoId: pair.actions.photoId
        info: pair.actions.isPair ? pair.actions.info : null
        action: i18n("View the first photo large")
    }

    Half {
        id: second
        objectName: "secondHalf"
        anchors.right: parent.right
        photoId: pair.actions.partnerId
        info: pair.actions.isPair ? pair.actions.partnerInfo : null
        action: i18n("View the second photo large")
    }
}
