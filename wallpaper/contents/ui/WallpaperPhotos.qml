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

    // The photos the open context menu is about.
    readonly property MenuAim aim: MenuAim {
        actions: photos.actions
    }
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

    // Held back while the wallet may still have the new key.
    readonly property string notice: _isKeyDue && !_isLocked ? "" : sentenceFor(photoState.error)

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

    // A refused key, told by the list or first by a photo, may have been renewed by the widget: the
    // wallet is read once, before saying so. While it stays refused it is looked into now and then,
    // but only an open one: opening it may ask for its password.
    readonly property bool _isKeyDue: photoState.error === Errors.ErrorKind.KEY && !_isKeyRead
    property bool _isKeyRead: false
    property bool _isRereading: false
    property bool _isLocked: false

    readonly property Lifetime _life: Lifetime {}
    readonly property var _followLater: _life.bind(function() { photos._followState(); })

    function _followState() {
        if (photoState.status === WidgetState.Status.READY) {
            _isKeyRead = false;
            _isLocked = false;
            return;
        }
        if (_isKeyDue) {
            _rereadKey();
        }
    }

    function _rereadKey() {
        if (_isRereading) {
            return;
        }
        _isRereading = true;
        const before = photoState.feed.apiKey;
        const read = _life.bind(function() {
            photos._isRereading = false;
            photos._isKeyRead = true;
            photos._isLocked = false;
        });
        photoState.rereadKey(WidgetState.Wallet.MAY_ASK, function(isRead) {
            if (!isRead) {
                photos._isRereading = false;
                photos._isLocked = true;
                return;
            }
            // With another key the list starts anew, which is queued: only then say what holds.
            if (photoState.feed.apiKey !== before) {
                Qt.callLater(read);
                return;
            }
            read();
        });
    }

    // The widget may get its new key only after the sentence.
    function _lookAgain() {
        if (_isRereading) {
            return;
        }
        _isRereading = true;
        photoState.rereadKey(WidgetState.Wallet.ONLY_OPEN, function() {
            photos._isRereading = false;
        });
    }

    // "Next" with a refused key: perhaps the widget has a new one by now.
    function next() {
        if (photoState.error === Errors.ErrorKind.KEY) {
            _lookAgain();
        }
        actions.next();
    }

    // Reads the wallet alone; the server is asked only with another key.
    property int lookTime: 15000
    Timer {
        interval: photos.lookTime
        repeat: true
        running: photoState.error === Errors.ErrorKind.KEY && photos._isKeyRead
        onTriggered: photos._lookAgain()
    }

    Connections {
        target: photoState
        function onStatusChanged() {
            photos._followState();
        }
        function onErrorChanged() {
            photos._followState();
        }
    }

    // A failed photo changes nothing by itself once the screen is unlocked.
    Timer {
        interval: photoState.feed.firstRetry
        repeat: true
        running: photos._isKeyDue && photos._isLocked
        onTriggered: photos._rereadKey()
    }

    // Other settings may name another key.
    Connections {
        target: photos.settings
        function onValueChanged(key) {
            if (key !== "hiddenPhotos") {
                photos._isKeyRead = false;
                // Nothing else may change, e.g. after a photo alone was refused.
                Qt.callLater(photos._followLater);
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

    HiddenWindow {
        id: hiddenWindow
        objectName: "hiddenWindow"
        actions: photos.actions
        feed: photoState.feed
    }

    Connections {
        target: photos.actions
        function onHiddenRequested() {
            hiddenWindow.open(photos);
        }
    }

    RestWatch {
        id: restWatch
        settings: photos.settings
        // The wallpaper opens no window that covers it.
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
        isResting: restWatch.isResting || photos.aim.isHolding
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
