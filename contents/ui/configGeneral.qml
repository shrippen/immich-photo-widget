import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

import "ImmichApi.js" as API

SettingsPage {
    id: generalPage

    // The address field and its setting follow each other: Plasma writes the one, typing the other.
    onCfg_serverUrlChanged: serverUrlField.text = cfg_serverUrl

    property string _status: ""
    property color  _statusColor: Kirigami.Theme.textColor
    property bool   _isConnecting: false

    KeyStore {
        id: keyStore
    }

    ErrorTexts {
        id: errorTexts
    }

    Deadline {
        id: deadline
        limit: 20000
    }

    // The end of an attempt to connect.
    function _finish(text, color) {
        _isConnecting = false;
        _status = text;
        _statusColor = color;
    }

    // Checks the key and keeps it in the wallet. The new revision tells the widget to fetch it.
    function _connect() {
        const server = API.cleanUrl(serverUrlField.text);
        const key = apiKeyField.text.trim();
        serverUrlField.text = server;
        _isConnecting = true;
        _status = i18n("Connecting…");
        _statusColor = Kirigami.Theme.textColor;
        API.checkKey(server, key, deadline.guard(function(err) {
            if (err) {
                _finish(errorTexts.settingsText(err.kind), Kirigami.Theme.negativeTextColor);
                return;
            }
            keyStore.save(server, key, function(ok) {
                if (!ok) {
                    _finish(errorTexts.settingsText(API.ErrorKind.NOT_STORED), Kirigami.Theme.negativeTextColor);
                    return;
                }
                apiKeyField.clear();
                cfg_keyRevision++;
                _finish(i18n("Connected. Press “OK” to see your photos."), Kirigami.Theme.positiveTextColor);
            });
        }));
    }

    Kirigami.FormLayout {
        anchors.fill: parent

        QQC2.TextField {
            id: serverUrlField
            onTextChanged: generalPage.cfg_serverUrl = text
            Kirigami.FormData.label: i18n("Server URL:")
            placeholderText: "https://photos.example.com"
            inputMethodHints: Qt.ImhUrlCharactersOnly
            Layout.fillWidth: true
        }

        QQC2.TextField {
            id: apiKeyField
            Kirigami.FormData.label: i18n("API Key:")
            placeholderText: cfg_keyRevision > 0 ? i18n("Saved in the wallet") : i18n("Paste your Immich API key here")
            echoMode: TextInput.Password
            Layout.fillWidth: true
        }

        RowLayout {
            Kirigami.FormData.label: ""

            QQC2.Button {
                text: i18n("Connect")
                icon.name: "network-connect"
                enabled: serverUrlField.text !== "" && apiKeyField.text !== "" && !generalPage._isConnecting
                onClicked: generalPage._connect()
            }
        }

        QQC2.Label {
            Kirigami.FormData.label: ""
            visible: _status !== ""
            text: _status
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            // A long sentence wraps instead of widening the page beyond the window.
            Layout.preferredWidth: Kirigami.Units.gridUnit * 20
            color: _statusColor
        }

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
        }

        QQC2.Label {
            Kirigami.FormData.label: i18n("Note:")
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            opacity: 0.7
            text: i18n("Generate an API key in the Immich web interface:") + "\n"
                + i18n("Account Settings \u2192 API Keys \u2192 New API Key")
                + "\n\n"
                + i18n("Required API key permissions:")
                + "\n  " + i18n("\u2022 Asset \u2014 Read")
                + "\n  " + i18n("\u2022 Asset \u2014 View")
                + "\n  " + i18n("\u2022 Album \u2014 Read  (%1)", i18n("Album source"))
                + "\n  " + i18n("\u2022 Person \u2014 Read  (%1)", i18n("People source"))
        }
    }
}
