import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

import "Kante"
import "ErrorKinds.js" as Errors
import "Permissions.js" as Permissions
import "PhotoSource.js" as Source

SettingsPage {
    id: connectionPage

    // The field shows the stored address. The setting changes only once connecting worked, so it
    // never names a server without a key.
    onCfg_serverUrlChanged: {
        _showFields();
        Qt.callLater(_askOnce);
    }
    // Plasma writes the settings one by one, so the question waits until both are there.
    onCfg_keyRevisionChanged: Qt.callLater(_askOnce)
    Component.onCompleted: Qt.callLater(_askOnce)
    // Later, once address and revision are both there
    onConnectionTaken: Qt.callLater(_showStored)

    property string _status: ""
    property int    _statusKind: KanteCallout.Kind.Info
    property bool   _isConnecting: false
    // At the fields although connected: after "Change".
    property bool   _isEditing: false

    // What the server said about the stored connection, see ConnectionCard.Check
    property int    _check: ConnectionCard.Check.CHECKING
    // Why it was refused, above the fields
    property string _refusal: ""
    property bool   _hasAsked: false
    // The optional rights the stored key does not have
    property var    _lacking: []
    // What to warn about: memory.read, which older keys lack, only once its source is chosen.
    readonly property var _toWarn: _lacking.filter(function(right) {
        return right !== Permissions.Right.MEMORIES || cfg_contentSource === Source.Kind.MEMORIES;
    })
    // Counts the questions; the answer to an earlier one is dropped.
    property int    _turn: 0

    // An address, and a key saved at some time
    readonly property bool _isStored: cfg_serverUrl !== "" && cfg_keyRevision > 0
    readonly property bool _showsCard: _isStored && !_isEditing && _check !== ConnectionCard.Check.REFUSED

    readonly property bool _canConnect: serverUrlField.text !== "" && apiKeyField.text !== ""
                                        && !_isConnecting && !_showsCard

    ServerLink {
        id: serverLink
    }

    ErrorTexts {
        id: errorTexts
    }

    RightTexts {
        id: rightTexts
    }

    function _askOnce() {
        if (_hasAsked || !_isStored) {
            return;
        }
        _ask();
    }

    // Address and key in the fields belong together: never one replaced without the other, or a
    // typed key would go to an address it was not typed for. A running attempt keeps both.
    function _showFields() {
        if (_isConnecting) {
            return;
        }
        serverUrlField.text = cfg_serverUrl;
        apiKeyField.clear();
    }

    // The widget connected meanwhile: show that, not what was found before. A running attempt of
    // the user's goes on; its outcome is newer. Should it fail, the fields stay as they are, and
    // "Cancel" leads to the new connection, asked anew.
    function _showStored() {
        if (_isConnecting) {
            _isEditing = true;
            _check = ConnectionCard.Check.CHECKING;
            return;
        }
        _showFields();
        _turn++;
        _isEditing = false;
        _status = "";
        _refusal = "";
        _lacking = [];
        _check = ConnectionCard.Check.CHECKING;
        _hasAsked = false;
        _askOnce();
    }

    // Asks the server with the stored key. Writes no setting.
    function _ask() {
        const turn = ++_turn;
        _hasAsked = true;
        _check = ConnectionCard.Check.CHECKING;
        serverLink.checkStored(cfg_serverUrl, function(err, lacking) {
            if (turn !== _turn) {
                return;
            }
            if (!err) {
                _lacking = lacking;
                _check = ConnectionCard.Check.CONNECTED;
                return;
            }
            _check = _checkOf(err.kind);
            if (_check === ConnectionCard.Check.REFUSED) {
                _refusal = errorTexts.refusal(err);
            }
        });
    }

    // Refused: only other input helps. Anything else may pass.
    function _checkOf(kind) {
        switch (kind) {
        case Errors.ErrorKind.KEY:
        case Errors.ErrorKind.PERMISSION:
        case Errors.ErrorKind.NOT_CONNECTED:
            return ConnectionCard.Check.REFUSED;
        case Errors.ErrorKind.LOCKED:
            return ConnectionCard.Check.LOCKED;
        default:
            return ConnectionCard.Check.AWAY;
        }
    }

    // The end of an attempt to connect.
    function _finish(text, kind) {
        _isConnecting = false;
        _status = text;
        _statusKind = kind;
    }

    // Fields and card take each other's place. The keyboard must not stay on the unseen one. From
    // the fields it waits on the card, not on “Change”, which a second or held Enter would press;
    // from a refused card it goes to the key, where there is something to do.
    on_ShowsCardChanged: {
        if (_showsCard && _hasKeyboard(fieldForm)) {
            card.forceActiveFocus(Qt.TabFocusReason);
        }
        if (!_showsCard && _hasKeyboard(card)) {
            apiKeyField.forceActiveFocus(Qt.TabFocusReason);
        }
    }

    // On this part of the page or inside it
    function _hasKeyboard(part) {
        for (let item = Window.activeFocusItem; item; item = item.parent) {
            if (item === part) {
                return true;
            }
        }
        return false;
    }

    // Enter connects, or goes on to the empty key. The window never gets it: it would press “OK”
    // and the typed key would be lost.
    function _enter() {
        if (_showsCard) {
            return;
        }
        if (_canConnect) {
            _connect();
            return;
        }
        if (apiKeyField.text === "") {
            apiKeyField.forceActiveFocus(Qt.TabFocusReason);
        }
    }

    // Finds the server, checks the key and keeps it in the wallet.
    function _connect() {
        const typed = serverUrlField.text.trim();
        const key = apiKeyField.text.trim();
        const turn = ++_turn;
        _hasAsked = true;
        _refusal = "";
        // "Connect" locks now: the focus waits at the key, where a new try may start.
        if (!serverUrlField.activeFocus) {
            apiKeyField.forceActiveFocus(Qt.TabFocusReason);
        }
        _isConnecting = true;
        _status = i18n("Connecting…");
        _statusKind = KanteCallout.Kind.Info;
        if (typed.includes("://")) {
            serverUrlField.text = serverLink.cleanUrl(typed);
            _connectTo(serverUrlField.text, key, turn, typed);
            return;
        }

        serverLink.findServer(typed, function(err, server) {
            if (turn !== _turn) {
                return;
            }
            if (err) {
                _finish(errorTexts.refusal(err, typed), KanteCallout.Kind.Danger);
                return;
            }
            serverUrlField.text = server;
            _connectTo(server, key, turn, typed);
        });
    }

    // The new revision tells the widget to fetch the key.
    function _connectTo(server, key, turn, typed) {
        serverLink.connectTo(server, key, function(err, lacking, used) {
            if (turn !== _turn) {
                return;
            }
            if (err) {
                _finish(errorTexts.refusal(err, typed), KanteCallout.Kind.Danger);
                return;
            }
            apiKeyField.clear();
            _lacking = lacking;
            _check = ConnectionCard.Check.CONNECTED;
            serverUrlField.text = used;
            cfg_serverUrl = used;
            cfg_keyRevision++;
            _isEditing = false;
            _finish(i18n("Connected. Press “OK” to see your photos."), KanteCallout.Kind.Ok);
        });
    }

    // "https://photos.example.org/" -> "photos.example.org"
    function _hostText(url) {
        return url.replace(/^[a-z]+:\/\//i, "").replace(/\/+$/, "");
    }

    function _change() {
        _turn++;
        _isEditing = true;
        _status = "";
        serverUrlField.forceActiveFocus(Qt.TabFocusReason);
    }

    // Back to the card; what was typed is forgotten.
    function _cancel() {
        serverLink.cancel();
        _turn++;
        _isConnecting = false;
        _isEditing = false;
        _status = "";
        _showFields();

        // "Change" dropped the question before its answer.
        if (_check === ConnectionCard.Check.CHECKING) {
            _ask();
        }
    }

    ColumnLayout {
        anchors { left: parent.left; right: parent.right; top: parent.top }
        spacing: Kirigami.Units.largeSpacing

        ConnectionCard {
            id: card
            objectName: "card"
            visible: connectionPage._showsCard
            Layout.fillWidth: true
            check: connectionPage._check
            host: connectionPage._hostText(cfg_serverUrl)
            onChangeRequested: connectionPage._change()
            onRetryRequested: connectionPage._ask()
        }

        KanteCallout {
            visible: !connectionPage._showsCard && connectionPage._refusal !== ""
            Layout.fillWidth: true
            kind: KanteCallout.Kind.Danger
            text: connectionPage._refusal
            Accessible.role: Accessible.AlertMessage
            Accessible.name: text
        }

        KanteCallout {
            visible: connectionPage._showsCard && connectionPage._toWarn.length > 0
                     && connectionPage._check === ConnectionCard.Check.CONNECTED
            Layout.fillWidth: true
            kind: KanteCallout.Kind.Warn
            text: i18n("%1. Everything else works.", rightTexts.missing(connectionPage._toWarn))
            Accessible.role: Accessible.AlertMessage
            Accessible.name: text
        }

        KanteCallout {
            objectName: "plainNote"
            visible: serverLink.isPlainAtHome(cfg_serverUrl)
            Layout.fillWidth: true
            text: i18n("Not encrypted, which is common in your own network.")
        }

        // ── Fields ─────────────────────────────────────────────────────
        Kirigami.FormLayout {
            id: fieldForm
            visible: !connectionPage._showsCard
            Layout.fillWidth: true

            KanteTextField {
                id: serverUrlField
                Kirigami.FormData.label: i18n("Address:")
                placeholderText: "https://photos.example.com"
                Keys.onReturnPressed: connectionPage._enter()
                Keys.onEnterPressed: connectionPage._enter()
                // The form's label is not read with the field.
                Accessible.name: i18n("Address")
                inputMethodHints: Qt.ImhUrlCharactersOnly
                // Both keep what is being tried; the focus stays.
                readOnly: connectionPage._isConnecting
                Layout.fillWidth: true
            }

            KanteTextField {
                id: apiKeyField
                Kirigami.FormData.label: i18n("Key:")
                placeholderText: cfg_keyRevision > 0 ? i18n("Saved in the wallet") : i18n("Paste your Immich API key here")
                echoMode: TextInput.Password
                readOnly: connectionPage._isConnecting
                Keys.onReturnPressed: connectionPage._enter()
                Keys.onEnterPressed: connectionPage._enter()
                Accessible.name: i18n("Key")
                // Qt tells no name for a password field, only this.
                Accessible.description: i18n("Key")
                Layout.fillWidth: true
            }

            RowLayout {
                Kirigami.FormData.label: ""

                KanteButton {
                    text: i18n("Connect")
                    icon.name: "network-connect"
                    enabled: connectionPage._canConnect
                    onClicked: connectionPage._connect()
                }

                KanteButton {
                    text: i18n("Cancel")
                    icon.name: "dialog-cancel"
                    visible: connectionPage._isEditing
                    onClicked: connectionPage._cancel()
                }
            }
        }

        // Plain text, as every callout: it may name a computer that a server redirects to.
        KanteCallout {
            visible: _status !== ""
            Layout.fillWidth: true
            kind: _statusKind
            text: _status
            Accessible.role: Accessible.AlertMessage
            Accessible.name: text
        }

        Disclosure {
            Layout.fillWidth: true
            title: i18n("How to get the key")
            open: !connectionPage._showsCard

            QQC2.Label {
                wrapMode: Text.Wrap
                Layout.fillWidth: true
                Layout.preferredWidth: Kirigami.Units.gridUnit * 20
                text: i18n("Generate an API key in the Immich web interface:") + "\n"
                    + i18n("Account Settings \u2192 API Keys \u2192 New API Key")
            }

            RightsList {
                Layout.fillWidth: true
            }
        }
    }
}
