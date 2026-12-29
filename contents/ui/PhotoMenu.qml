import QtQuick
import org.kde.plasma.core as PlasmaCore

/** The entries of the context menu; Plasma adds its own, e.g. the settings. */
QtObject {
    id: menu

    required property var actions

    // The photo the open menu is about.
    readonly property MenuAim aim: MenuAim {
        actions: menu.actions
    }

    signal chooseRequested()

    readonly property list<PlasmaCore.Action> entries: [
        PlasmaCore.Action {
            text: i18n("View large")
            icon.name: "view-fullscreen"
            visible: menu.actions.hasPhoto
            onTriggered: menu.aim.act(menu.actions.showLarge)
        },
        PlasmaCore.Action {
            text: i18n("Next photo")
            icon.name: "media-skip-forward"
            visible: menu.actions.canBrowse
            onTriggered: menu.aim.act(menu.actions.next)
        },
        PlasmaCore.Action {
            text: menu.actions.paused ? i18n("Resume") : i18n("Pause")
            icon.name: menu.actions.paused ? "media-playback-start" : "media-playback-pause"
            visible: menu.actions.canBrowse
            onTriggered: menu.aim.act(menu.actions.togglePause)
        },
        PlasmaCore.Action {
            text: menu.aim.isFavorite ? i18n("Remove from favorites") : i18n("Add to favorites")
            icon.name: menu.aim.isFavorite ? "love" : "love-symbolic"
            visible: menu.actions.hasPhoto && !menu.aim.isPair
            onTriggered: menu.aim.act(menu.actions.toggleFavorite)
        },
        PlasmaCore.Action {
            text: i18n("Don't show this photo again")
            icon.name: "view-hidden"
            visible: menu.actions.hasPhoto && !menu.aim.isPair
            onTriggered: menu.aim.act(menu.actions.hide)
        },
        PlasmaCore.Action {
            text: i18n("Show hidden photos again")
            icon.name: "view-visible"
            visible: menu.actions.hasHidden
            onTriggered: menu.aim.act(menu.actions.showHidden)
        },
        PlasmaCore.Action {
            isSeparator: true
        },
        PlasmaCore.Action {
            text: i18n("Choose photos…")
            icon.name: "view-preview"
            onTriggered: menu.aim.act(function() { menu.chooseRequested(); })
        }
    ]
}
