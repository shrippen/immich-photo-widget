import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

import "ErrorKinds.js" as Errors
import "PhotoSource.js" as Source
import "ViewModes.js" as Views

SettingsPage {
    id: photosPage

    // ------------------------------------------------------------------
    // Sync the ComboBox when framework writes cfg_ (happens after onCompleted)
    // ------------------------------------------------------------------
    onCfg_viewModeChanged: {
        viewModeCombo.currentIndex = Math.max(viewModeCombo.viewValues.indexOf(cfg_viewMode), 0);
    }

    readonly property bool isSlideshow: cfg_viewMode === Views.View.SLIDESHOW
    readonly property string choiceSetting: Source.row(cfg_contentSource).setting
    readonly property bool isAlbum:     choiceSetting === Source.Setting.ALBUM
    readonly property bool isPeople:    choiceSetting === Source.Setting.PERSON

    // What the list calls each view
    readonly property var viewNames: ({
        [Views.View.SLIDESHOW]: i18n("Slideshow"),
        [Views.View.DAILY]:     i18n("Daily Photo")
    })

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

        Kirigami.FormLayout {
            Layout.fillWidth: true

            // ── View mode ──────────────────────────────────────────────────
            QQC2.ComboBox {
                id: viewModeCombo
                Kirigami.FormData.label: i18n("View mode:")
                property var viewValues: [Views.View.SLIDESHOW, Views.View.DAILY]
                model: viewValues.map(function(view) { return photosPage.viewNames[view]; })
                onActivated: cfg_viewMode = viewValues[currentIndex]
            }

            QQC2.SpinBox {
                id: slideshowIntervalSpin
                Kirigami.FormData.label: i18n("Slideshow interval (s):")
                from: 1; to: 3600
                value: cfg_slideshowInterval
                visible: isSlideshow
                onValueModified: cfg_slideshowInterval = value
            }

            QQC2.SpinBox {
                id: dailyResetHourSpin
                Kirigami.FormData.label: i18n("Daily reset hour:")
                from: 0; to: 23
                value: cfg_dailyResetHour
                visible: !isSlideshow
                onValueModified: cfg_dailyResetHour = value
                QQC2.ToolTip.text: i18n("Hour of day (0–23) when the daily photo changes. Default is 0 (midnight).")
                QQC2.ToolTip.visible: hovered
                QQC2.ToolTip.delay: 500
            }

            Kirigami.Separator { Kirigami.FormData.isSection: true }

            // ── Photo list options ─────────────────────────────────────────
            QQC2.SpinBox {
                Kirigami.FormData.label: i18n("Refresh interval (s):")
                from: 60; to: 86400
                value: cfg_refreshInterval
                onValueModified: cfg_refreshInterval = value
                QQC2.ToolTip.text: i18n("How often to re-fetch the photo list from your Immich server. Does not affect the slideshow speed.")
                QQC2.ToolTip.visible: hovered
                QQC2.ToolTip.delay: 500
            }

            QQC2.SpinBox {
                id: photoCountSpin
                Kirigami.FormData.label: i18n("Photo count:")
                from: 1; to: 500
                value: cfg_photoCount
                enabled: !cfg_useAllPhotos
                onValueModified: cfg_photoCount = value
            }

            QQC2.CheckBox {
                Kirigami.FormData.label: ""
                text: i18n("Use all photos (ignore count)")
                checked: cfg_useAllPhotos
                onToggled: cfg_useAllPhotos = checked
            }

            QQC2.CheckBox {
                Kirigami.FormData.label: i18n("Order:")
                text: i18n("Shuffle")
                checked: cfg_shufflePhotos
                onToggled: cfg_shufflePhotos = checked
            }
        }
    }
}
