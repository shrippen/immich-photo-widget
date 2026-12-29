import QtQuick
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami

import "FrameStyles.js" as Frames

PlasmoidItem {
    id: root

    readonly property var config: Plasmoid.configuration

    Plasmoid.backgroundHints: config.frameStyle === Frames.Frame.PLASMA
        ? PlasmaCore.Types.DefaultBackground : PlasmaCore.Types.NoBackground

    // The logo with its whole address: not every place in Plasma finds the path in metadata.json
    // ("/icons/widget.svg", inside the package).
    Plasmoid.icon: Qt.resolvedUrl("../icons/widget.svg")

    readonly property bool isInPanel: Plasmoid.formFactor === PlasmaCore.Types.Horizontal
                                      || Plasmoid.formFactor === PlasmaCore.Types.Vertical

    preferredRepresentation: isInPanel ? compactRepresentation : fullRepresentation

    // The size of a new widget on the desktop, large enough for the setup: Plasma takes it from
    // this item (AppletsLayout::createContainerForApplet), not from the layout of the full view.
    // No switchWidth and switchHeight: they would turn every smaller widget into the panel icon.
    width: Kirigami.Units.gridUnit * 22
    height: Kirigami.Units.gridUnit * 18

    WidgetState {
        id: photoState
        settings: root.config
        widgetId: String(Plasmoid.id)
    }

    ChoiceSharer {
        id: sharer
        settings: root.config
        widgetId: String(Plasmoid.id)
        isSettingUp: photoState.settingUp
    }

    // Also false again: "Undo" after a removal.
    Connections {
        target: Plasmoid
        function onDestroyedChanged(isRemoved) {
            sharer.isRemoved = isRemoved;
        }
    }

    // During the setup the popup stays while the key is fetched in the browser, and the widget on
    // the desktop takes the keyboard.
    hideOnWindowDeactivate: !photoState.settingUp

    Binding {
        when: photoState.settingUp && !root.isInPanel
        target: Plasmoid
        property: "status"
        value: PlasmaCore.Types.AcceptingInputStatus
    }

    // Nobody looks: locked screen, a full screen window, or the battery.
    RestWatch {
        id: restWatch
        settings: root.config
        ownWindow: largeWindow
        screenGeometry: Plasmoid.containment?.screenGeometry ?? Qt.rect(0, 0, 0, 0)
    }

    Binding {
        target: photoState.feed
        property: "isUnwatched"
        value: restWatch.isUnwatched
    }

    // What the bar and the context menu do with the photo on screen.
    PhotoActions {
        id: photoActions
        feed: photoState.feed
        settings: root.config
        isSettingUp: photoState.settingUp
    }

    PhotoMenu {
        id: photoMenu
        actions: photoActions
        onChooseRequested: Plasmoid.internalAction("configure").trigger()
    }

    Plasmoid.contextualActions: photoMenu.entries

    Connections {
        target: Plasmoid
        function onContextualActionsAboutToShow() {
            photoMenu.aim.open();
        }
    }

    LargeWindow {
        id: largeWindow
        actions: photoActions
        feed: photoState.feed
        widgetState: photoState
    }

    HiddenWindow {
        id: hiddenWindow
        actions: photoActions
        feed: photoState.feed
    }

    Connections {
        target: photoActions
        function onHiddenRequested() {
            hiddenWindow.open(root);
        }
        // Here and nowhere else: a panel widget has no full view until it is opened.
        function onSettingsRequested() {
            Plasmoid.internalAction("configure").trigger();
        }
        function onLargeRequested(photoId) {
            // While the desktop is edited, a click is about the widget, not about its photo.
            if (Plasmoid.containment?.corona?.editMode) {
                return;
            }
            // In a panel the open widget would stay over the desktop.
            if (root.isInPanel) {
                root.expanded = false;
            }
            largeWindow.open(root);
            // The second of two, asked for once the view shows one at a time.
            if (photoId !== photoActions.photoId) {
                photoActions.show(photoId);
            }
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
            isResting: restWatch.isResting || photoMenu.aim.isHolding || photoActions.isKeyed
            isEnlarged: largeWindow.visible
            isAreaSeen: !root.isInPanel || root.expanded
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
        faces: photoStage.shownFaces
        logo: Plasmoid.icon
        info: photoActions.info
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
