import QtQuick

import "Addresses.js" as Addresses
import "ErrorKinds.js" as Errors
import "FixedSettings.js" as Fixed
import "SourceMix.js" as Mix
import "ViewModes.js" as Views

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
    // Tells the kept photos of several widgets apart.
    property string widgetId: ""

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
        if (feed.error !== Errors.ErrorKind.NONE) {
            return feed.error;
        }
        return feed.allHidden ? Errors.ErrorKind.ALL_HIDDEN : feed.photoError;
    }

    // Never connected, or connected in the setup and not done there. A connected widget with
    // trouble (server away, key refused, wallet locked) is not set up again.
    readonly property bool settingUp: settings.serverUrl === "" || settings.keyRevision <= 0
                                      || settings.setupOpen === true

    readonly property PhotoFeed feed: PhotoFeed {
        widgetId: state.widgetId
        serverUrl: state._serverUrl
        kind: Mix.canonical(state.settings.contentSource)
        ids: Mix.ids(kind, state.settings)
        period: state.settings.period || "all"
        inSeason: state.settings.inSeason === true
        count: Fixed.read(state.settings, "photoCount")
        useAll: state.settings.useAllPhotos
        // The photo of the day comes from all photos, not only from the newest ones.
        shuffle: Fixed.read(state.settings, "shufflePhotos") || state.settings.viewMode !== Views.View.SLIDESHOW
        refreshSeconds: Fixed.read(state.settings, "refreshInterval")
        keepsPlace: state.settings.viewMode === Views.View.SLIDESHOW
        hidden: Array.from(state.settings.hiddenPhotos)
    }

    // Asks for the key and the photos again.
    function retry() {
        _loadKey();
        feed.reload();
    }

    // MAY_ASK: opening the wallet may ask for its password. ONLY_OPEN: only one which is open is read.
    enum Wallet { MAY_ASK, ONLY_OPEN }

    // Takes the wallet's key if it is another one by now, e.g. renewed by the widget. While the
    // screen is locked the wallet is left alone. done(isRead)
    function rereadKey(wallet, done) {
        const server = _serverUrl;
        const read = function() {
            _keyStore.load(server, function(ok, key) {
                if (ok && key !== "" && key !== feed.apiKey && server === state._serverUrl) {
                    feed.keyLoaded(key);
                }
                done(true);
            });
        };
        _lock.ask(function(isLocked) {
            if (isLocked) {
                done(false);
                return;
            }
            if (wallet === WidgetState.Wallet.MAY_ASK) {
                read();
                return;
            }
            _keyStore.isOpen(function(isOpen) {
                if (isOpen) {
                    read();
                    return;
                }
                done(false);
            });
        });
    }

    readonly property LockQuery _lock: LockQuery {}

    // ---- The key comes from the wallet, never from the configuration ----

    readonly property string _serverUrl: Addresses.cleanUrl(settings.serverUrl)
    property bool _waitsForKey: false
    property bool _walletLocked: false

    readonly property KeyStore _keyStore: KeyStore {}
    readonly property ErrorLog _keyLog: ErrorLog {}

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
            _walletLocked = !ok;
            if (ok) {
                feed.keyLoaded(key);
            } else {
                _keyLog.report({ kind: Errors.ErrorKind.LOCKED });
                feed.apiKey = key;
            }
            // After the list, which starts over later: until then it still says “not connected”,
            // and a frame could show that.
            Qt.callLater(_endWait, server);
        });
    }

    function _endWait(server) {
        if (server === _serverUrl) {
            _waitsForKey = false;
        }
    }

    // Later, so that several reasons at once ask for the wallet's password only once.
    Component.onCompleted: Qt.callLater(_loadKey)
    // The key of the old server must not go to the new one.
    on_ServerUrlChanged: {
        feed.apiKey = "";
        _keyLog.forget();
        Qt.callLater(_loadKey);
    }

    readonly property Connections _newKey: Connections {
        target: state.settings
        function onKeyRevisionChanged() {
            Qt.callLater(state._loadKey);
        }
    }
}
