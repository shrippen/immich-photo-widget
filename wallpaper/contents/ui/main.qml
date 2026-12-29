import QtQuick
import QtQuick.Window
import org.kde.kirigami as Kirigami
import org.kde.plasma.components 3.0 as PlasmaComponents3
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid

/**
 * The photos of the widget as the wallpaper.
 *
 *   ground, and on it one sentence while there is no photo, or where only the settings help
 *   └─ WallpaperPhotos, not on the lock screen: nothing there may ask the wallet
 */
WallpaperItem {
    id: root

    // The greeter of the lock screen loads the wallpaper too, with its own settings and database.
    readonly property bool isLockScreen: Qt.application.name === "kscreenlocker_greet"

    readonly property var _photos: photos.item
    readonly property var _actions: _photos ? _photos.actions : null
    readonly property bool _hasPhoto: _photos !== null && _photos.hasPhoto
    readonly property bool _isPair: _photos !== null && _photos.aim.isPair
    // Said over the photo, too.
    readonly property bool _mustTell: _photos !== null && _photos.needsSettings
    // The splash screen of the login waits for the first photo, but not for long.
    readonly property int _splashWait: 5000
    property bool _isLate: false

    loading: _photos !== null && _photos.isWaiting && !_isLate

    contextualActions: [
        PlasmaCore.Action {
            text: i18n("Next photo")
            icon.name: "media-skip-forward"
            visible: root._actions !== null && root._actions.canBrowse
            onTriggered: root._photos.aim.act(root._actions.next)
        },
        PlasmaCore.Action {
            text: i18n("Don't show this photo again")
            icon.name: "view-hidden"
            visible: root._actions !== null && root._actions.hasPhoto && !root._isPair
            onTriggered: root._photos.aim.act(root._actions.hide)
        },
        // With two side by side, "this photo" would not say which one.
        PlasmaCore.Action {
            text: i18n("Don't show the left photo again")
            icon.name: "view-hidden"
            visible: root._isPair
            onTriggered: root._photos.aim.act(root._actions.hide)
        },
        PlasmaCore.Action {
            text: i18n("Don't show the right photo again")
            icon.name: "view-hidden"
            visible: root._isPair
            onTriggered: root._photos.aim.act(function(left, right) { root._actions.hide(right); })
        },
        PlasmaCore.Action {
            text: i18n("Show hidden photos again")
            icon.name: "view-visible"
            visible: root._actions !== null && root._actions.hasHidden
            onTriggered: root._photos.aim.act(root._actions.showHidden)
        },
        PlasmaCore.Action {
            text: i18n("Check again")
            icon.name: "view-refresh"
            visible: root._photos !== null && root._photos.isStuck
            onTriggered: root._photos.aim.act(root._photos.retry)
        }
    ]

    // The menu is the desktop's, and only the desktop tells: the Plasmoid of a wallpaper does not.
    Connections {
        target: root.parent?.plasmoid ?? null
        function onContextualActionsAboutToShow() {
            root._photos?.aim.open();
        }
    }

    Timer {
        interval: root._splashWait
        running: true
        onTriggered: root._isLate = true
    }

    // Plasma keeps a change made here only once it is written.
    Connections {
        target: root.configuration
        function onValueChanged(key) {
            if (key === "hiddenPhotos") {
                root.configuration.writeConfig();
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        color: Kirigami.Theme.backgroundColor
    }

    Loader {
        id: photos
        anchors.fill: parent
        active: !root.isLockScreen
        sourceComponent: WallpaperPhotos {
            settings: root.configuration
            // Each screen keeps its own photos for while the server is away.
            widgetId: "wallpaper-" + (Plasmoid.containment?.id ?? Screen.name)
        }
    }

    // A calm ground under the sentence, where it lies on a photo.
    Rectangle {
        anchors.fill: notice
        anchors.margins: -Kirigami.Units.largeSpacing
        visible: notice.visible && root._hasPhoto
        color: Kirigami.Theme.backgroundColor
        radius: Kirigami.Units.cornerRadius
    }

    PlasmaComponents3.Label {
        id: notice
        objectName: "notice"
        anchors.centerIn: parent
        width: Math.min(implicitWidth, parent.width - Kirigami.Units.gridUnit * 4)
        visible: (!root._hasPhoto || root._mustTell) && text !== ""
        text: root.isLockScreen ? i18n("Photos are not shown on the lock screen.")
                                : root._photos ? root._photos.notice : ""
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        horizontalAlignment: Text.AlignHCenter
        Accessible.role: Accessible.StaticText
        Accessible.name: text
    }
}
