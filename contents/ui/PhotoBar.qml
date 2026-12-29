import QtQuick
import org.kde.kirigami as Kirigami
import org.kde.plasma.components 3.0 as PlasmaComponents3

import "Kante"
import "KantePlasma"

/**
 * Back, pause, next, favorite and "large" on the photo. Seen while the mouse points at the widget,
 * a while after a tap, or while a button has the keyboard focus; unseen it takes no click and no
 * tap. In the large view "hide" stands in for "large". A narrow widget drops "large" first, then favorite, pause and back.
 */
FocusScope {
    id: bar

    required property var actions
    property bool pointed: false
    property bool covered: false
    // False in the large view itself.
    property bool canEnlarge: true
    // The width there is for the bar.
    property real room: 0

    readonly property real buttonSize: Kirigami.Units.iconSizes.medium + Kirigami.Units.smallSpacing * 2
    readonly property int fitting: Math.floor((room - Kirigami.Units.smallSpacing * 2) / buttonSize)
    // How long a tap on the photo keeps the bar there.
    property int revealTime: 4000
    readonly property bool isShown: pointed || activeFocus || revealing.running

    function reveal() {
        revealing.restart();
    }
    // A slideshow has three buttons before the favorite.
    readonly property int favoriteRank: actions.canBrowse ? 4 : 1

    implicitWidth: buttons.implicitWidth + Kirigami.Units.smallSpacing * 2
    implicitHeight: buttons.implicitHeight + Kirigami.Units.smallSpacing * 2
    visible: actions.hasPhoto && !covered
    // Transparent, not invisible: Tab must still reach the buttons.
    opacity: isShown ? 1 : 0

    Timer {
        id: revealing
        interval: bar.revealTime
    }

    Behavior on opacity {
        NumberAnimation {
            duration: Kirigami.Units.longDuration
        }
    }

    component BarButton: KantePlasmaToolButton {
        id: button
        implicitWidth: bar.buttonSize
        implicitHeight: bar.buttonSize
        display: PlasmaComponents3.ToolButton.IconOnly
        // A click with the mouse must not keep the bar on the photo.
        focusPolicy: Qt.TabFocus
        Accessible.name: text
        Accessible.role: Accessible.Button
        // Using the bar keeps it: a finger does not point.
        onClicked: {
            if (revealing.running) {
                bar.reveal();
            }
            if (activeFocus) {
                bar.actions.keysHere();
            }
        }
        Keys.onPressed: event => {
            const isEnter = event.key === Qt.Key_Return || event.key === Qt.Key_Enter;
            event.accepted = button.isRepeat(event) || isEnter;
            if (isEnter && !event.isAutoRepeat) {
                button.clicked();
            }
        }
        Keys.onReleased: event => event.accepted = button.isRepeat(event)

        // Held down, these would hide or flip one photo after the other. Qt tells a release with
        // each repeat, too, and takes that of Space for a click.
        function isRepeat(event) {
            return event.isAutoRepeat && [Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(event.key);
        }

        PlasmaComponents3.ToolTip {
            text: button.text
        }
    }

    // Lets the photo through a little, readable on light and dark ones.
    // Empty and behind the buttons: only its ground may be faint.
    KanteFloatingCard {
        objectName: "barCard"
        anchors.fill: parent
        opacity: 0.85
    }

    Row {
        id: buttons
        anchors.centerIn: parent

        BarButton {
            objectName: "back"
            visible: bar.actions.canBrowse && bar.fitting >= 2
            text: i18n("Previous photo")
            // As in KDE: where right is back, the arrows swap.
            icon.name: mirrored ? "go-next" : "go-previous"
            onClicked: bar.actions.back()
        }

        BarButton {
            objectName: "pause"
            visible: bar.actions.canBrowse && bar.fitting >= 3
            text: bar.actions.paused ? i18n("Resume") : i18n("Pause")
            icon.name: bar.actions.paused ? "media-playback-start" : "media-playback-pause"
            onClicked: bar.actions.togglePause()
        }

        BarButton {
            objectName: "next"
            visible: bar.actions.canBrowse && bar.fitting >= 1
            text: i18n("Next photo")
            icon.name: mirrored ? "go-previous" : "go-next"
            onClicked: bar.actions.next()
        }

        BarButton {
            objectName: "favorite"
            visible: !bar.actions.isPair && bar.fitting >= bar.favoriteRank
            text: bar.actions.isFavorite ? i18n("Remove from favorites") : i18n("Add to favorites")
            // Breeze "love" is a filled red heart in large sizes, so the pale one is another icon.
            icon.name: bar.actions.isFavorite ? "love" : "love-symbolic"
            icon.color: bar.actions.isFavorite ? Kirigami.Theme.negativeTextColor
                                               : Kirigami.Theme.disabledTextColor
            onClicked: bar.actions.toggleFavorite()
        }

        // Only here: the widget has it in its context menu, the large view has none.
        BarButton {
            objectName: "hide"
            visible: !bar.canEnlarge && !bar.actions.isPair && bar.fitting > bar.favoriteRank
            text: i18n("Don't show this photo again")
            icon.name: "view-hidden"
            onClicked: bar.actions.hide()
        }

        BarButton {
            objectName: "large"
            // Without the favorite it moves up.
            visible: bar.canEnlarge && bar.fitting >= bar.favoriteRank + (bar.actions.isPair ? 0 : 1)
            text: i18n("View large")
            icon.name: "view-fullscreen"
            onClicked: bar.actions.showLarge()
        }
    }

    // Keeps touches off the unseen buttons; the first one only shows them. It stays while pressed:
    // Qt makes up a hover under a resting finger, and the bar counts as shown before the release.
    MouseArea {
        anchors.fill: parent
        visible: !bar.isShown || pressed
        onClicked: bar.reveal()
    }
}
