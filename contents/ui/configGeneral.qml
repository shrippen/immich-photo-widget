import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

import "ImmichApi.js" as API

KCM.SimpleKCM {
    id: generalPage

    // cfg_ properties are auto-synced with KConfig keys by the Plasma framework.
    // Plasma injects ALL cfg_ keys into EVERY config page — declare them all here
    // so the framework doesn't log "Setting initial properties failed" warnings.
    property alias cfg_serverUrl: serverUrlField.text
    property int    cfg_keyRevision:       0
    property string cfg_viewMode:          "slideshow"
    property int    cfg_slideshowInterval: 5
    property int    cfg_refreshInterval:   300
    property int    cfg_photoCount:        30
    property string cfg_contentSource:     "recent"
    property string cfg_albumId:           ""
    property var    cfg_albumName:         []
    property string cfg_personId:          ""
    property var    cfg_personName:        []
    property bool   cfg_shufflePhotos:     false
    property bool   cfg_useAllPhotos:      false
    property double cfg_widgetOpacity:     1.0
    property bool   cfg_noBorder:          false
    property int    cfg_dailyResetHour:    0

    // cfg_*Default stubs — Plasma injects these alongside cfg_* properties
    property string cfg_serverUrlDefault:        ""
    property int    cfg_keyRevisionDefault:      0
    property string cfg_viewModeDefault:         "slideshow"
    property int    cfg_slideshowIntervalDefault: 5
    property int    cfg_refreshIntervalDefault:   300
    property int    cfg_photoCountDefault:        30
    property string cfg_contentSourceDefault:    "recent"
    property string cfg_albumIdDefault:          ""
    property var    cfg_albumNameDefault:        []
    property string cfg_personIdDefault:         ""
    property var    cfg_personNameDefault:       []
    property bool   cfg_shufflePhotosDefault:    false
    property bool   cfg_useAllPhotosDefault:     false
    property double cfg_widgetOpacityDefault:    1.0
    property bool   cfg_noBorderDefault:         false
    property int    cfg_dailyResetHourDefault:   0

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
