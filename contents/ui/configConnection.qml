import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

import "ErrorKinds.js" as Errors

SettingsPage {
    id: connectionPage

    // The field shows the stored address. The setting changes only once connecting worked, so it
    // never names a server without a key.
    onCfg_serverUrlChanged: {
        serverUrlField.text = cfg_serverUrl;
        Qt.callLater(_askOnce);
    }
    // Plasma writes the settings one by one, so the question waits until both are there.
    onCfg_keyRevisionChanged: Qt.callLater(_askOnce)
    Component.onCompleted: Qt.callLater(_askOnce)

    property string _status: ""
    property color  _statusColor: Kirigami.Theme.textColor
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
    // Counts the questions; the answer to an earlier one is dropped.
    property int    _turn: 0

    // An address, and a key saved at some time
    readonly property bool _isStored: cfg_serverUrl !== "" && cfg_keyRevision > 0
    readonly property bool _showsCard: _isStored && !_isEditing && _check !== ConnectionCard.Check.REFUSED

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
    function _finish(text, color) {
        _isConnecting = false;
        _status = text;
        _statusColor = color;
    }

    // Finds the server, checks the key and keeps it in the wallet.
    function _connect() {
        const typed = serverUrlField.text.trim();
        const key = apiKeyField.text.trim();
        const turn = ++_turn;
        _hasAsked = true;
        _refusal = "";
        _isConnecting = true;
        _status = i18n("Connecting…");
        _statusColor = Kirigami.Theme.textColor;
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
                _finish(errorTexts.refusal(err, typed), Kirigami.Theme.negativeTextColor);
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
                _finish(errorTexts.refusal(err, typed), Kirigami.Theme.negativeTextColor);
                return;
            }
            apiKeyField.clear();
            _lacking = lacking;
            _check = ConnectionCard.Check.CONNECTED;
            serverUrlField.text = used;
            cfg_serverUrl = used;
            cfg_keyRevision++;
            _isEditing = false;
            _finish(i18n("Connected. Press “OK” to see your photos."), Kirigami.Theme.positiveTextColor);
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
        serverUrlField.text = cfg_serverUrl;
        apiKeyField.clear();

        // "Change" dropped the question before its answer.
        if (_check === ConnectionCard.Check.CHECKING) {
            _ask();
        }
    }

    ColumnLayout {
        anchors { left: parent.left; right: parent.right; top: parent.top }
        spacing: Kirigami.Units.largeSpacing

        ConnectionCard {
            objectName: "card"
            visible: connectionPage._showsCard
            Layout.fillWidth: true
            check: connectionPage._check
            host: connectionPage._hostText(cfg_serverUrl)
            onChangeRequested: connectionPage._change()
            onRetryRequested: connectionPage._ask()
        }

        QQC2.Label {
            visible: !connectionPage._showsCard && connectionPage._refusal !== ""
            text: connectionPage._refusal
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            Layout.preferredWidth: Kirigami.Units.gridUnit * 20
            color: Kirigami.Theme.negativeTextColor
        }

        QQC2.Label {
            visible: connectionPage._showsCard && connectionPage._lacking.length > 0
                     && connectionPage._check === ConnectionCard.Check.CONNECTED
            text: i18n("%1. Everything else works.", rightTexts.missing(connectionPage._lacking))
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            Layout.preferredWidth: Kirigami.Units.gridUnit * 20
            color: Kirigami.Theme.neutralTextColor
        }

        QQC2.Label {
            visible: serverLink.isPlainAtHome(cfg_serverUrl)
            text: i18n("Not encrypted, which is common in your own network.")
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            Layout.preferredWidth: Kirigami.Units.gridUnit * 20
            font: Kirigami.Theme.smallFont
        }

        // ── Fields ─────────────────────────────────────────────────────
        Kirigami.FormLayout {
            visible: !connectionPage._showsCard
            Layout.fillWidth: true

            QQC2.TextField {
                id: serverUrlField
                Kirigami.FormData.label: i18n("Address:")
                placeholderText: "https://photos.example.com"
                inputMethodHints: Qt.ImhUrlCharactersOnly
                Layout.fillWidth: true
            }

            QQC2.TextField {
                id: apiKeyField
                Kirigami.FormData.label: i18n("Key:")
                placeholderText: cfg_keyRevision > 0 ? i18n("Saved in the wallet") : i18n("Paste your Immich API key here")
                echoMode: TextInput.Password
                Layout.fillWidth: true
            }

            RowLayout {
                Kirigami.FormData.label: ""

                QQC2.Button {
                    text: i18n("Connect")
                    icon.name: "network-connect"
                    enabled: serverUrlField.text !== "" && apiKeyField.text !== "" && !connectionPage._isConnecting
                    onClicked: connectionPage._connect()
                    Keys.onReturnPressed: clicked()
                    Keys.onEnterPressed: clicked()
                }

                QQC2.Button {
                    text: i18n("Cancel")
                    icon.name: "dialog-cancel"
                    visible: connectionPage._isEditing
                    onClicked: connectionPage._cancel()
                    Keys.onReturnPressed: clicked()
                    Keys.onEnterPressed: clicked()
                }
            }
        }

        QQC2.Label {
            visible: _status !== ""
            text: _status
            // May name a computer that a server redirects to.
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            // A long sentence wraps instead of widening the page beyond the window.
            Layout.preferredWidth: Kirigami.Units.gridUnit * 20
            color: _statusColor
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
