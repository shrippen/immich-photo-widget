import QtQuick
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore

import "FrameStyles.js" as Frames

PlasmoidItem {
    id: root

    readonly property var config: Plasmoid.configuration

    Plasmoid.backgroundHints: config.frameStyle === Frames.Frame.PLASMA
        ? PlasmaCore.Types.DefaultBackground : PlasmaCore.Types.NoBackground

    preferredRepresentation: fullRepresentation

    WidgetState {
        id: photoState
        settings: root.config
    }

    // What the bar and the context menu do with the photo on screen.
    PhotoActions {
        id: photoActions
        feed: photoState.feed
        settings: root.config
    }

    PhotoMenu {
        id: photoMenu
        actions: photoActions
        onChooseRequested: Plasmoid.internalAction("configure").trigger()
    }

    Plasmoid.contextualActions: photoMenu.entries

    // ---- The visible widget ----

    fullRepresentation: PhotoWidget {
        widgetState: photoState
        actions: photoActions
        widgetId: String(Plasmoid.id)
        onSettingsRequested: Plasmoid.internalAction("configure").trigger()
    }
}
