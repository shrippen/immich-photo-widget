import QtQuick
import QtQuick.Window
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
    // Nothing shows and nothing is on its way.
    readonly property bool isStuck: !hasPhoto && photoState.status === WidgetState.Status.FAILED

    readonly property string notice: {
        if (_isRereading) {
            return "";
        }
        switch (photoState.error) {
        case Errors.ErrorKind.NONE:
            return "";
        // The widget's sentences for these name its button, or the widget.
        case Errors.ErrorKind.ALL_HIDDEN:
            return i18n("All photos here are hidden. Right-click to show them again.");
        case Errors.ErrorKind.SERVER:
        case Errors.ErrorKind.NOT_OWN:
            return i18n("The photos come back by themselves.");
        default:
            return errorTexts.sentence(photoState.error);
        }
    }

    // What panels leave free of the screen, so the caption is not hidden behind one.
    readonly property rect _free: Plasmoid.containment?.availableScreenRect ?? Qt.rect(0, 0, 0, 0)

    function retry() {
        photoState.retry();
    }

    // A refused key may have been renewed by the widget: the wallet is asked once per try, before
    // saying so. Only another key starts a new try, so this cannot go in circles.
    property bool _isRereading: false

    Connections {
        target: photoState
        function onStatusChanged() {
            const isRefused = photoState.status === WidgetState.Status.FAILED
                              && photoState.feed.error === Errors.ErrorKind.KEY;
            if (!isRefused || photos._isRereading) {
                return;
            }
            photos._isRereading = true;
            photoState.rereadKey(function() { photos._isRereading = false; });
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

    PhotoCaption {
        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        info: photos.hasPhoto ? photos.actions.info : null
        showDateAndPlace: photos.settings.showDateAndPlace
        showPeople: false
        bottomRoom: photos._free.height > 0 ? Math.max(0, photos.height - photos._free.y - photos._free.height) : 0
    }
}
