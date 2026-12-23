import QtQuick
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import org.kde.plasma.components 3.0 as PlasmaComponents3

import "ViewModes.js" as Views

PlasmoidItem {
    id: root

    readonly property var config: Plasmoid.configuration

    Plasmoid.backgroundHints: config.noBorder ? PlasmaCore.Types.NoBackground
                                              : PlasmaCore.Types.DefaultBackground

    preferredRepresentation: fullRepresentation

    WidgetState {
        id: widgetState
        settings: root.config
    }

    // What the bar and the context menu do with the photo on screen.
    PhotoActions {
        id: photoActions
        feed: widgetState.feed
        settings: root.config
    }

    PhotoMenu {
        id: photoMenu
        actions: photoActions
        onChooseRequested: Plasmoid.internalAction("configure").trigger()
    }

    Plasmoid.contextualActions: photoMenu.entries

    // ---- The visible widget ----

    fullRepresentation: Item {
        id: widget

        readonly property string problem: widgetState.error
        readonly property bool isBusy: widgetState.status === WidgetState.Status.LOADING
        readonly property bool isEmpty: widgetState.feed.photos.length === 0 || !view.item || view.item.shownId === ""

        implicitWidth:  Kirigami.Units.gridUnit * 20
        implicitHeight: Kirigami.Units.gridUnit * 15

        Loader {
            id: view
            anchors.fill: parent
            opacity: root.config.widgetOpacity
            sourceComponent: root.config.viewMode === Views.View.SLIDESHOW ? slideshow : dailyPhoto
        }

        Binding {
            target: photoActions
            property: "view"
            value: view.item
        }

        Component {
            id: slideshow
            SlideshowView {
                feed: widgetState.feed
                intervalSeconds: root.config.slideshowInterval
            }
        }

        Component {
            id: dailyPhoto
            DailyPhotoView {
                feed: widgetState.feed
                widgetId: String(Plasmoid.id)
                sourceId: widgetState.feed.chosenSource
                resetHour: root.config.dailyResetHour
            }
        }

        PlasmaComponents3.BusyIndicator {
            anchors.centerIn: parent
            visible: widget.isBusy && widgetState.feed.photos.length === 0
        }

        PhotoControls {
            anchors.fill: parent
            actions: photoActions
        }

        MessageView {
            anchors.fill: parent
            problem: widget.problem
            hasPhoto: !widget.isEmpty
            loading: widget.isBusy
            allHidden: widgetState.feed.allHidden
            onShowHiddenRequested: photoActions.showHidden()
            onSettingsRequested: Plasmoid.internalAction("configure").trigger()
            onRetryRequested: widgetState.retry()
        }
    }
}
