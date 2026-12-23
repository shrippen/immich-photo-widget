import QtQuick
import org.kde.kirigami as Kirigami
import org.kde.plasma.components 3.0 as PlasmaComponents3

import "ViewModes.js" as Views

/** The widget in full: the photo in its frame, with buttons and messages on it. */
Item {
    id: widget

    required property var widgetState
    required property var actions
    required property string widgetId

    signal settingsRequested()

    readonly property var settings: widgetState.settings
    readonly property string problem: widgetState.error
    readonly property bool isBusy: widgetState.status === WidgetState.Status.LOADING
    readonly property bool isEmpty: widgetState.feed.photos.length === 0 || !view.item || view.item.shownId === ""

    implicitWidth:  Kirigami.Units.gridUnit * 20
    implicitHeight: Kirigami.Units.gridUnit * 15

    PhotoFrame {
        id: photoFrame
        anchors.fill: parent
        style: widget.settings.frameStyle

        Loader {
            id: view
            anchors.fill: parent
            opacity: widget.settings.widgetOpacity
            sourceComponent: widget.settings.viewMode === Views.View.SLIDESHOW ? slideshow : dailyPhoto
        }

        overlay: [
            PlasmaComponents3.BusyIndicator {
                anchors.centerIn: parent
                visible: widget.isBusy && widget.widgetState.feed.photos.length === 0
            },
            PhotoControls {
                anchors.fill: parent
                actions: widget.actions
                cornerRadius: photoFrame.photoRadius
                bottomTaken: messages.noteRoom
            },
            MessageView {
                id: messages
                anchors.fill: parent
                problem: widget.problem
                hasPhoto: !widget.isEmpty
                loading: widget.isBusy
                allHidden: widget.widgetState.feed.allHidden
                onShowHiddenRequested: widget.actions.showHidden()
                onSettingsRequested: widget.settingsRequested()
                onRetryRequested: widget.widgetState.retry()
            }
        ]
    }

    Binding {
        target: widget.actions
        property: "view"
        value: view.item
    }

    Component {
        id: slideshow
        SlideshowView {
            feed: widget.widgetState.feed
            intervalSeconds: widget.settings.slideshowInterval
        }
    }

    Component {
        id: dailyPhoto
        DailyPhotoView {
            feed: widget.widgetState.feed
            widgetId: widget.widgetId
            sourceId: widget.widgetState.feed.chosenSource
            resetHour: widget.settings.dailyResetHour
        }
    }
}
