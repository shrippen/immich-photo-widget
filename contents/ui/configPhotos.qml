import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

import "ErrorKinds.js" as Errors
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

    // ------------------------------------------------------------------
    // Helpers
    // ------------------------------------------------------------------
    ServerLink {
        id: serverLink
    }

    ErrorTexts {
        id: errorTexts
    }

    // What went wrong while loading albums or people
    property string _loadError: Errors.ErrorKind.NONE

    // The latest "Load" of each list. Answers to earlier ones are dropped.
    readonly property var _loads: new Map()

    // fetch: serverLink.fetchAlbums or serverLink.fetchPeople; accept(entry) adds one row
    function _loadList(fetch, model, accept) {
        const load = {};
        const url = cfg_serverUrl;
        _loads.set(model, load);
        model.clear();
        _loadError = Errors.ErrorKind.NONE;
        fetch(url, function(err, entries) {
            // "Load" again or another address: this answer is out of date.
            if (_loads.get(model) !== load || url !== cfg_serverUrl) {
                return;
            }
            if (err) {
                _loadError = err.kind;
                return;
            }
            entries.forEach(accept);
        });
    }

    // ------------------------------------------------------------------
    ColumnLayout {
        anchors { left: parent.left; right: parent.right; top: parent.top }
        spacing: Kirigami.Units.largeSpacing

        Kirigami.Heading {
            Layout.fillWidth: true
            level: 2
            text: i18n("What should be shown?")
            wrapMode: Text.Wrap
        }

        SourceCards {
            Layout.fillWidth: true
            kind: cfg_contentSource
            onChosen: function(kind) {
                cfg_contentSource = kind;
            }
        }

        // ── Album multi-picker ─────────────────────────────────────────
        ChoicePicker {
            visible: isAlbum
            idText: cfg_albumId
            names: cfg_albumName
            noneText: i18n("No albums selected")
            countText: i18np("1 album", "%1 albums selected", chosenCount)
            onChosen: function(idText, names) {
                cfg_albumId = idText;
                cfg_albumName = names;
            }
            onLoadRequested: photosPage._loadList(serverLink.fetchAlbums, entries, function(album) {
                entries.append({ entryId: album.id, entryName: album.albumName || i18n("Unnamed Album") });
            })
        }

        // ── People multi-picker ────────────────────────────────────────
        ChoicePicker {
            visible: isPeople
            idText: cfg_personId
            names: cfg_personName
            noneText: i18n("No people selected")
            countText: i18np("1 person", "%1 people selected", chosenCount)
            onChosen: function(idText, names) {
                cfg_personId = idText;
                cfg_personName = names;
            }
            onLoadRequested: photosPage._loadList(serverLink.fetchPeople, entries, function(person) {
                entries.append({ entryId: person.id, entryName: person.name });
            })
        }

        QQC2.Label {
            Layout.fillWidth: true
            Layout.preferredWidth: Kirigami.Units.gridUnit * 20
            visible: photosPage._loadError !== Errors.ErrorKind.NONE
            text: errorTexts.listText(photosPage._loadError)
            wrapMode: Text.Wrap
            color: Kirigami.Theme.negativeTextColor
        }

        Kirigami.Separator { Layout.fillWidth: true }

        PaceSlider {
            Layout.fillWidth: true
            viewMode: cfg_viewMode
            seconds: cfg_slideshowInterval
            onChosen: function(viewMode, seconds) {
                cfg_viewMode = viewMode;
                cfg_slideshowInterval = seconds;
            }
        }

        Kirigami.Separator { Layout.fillWidth: true }

        // ── Rarely needed ──────────────────────────────────────────────
        Disclosure {
            Layout.fillWidth: true
            title: i18n("More")

            Kirigami.FormLayout {
                Layout.fillWidth: true

                QQC2.CheckBox {
                    Kirigami.FormData.label: i18n("Order:")
                    text: i18n("Shuffle")
                    checked: cfg_shufflePhotos
                    onToggled: cfg_shufflePhotos = checked
                }

                QQC2.SpinBox {
                    Kirigami.FormData.label: i18n("Number of photos:")
                    from: 1; to: 500
                    value: cfg_photoCount
                    enabled: !cfg_useAllPhotos
                    onValueModified: cfg_photoCount = value
                    Accessible.name: i18n("Number of photos:")
                }

                QQC2.CheckBox {
                    Kirigami.FormData.label: ""
                    text: i18n("All photos")
                    checked: cfg_useAllPhotos
                    onToggled: cfg_useAllPhotos = checked
                }

                QQC2.ComboBox {
                    Kirigami.FormData.label: i18n("Look for new photos:")
                    model: [i18n("every minute"), i18n("every 5 minutes"), i18n("every hour"), i18n("every day")]
                    currentIndex: Steps.nearest(photosPage.refreshSteps, cfg_refreshInterval)
                    onActivated: cfg_refreshInterval = photosPage.refreshSteps[currentIndex]
                    Accessible.name: i18n("Look for new photos:")
                }

                QQC2.SpinBox {
                    Kirigami.FormData.label: i18n("New photo at:")
                    visible: photosPage.isDaily
                    from: 0; to: 23
                    value: cfg_dailyResetHour
                    textFromValue: function(value) { return i18n("%1 o’clock", value); }
                    onValueModified: cfg_dailyResetHour = value
                    Accessible.name: i18n("New photo at:")
                }
            }
        }
    }
}
