import QtQuick

import "Choice.js" as Choice
import "ErrorKinds.js" as Errors
import "ImmichApi.js" as API
import "PhotoSource.js" as Source

/**
 * The state of the widget: fetches the key, sets up the photos from the settings and says whether
 * something is on its way or wrong.
 *
 *   settings ──► KeyStore (key of the server) ──► PhotoFeed ──► status, error
 */
QtObject {
    id: state

    // Has the properties of Plasmoid.configuration.
    required property var settings

    // LOADING: waits for the key or for photos. FAILED: nothing on its way, and something is wrong.
    enum Status { LOADING, FAILED, READY }

    readonly property int status: {
        if (_waitsForKey || feed.loading) {
            return WidgetState.Status.LOADING;
        }
        return error !== Errors.ErrorKind.NONE ? WidgetState.Status.FAILED : WidgetState.Status.READY;
    }

    // What is wrong, also while the next try is on its way. Nothing is known before the key is there.
    readonly property string error: {
        if (_waitsForKey) {
            return Errors.ErrorKind.NONE;
        }
        if (_walletLocked) {
            return Errors.ErrorKind.LOCKED;
        }
        return feed.error !== Errors.ErrorKind.NONE ? feed.error : feed.photoError;
    }

    readonly property PhotoFeed feed: PhotoFeed {
        serverUrl: state._serverUrl
        kind: state.settings.contentSource
        ids: {
            switch (kind) {
            case Source.Kind.ALBUM:
                return Choice.ids(state.settings.albumId);
            case Source.Kind.PEOPLE:
                return Choice.ids(state.settings.personId);
            default:
                return [];
            }
        }
        count: state.settings.photoCount
        useAll: state.settings.useAllPhotos
        // The photo of the day comes from all photos, not only from the newest ones.
        shuffle: state.settings.shufflePhotos || state.settings.viewMode !== "slideshow"
        refreshSeconds: state.settings.refreshInterval
        keepsPlace: state.settings.viewMode === "slideshow"
    }

    // Asks for the key and the photos again.
    function retry() {
        _loadKey();
        feed.reload();
    }

    // ---- The key comes from the wallet, never from the configuration ----

    readonly property string _serverUrl: API.cleanUrl(settings.serverUrl)
    property bool _waitsForKey: false
    property bool _walletLocked: false

    readonly property KeyStore _keyStore: KeyStore {}

    function _loadKey() {
        const server = _serverUrl;
        _walletLocked = false;
        _waitsForKey = server !== "";
        if (!_waitsForKey) {
            return;
        }

        _keyStore.load(server, function(ok, key) {
            // The address changed meanwhile: its own key is on the way.
            if (server !== state._serverUrl) {
                return;
            }
            _waitsForKey = false;
            _walletLocked = !ok;
            feed.apiKey = key;
        });
    }

    // Later, so that several reasons at once ask for the wallet's password only once.
    Component.onCompleted: Qt.callLater(_loadKey)
    // The key of the old server must not go to the new one.
    on_ServerUrlChanged: {
        feed.apiKey = "";
        Qt.callLater(_loadKey);
    }

    readonly property Connections _newKey: Connections {
        target: state.settings
        function onKeyRevisionChanged() {
            Qt.callLater(state._loadKey);
        }
    }
}
