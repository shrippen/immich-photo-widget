import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import QtQuick.Window
import org.kde.kirigami as Kirigami

import "ConfigPages.js" as Pages
import "ErrorKinds.js" as Errors
import "Kante"
import "KantePlasma"
import "PhotoSource.js" as Source
import "Steps.js" as Steps
import "ViewModes.js" as Views

SettingsPage {
    id: photosPage

    readonly property bool isDaily: cfg_viewMode === Views.View.DAILY

    // The steps of "Look for new photos", in seconds
    readonly property var refreshSteps: [60, 300, 3600, 86400]

    // The optional rights the stored key does not have; the card of the source says so.
    property var _lacking: []

    // What is wrong with the key, else NONE: the page with the field is another one.
    property string _keyError: Errors.ErrorKind.NONE
    property var _openConnection: null

    // Plasma writes the settings one by one, so the question waits until both are there.
    onCfg_serverUrlChanged: Qt.callLater(_askRights)
    onCfg_keyRevisionChanged: Qt.callLater(_askRights)
    Component.onCompleted: Qt.callLater(_askRights)

    function _askRights() {
        _lacking = [];
        _keyError = Errors.ErrorKind.NONE;
        const server = cfg_serverUrl;
        if (server === "" || cfg_keyRevision <= 0) {
            return;
        }
        serverLink.checkStored(server, function(err, lacking) {
            if (server !== photosPage.cfg_serverUrl) {
                return;
            }
            // Without an answer the pickers tell what is wrong.
            if (!err) {
                photosPage._lacking = lacking;
                return;
            }
            if (err.kind === Errors.ErrorKind.KEY || err.kind === Errors.ErrorKind.NOT_CONNECTED) {
                photosPage._openConnection = Pages.opener(photosPage.Window.contentItem, "configConnection.qml");
                photosPage._keyError = err.kind;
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

        KanteCallout {
            objectName: "refused"
            Layout.fillWidth: true
            visible: photosPage._keyError !== Errors.ErrorKind.NONE
            kind: KanteCallout.Kind.Danger
            text: {
                const canOpen = photosPage._openConnection !== null;
                if (photosPage._keyError === Errors.ErrorKind.NOT_CONNECTED) {
                    return canOpen ? i18n("No key is stored for this photo server. Please paste your API key.")
                                   : i18n("Connect to your photo server first: choose “%1” on the left.", i18n("Connection"));
                }
                return canOpen
                    ? i18n("The photo server no longer accepts the saved key. Please enter a new one.")
                    : i18n("The photo server no longer accepts the saved key. Please enter a new one: choose “%1” on the left.", i18n("Connection"));
            }
            Accessible.role: Accessible.AlertMessage
            Accessible.name: text

            KantePlasmaButton {
                objectName: "newKey"
                visible: photosPage._openConnection !== null
                text: i18n("Enter a new key")
                icon.name: "dialog-password"
                onClicked: photosPage._openConnection()
            }
        }

        KanteSectionLabel {
            Layout.fillWidth: true
            text: i18n("What should be shown?")
            wrapMode: Text.Wrap
        }

        SourceChoice {
            link: serverLink
            serverUrl: cfg_serverUrl
            revision: cfg_keyRevision
            values: Source.valuesOf(photosPage, "cfg_")
            lacking: photosPage._lacking
            onFocused: function(tile) {
                photosPage.reveal(tile);
            }
            onPicked: function(changes) {
                for (const name in changes) {
                    photosPage["cfg_" + name] = changes[name];
                }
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

            QQC2.Label {
                Layout.fillWidth: true
                visible: Source.kinds(cfg_contentSource).includes(Source.Kind.THEMES)
                text: i18n("Themes show at most the %1 best photos per theme.", Source.BEST_MATCHES)
                wrapMode: Text.Wrap
            }

            KanteSettingRow {
                Layout.fillWidth: true
                title: i18n("Look for new photos")

                PageCombo {
                    model: [i18n("every minute"), i18n("every 5 minutes"), i18n("every hour"), i18n("every day")]
                    currentIndex: Steps.nearest(photosPage.refreshSteps, cfg_refreshInterval)
                    onActivated: cfg_refreshInterval = photosPage.refreshSteps[currentIndex]
                    Accessible.name: i18n("Look for new photos")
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

            PeriodRows {
                period: cfg_period
                inSeason: cfg_inSeason
                contentSource: cfg_contentSource
                onPeriodChosen: function(period) {
                    cfg_period = period;
                }
                onSeasonToggled: function(inSeason) {
                    cfg_inSeason = inSeason;
                }
            }
        }
    }
}
