import QtQuick
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore

import "FrameStyles.js" as Frames

PlasmoidItem {
    id: root

    readonly property var config: Plasmoid.configuration

    Plasmoid.backgroundHints: config.frameStyle === Frames.Frame.PLASMA
        ? PlasmaCore.Types.DefaultBackground : PlasmaCore.Types.NoBackground

    readonly property bool isInPanel: Plasmoid.formFactor === PlasmaCore.Types.Horizontal
                                      || Plasmoid.formFactor === PlasmaCore.Types.Vertical

    preferredRepresentation: isInPanel ? compactRepresentation : fullRepresentation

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

    LargeWindow {
        id: largeWindow
        actions: photoActions
        feed: photoState.feed
        widgetState: photoState
    }

    Connections {
        target: photoActions
        // Here and nowhere else: a panel widget has no full view until it is opened.
        function onSettingsRequested() {
            Plasmoid.internalAction("configure").trigger();
        }
        function onLargeRequested() {
            // While the desktop is edited, a click is about the widget, not about its photo.
            if (Plasmoid.containment?.corona?.editMode) {
                return;
            }
            // In a panel the open widget would stay over the desktop.
            if (root.isInPanel) {
                root.expanded = false;
            }
            largeWindow.open(root);
        }
    }

    // Where the photos run until the full view shows them, e.g. in a closed panel widget.
    Item {
        visible: false

        PhotoStage {
            id: photoStage
            feed: photoState.feed
            settings: root.config
            widgetId: String(Plasmoid.id)
        }
    }

    Binding {
        target: photoActions
        property: "view"
        value: photoStage.view
    }

    // ---- The visible widget ----

    compactRepresentation: CompactPhoto {
        photo: photoStage.shownSource
        orientation: Plasmoid.formFactor === PlasmaCore.Types.Vertical ? Qt.Vertical : Qt.Horizontal
        expanded: root.expanded
        onClicked: root.expanded = !wasExpanded
    }

    fullRepresentation: PhotoWidget {
        widgetState: photoState
        actions: photoActions
        stage: photoStage
    }
}
