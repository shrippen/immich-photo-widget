import QtQuick
import org.kde.kirigami as Kirigami
import org.kde.plasma.components 3.0 as PlasmaComponents3

import "ErrorKinds.js" as Errors
import "Sizes.js" as Sizes

/** The widget in full: the photo in its frame, with buttons and messages on it. */
Item {
    id: widget

    required property var widgetState
    required property var actions
    // The PhotoStage; it moves in here and stays alive when this view goes.
    required property Item stage

    signal settingsRequested()

    readonly property var settings: widgetState.settings
    readonly property string problem: widgetState.error
    readonly property bool isBusy: widgetState.status === WidgetState.Status.LOADING
    readonly property bool isEmpty: widgetState.feed.photos.length === 0 || actions.photoId === ""
    readonly property string detail: Sizes.detailFor(width, height, Kirigami.Units.gridUnit)

    implicitWidth:  Kirigami.Units.gridUnit * 20
    implicitHeight: Kirigami.Units.gridUnit * 15

    PhotoFrame {
        id: photoFrame
        anchors.fill: parent
        style: widget.settings.frameStyle
        contentOpacity: widget.settings.widgetOpacity
        lacksPhoto: !widget.stage.view || !widget.stage.view.isCovering

        Item {
            id: place
            anchors.fill: parent
        }

        overlay: [
            PlasmaComponents3.BusyIndicator {
                objectName: "busy"
                // Also while the first picture of a list loads.
                readonly property bool _awaitsPicture: widget.actions.photoId === ""
                                                       && widget.problem === Errors.ErrorKind.NONE
                anchors.centerIn: parent
                visible: widget.widgetState.feed.photos.length === 0 ? widget.isBusy : _awaitsPicture
            },
            PhotoOverlay {
                anchors.fill: parent
                actions: widget.actions
                detail: widget.detail
                cornerRadius: photoFrame.photoRadius
                problem: widget.problem
                hasPhoto: !widget.isEmpty
                loading: widget.isBusy
                onSettingsRequested: widget.settingsRequested()
                onRetryRequested: widget.widgetState.retry()
            }
        ]
    }

    Component.onCompleted: stage.parent = place
}
