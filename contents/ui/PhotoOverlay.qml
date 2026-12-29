import QtQuick

/** What lies over the photo: caption, bar and notes, and above them what is wrong. */
Item {
    id: overlay

    required property var actions
    property alias problem: message.problem
    property alias hasPhoto: message.hasPhoto
    property alias loading: message.loading
    property alias lostToNewKey: message.lostToNewKey
    property alias word: message.word
    property alias detail: controls.detail
    property alias cornerRadius: controls.cornerRadius

    signal retryRequested()

    function focusPhoto() {
        controls.focusPhoto();
    }

    PhotoControls {
        id: controls
        anchors.fill: parent
        actions: overlay.actions
        bottomTaken: message.noteRoom
        covered: message.covers
    }

    MessageView {
        id: message
        anchors.fill: parent
        // "Undo" first; the message stays long enough.
        visible: !controls.undoShown
        lift: controls.barSpace
        onSettingsRequested: overlay.actions.openSettings()
        onRetryRequested: overlay.retryRequested()
        onShowHiddenRequested: overlay.actions.showHidden()
    }
}
