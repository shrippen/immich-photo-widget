import QtQuick
import QtQuick.Window
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasmoid

import "ErrorKinds.js" as Errors

/**
 * What the widget does without its buttons: the photos, their pauses, date and place, and the one
 * sentence that says why there is none.
 *
 *   settings ─► WidgetState ─► PhotoStage ─► PhotoCaption
 *                    ▲ RestWatch      └► PhotoActions, for the context menu
 */
Item {
    id: photos

    // The wallpaper's configuration
    required property var settings
    required property string widgetId

    readonly property PhotoActions actions: PhotoActions {
        feed: photoState.feed
        settings: photos.settings
        view: stage.view
    }
    readonly property bool hasPhoto: stage.shownSource !== ""
    // A photo may still come: also before the first question and while the first one is read.
    readonly property bool isWaiting: !hasPhoto && photoState.status !== WidgetState.Status.FAILED
    // Only a change in the settings helps: said also over a photo, which would stay for good.
    readonly property bool needsSettings: errorTexts.needsSettings(photoState.error)
    // Failed with nothing to show, or so that it stays failed.
    readonly property bool isStuck: photoState.status === WidgetState.Status.FAILED
                                    && (!hasPhoto || needsSettings)

    readonly property string notice: _isRereading ? "" : sentenceFor(photoState.error)

    function sentenceFor(kind) {
        switch (kind) {
        case Errors.ErrorKind.NONE:
            return "";
        // The widget's sentences for these name its button, or the widget.
        case Errors.ErrorKind.ALL_HIDDEN:
            return i18n("All photos here are hidden. Right-click to show them again.");
        case Errors.ErrorKind.SERVER:
        case Errors.ErrorKind.NOT_OWN:
            return i18n("The photos come back by themselves.");
        case Errors.ErrorKind.OUT_OF_PERIOD:
            return i18n("No photos from this time. Please change the period in the settings.");
        case Errors.ErrorKind.SEARCH_AWAY:
            return i18n("The picture search of your photo server does not answer right now. It is tried again by itself; or choose another source in the settings.");
        default:
            return errorTexts.sentence(kind);
        }
    }

    // What panels leave free of the screen, so the caption is not hidden behind one.
    readonly property rect _free: Plasmoid.containment?.availableScreenRect ?? Qt.rect(0, 0, 0, 0)

    function retry() {
        _isKeyRead = false;
        photoState.retry();
    }

    // A refused key may have been renewed by the widget: the wallet is asked once, before saying
    // so. Not again while it stays refused: opening the wallet may ask for its password.
    property bool _isRereading: false
    property bool _isKeyRead: false

    function _followStatus() {
        if (photoState.status === WidgetState.Status.READY) {
            _isKeyRead = false;
            return;
        }
        const isRefused = photoState.status === WidgetState.Status.FAILED
                          && photoState.feed.error === Errors.ErrorKind.KEY;
        if (!isRefused || _isKeyRead || _isRereading) {
            return;
        }
        _isRereading = true;
        photoState.rereadKey(function(isRead) {
            photos._isRereading = false;
            photos._isKeyRead = isRead;
        });
    }

    Connections {
        target: photoState
        function onStatusChanged() {
            photos._followStatus();
        }
    }

    // Other settings may name another key.
    Connections {
        target: photos.settings
        function onValueChanged(key) {
            if (key !== "hiddenPhotos") {
                photos._isKeyRead = false;
            }
        }
    }

    ErrorTexts {
        id: errorTexts
    }

    WidgetState {
        id: photoState
        settings: photos.settings
        widgetId: photos.widgetId
    }

    RestWatch {
        id: restWatch
        settings: photos.settings
        // The wallpaper opens no window of its own.
        ownWindow: QtObject {
            readonly property bool active: false
        }
        screenGeometry: Qt.rect(photos.Screen.virtualX, photos.Screen.virtualY, photos.width, photos.height)
    }

    Binding {
        target: photoState.feed
        property: "isUnwatched"
        value: restWatch.isUnwatched
    }

    PhotoStage {
        id: stage
        feed: photoState.feed
        settings: photos.settings
        widgetId: photos.widgetId
        isResting: restWatch.isResting
    }

    // Date and place, below each of two photos, which PhotoFader lays out so.
    component Caption: PhotoCaption {
        anchors.bottom: parent.bottom
        width: photos.actions.isPair ? (photos.width - Kirigami.Units.smallSpacing) / 2 : photos.width
        lines: photos.actions.isPair ? PhotoCaption.Lines.ONE : PhotoCaption.Lines.WRAPPED
        showDateAndPlace: photos.settings.showDateAndPlace
        showPeople: false
        bottomRoom: photos._free.height > 0 ? Math.max(0, photos.height - photos._free.y - photos._free.height) : 0
    }

    Caption {
        anchors.left: parent.left
        info: photos.hasPhoto ? photos.actions.info : null
    }

    Caption {
        objectName: "secondCaption"
        anchors.right: parent.right
        visible: photos.actions.isPair
        info: photos.actions.isPair ? photos.actions.partnerInfo : null
    }
}
