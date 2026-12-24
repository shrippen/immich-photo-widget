import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

import "Kante"
import "PhotoSource.js" as Source
import "Steps.js" as Steps
import "ViewModes.js" as Views

SettingsPage {
    id: photosPage

    readonly property bool isDaily: cfg_viewMode === Views.View.DAILY
    readonly property string choiceSetting: Source.row(cfg_contentSource).setting
    readonly property bool isAlbum:     choiceSetting === Source.Setting.ALBUM
    readonly property bool isPeople:    choiceSetting === Source.Setting.PERSON

    // The steps of "Look for new photos", in seconds
    readonly property var refreshSteps: [60, 300, 3600, 86400]

    // The optional rights the stored key does not have; the card of the source says so.
    property var _lacking: []

    // Plasma writes the settings one by one, so the question waits until both are there.
    onCfg_serverUrlChanged: Qt.callLater(_askRights)
    onCfg_keyRevisionChanged: Qt.callLater(_askRights)
    Component.onCompleted: Qt.callLater(_askRights)

    function _askRights() {
        _lacking = [];
        const server = cfg_serverUrl;
        if (server === "" || cfg_keyRevision <= 0) {
            return;
        }
        serverLink.checkStored(server, function(err, lacking) {
            // Without an answer the pickers tell what is wrong.
            if (!err && server === photosPage.cfg_serverUrl) {
                photosPage._lacking = lacking;
            }
        });
    }

    // ------------------------------------------------------------------
    // Helpers
    // ------------------------------------------------------------------
    ServerLink {
        id: serverLink
    }

    // Tells whether there is a battery to speak of.
    OptionalPart {
        id: power
        active: !photosPage.isDaily
        source: "PowerWatch.qml"
    }

    // ------------------------------------------------------------------
    ColumnLayout {
        anchors { left: parent.left; right: parent.right; top: parent.top }
        spacing: Kirigami.Units.largeSpacing

        // Plasma opens this page first, so somebody new lands here.
        KanteCallout {
            Layout.fillWidth: true
            visible: cfg_serverUrl === "" || cfg_keyRevision <= 0
            text: i18n("Connect to your photo server first: choose “%1” on the left.", i18n("Connection"))
            Accessible.role: Accessible.AlertMessage
            Accessible.name: text
        }

        KanteSectionLabel {
            Layout.fillWidth: true
            text: i18n("What should be shown?")
            wrapMode: Text.Wrap
        }

        SourceCards {
            Layout.fillWidth: true
            kind: cfg_contentSource
            lacking: photosPage._lacking
            onChosen: function(kind) {
                cfg_contentSource = kind;
            }
        }

        // ── Album multi-picker ─────────────────────────────────────────
        AlbumPicker {
            link: serverLink
            wanted: isAlbum
            serverUrl: cfg_serverUrl
            revision: cfg_keyRevision
            idText: cfg_albumId
            names: cfg_albumName
            onFocused: function(tile) {
                photosPage.reveal(tile);
            }
            onChosen: function(idText, names) {
                cfg_albumId = idText;
                cfg_albumName = names;
            }
        }

        // ── People multi-picker ────────────────────────────────────────
        PeoplePicker {
            link: serverLink
            wanted: isPeople
            serverUrl: cfg_serverUrl
            revision: cfg_keyRevision
            idText: cfg_personId
            names: cfg_personName
            onFocused: function(tile) {
                photosPage.reveal(tile);
            }
            onChosen: function(idText, names) {
                cfg_personId = idText;
                cfg_personName = names;
            }
        }

        PaceSlider {
            Layout.fillWidth: true
            viewMode: cfg_viewMode
            seconds: cfg_slideshowInterval
            onChosen: function(viewMode, seconds) {
                cfg_viewMode = viewMode;
                cfg_slideshowInterval = seconds;
            }
        }

        // ── Rarely needed ──────────────────────────────────────────────
        Disclosure {
            Layout.fillWidth: true
            title: i18n("More")

            SwitchRow {
                title: i18n("Shuffle")
                checked: cfg_shufflePhotos
                onToggled: cfg_shufflePhotos = checked
            }

            SwitchRow {
                title: i18n("All photos")
                checked: cfg_useAllPhotos
                onToggled: cfg_useAllPhotos = checked
            }

            SwitchRow {
                visible: power.item !== null && power.item.hasBattery
                title: i18n("Pause on battery")
                switchName: "pauseOnBattery"
                checked: cfg_pauseOnBattery
                onToggled: cfg_pauseOnBattery = checked
            }

            KanteSettingRow {
                Layout.fillWidth: true
                title: i18n("Number of photos")

                KanteSpinBox {
                    from: 1; to: 500
                    value: cfg_photoCount
                    enabled: !cfg_useAllPhotos
                    onValueModified: cfg_photoCount = value
                    Accessible.name: i18n("Number of photos")
                }
            }

            KanteSettingRow {
                Layout.fillWidth: true
                title: i18n("Look for new photos")

                KanteComboBox {
                    model: [i18n("every minute"), i18n("every 5 minutes"), i18n("every hour"), i18n("every day")]
                    currentIndex: Steps.nearest(photosPage.refreshSteps, cfg_refreshInterval)
                    onActivated: cfg_refreshInterval = photosPage.refreshSteps[currentIndex]
                    Accessible.name: i18n("Look for new photos")
                    // Enter opens the list, as Space does; the window must not take it for “OK”.
                    // Opened on release: Qt closes an open list when Enter is let go.
                    property bool _isOpening: false
                    Keys.onPressed: function(event) {
                        const isEnter = event.key === Qt.Key_Return || event.key === Qt.Key_Enter;
                        _isOpening = isEnter && !popup.visible;
                        event.accepted = _isOpening;
                    }
                    Keys.onReleased: function(event) {
                        event.accepted = _isOpening;
                        if (_isOpening) {
                            _isOpening = false;
                            popup.open();
                        }
                    }
                }
            }

            KanteSettingRow {
                Layout.fillWidth: true
                visible: photosPage.isDaily
                title: i18n("New photo at")

                KanteSpinBox {
                    from: 0; to: 23
                    value: cfg_dailyResetHour
                    // As the system writes a time, e.g. "15:00" or "3:00 PM"
                    textFromValue: function(value) {
                        return new Date(2000, 0, 1, value).toLocaleTimeString(Qt.locale(), Locale.ShortFormat);
                    }
                    onValueModified: cfg_dailyResetHour = value
                    Accessible.name: i18n("New photo at")
                }
            }
        }
    }
}
