import QtQuick

/** What lies over the photo: the bar and notes, and above them what is wrong. */
Item {
    id: overlay

    required property var actions
    property alias problem: message.problem
    property alias hasPhoto: message.hasPhoto
    property alias loading: message.loading

    signal settingsRequested()
    signal retryRequested()

    Connections {
        target: overlay.actions
        function onSettingsRequested() {
            overlay.settingsRequested();
        }
    }

    PhotoControls {
        id: controls
        anchors.fill: parent
        actions: overlay.actions
    }

    MessageView {
        id: message
        anchors.fill: parent
        // "Undo" first; the message stays long enough.
        visible: !controls.undoShown
        lift: controls.barSpace
        onSettingsRequested: overlay.settingsRequested()
        onRetryRequested: overlay.retryRequested()
        onShowHiddenRequested: overlay.actions.showHidden()
    }
}
