import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

SettingsPage {
    id: connectionPage

    // The field shows the stored address. The setting changes only once connecting worked, so it
    // never names a server without a key.
    onCfg_serverUrlChanged: serverUrlField.text = cfg_serverUrl

    property string _status: ""
    property color  _statusColor: Kirigami.Theme.textColor
    property bool   _isConnecting: false
    // At the fields although connected: after "Change".
    property bool   _isEditing: false

    // Shows what is stored: an address, and a key saved at some time. Nothing is asked here.
    readonly property bool _showsCard: cfg_serverUrl !== "" && cfg_keyRevision > 0 && !_isEditing

    ServerLink {
        id: serverLink
    }

    ErrorTexts {
        id: errorTexts
    }

    // The end of an attempt to connect.
    function _finish(text, color) {
        _isConnecting = false;
        _status = text;
        _statusColor = color;
    }

    // Checks the key and keeps it in the wallet. The new revision tells the widget to fetch it.
    function _connect() {
        const server = serverLink.cleanUrl(serverUrlField.text);
        const key = apiKeyField.text.trim();
        serverUrlField.text = server;
        _isConnecting = true;
        _status = i18n("Connecting…");
        _statusColor = Kirigami.Theme.textColor;
        serverLink.connectTo(server, key, function(err) {
            if (err) {
                _finish(errorTexts.settingsText(err.kind), Kirigami.Theme.negativeTextColor);
                return;
            }
            apiKeyField.clear();
            cfg_serverUrl = server;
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
        _isEditing = true;
        _status = "";
        serverUrlField.forceActiveFocus(Qt.TabFocusReason);
    }

    // Back to the card; what was typed is forgotten.
    function _cancel() {
        _isEditing = false;
        _status = "";
        serverUrlField.text = cfg_serverUrl;
        apiKeyField.clear();
    }

    ColumnLayout {
        anchors { left: parent.left; right: parent.right; top: parent.top }
        spacing: Kirigami.Units.largeSpacing

        // ── Connected ──────────────────────────────────────────────────
        Rectangle {
            objectName: "card"
            visible: connectionPage._showsCard
            Layout.fillWidth: true
            implicitHeight: cardRow.implicitHeight + 2 * Kirigami.Units.largeSpacing
            radius: Kirigami.Units.cornerRadius
            color: Kirigami.Theme.backgroundColor
            border.color: Qt.alpha(Kirigami.Theme.textColor, 0.2)

            RowLayout {
                id: cardRow
                anchors.fill: parent
                anchors.margins: Kirigami.Units.largeSpacing
                spacing: Kirigami.Units.largeSpacing

                Kirigami.Icon {
                    source: "checkmark"
                    isMask: true
                    color: Kirigami.Theme.positiveTextColor
                    Layout.preferredWidth: Kirigami.Units.iconSizes.medium
                    Layout.preferredHeight: Kirigami.Units.iconSizes.medium
                }

                QQC2.Label {
                    Layout.fillWidth: true
                    text: i18n("Connected to %1", connectionPage._hostText(cfg_serverUrl))
                    font.bold: true
                    wrapMode: Text.Wrap
                }

                QQC2.Button {
                    text: i18n("Change")
                    icon.name: "document-edit"
                    onClicked: connectionPage._change()
                    Keys.onReturnPressed: clicked()
                    Keys.onEnterPressed: clicked()
                }
            }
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
                    // An attempt on its way still ends in the wallet, so it cannot be taken back.
                    enabled: !connectionPage._isConnecting
                    onClicked: connectionPage._cancel()
                    Keys.onReturnPressed: clicked()
                    Keys.onEnterPressed: clicked()
                }
            }
        }

        QQC2.Label {
            visible: _status !== ""
            text: _status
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
                    + "\n\n"
                    + i18n("Required API key permissions:")
                    + "\n  " + i18n("\u2022 Asset \u2014 Read")
                    + "\n  " + i18n("\u2022 Asset \u2014 View")
                    + "\n  " + i18n("\u2022 Asset \u2014 Update  (%1)", i18n("Favorite"))
                    + "\n  " + i18n("\u2022 Album \u2014 Read  (%1)", i18n("Album source"))
                    + "\n  " + i18n("\u2022 Person \u2014 Read  (%1)", i18n("People source"))
            }
        }
    }
}
