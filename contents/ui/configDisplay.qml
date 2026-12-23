import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

import "ImmichApi.js" as API

KCM.SimpleKCM {
    id: displayPage

    // ------------------------------------------------------------------
    // cfg_ properties — auto-synced with KConfig
    // ------------------------------------------------------------------
    property string cfg_viewMode:          "slideshow"
    property int    cfg_slideshowInterval: 5
    property int    cfg_refreshInterval:   300
    property int    cfg_photoCount:        30
    property string cfg_contentSource:     "recent"
    property string cfg_albumId:           ""   // comma-separated IDs
    property var    cfg_albumName:         []
    property string cfg_personId:          ""   // comma-separated IDs
    property var    cfg_personName:        []
    property bool   cfg_shufflePhotos:     false
    property bool   cfg_useAllPhotos:      false
    property double cfg_widgetOpacity:     1.0
    property bool   cfg_noBorder:          false
    property int    cfg_dailyResetHour:    0

    // Read-only mirror, needed for album/person API calls in pickers
    property string cfg_serverUrl: ""
    property int    cfg_keyRevision: 0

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

    // ------------------------------------------------------------------
    // Sync ComboBoxes when framework writes cfg_ (happens after onCompleted)
    // ------------------------------------------------------------------
    onCfg_viewModeChanged: {
        viewModeCombo.currentIndex = (cfg_viewMode === "daily") ? 1 : 0;
    }
    onCfg_contentSourceChanged: {
        var idx = sourceCombo.sourceValues.indexOf(cfg_contentSource);
        sourceCombo.currentIndex = (idx >= 0) ? idx : 0;
    }

    readonly property bool isSlideshow: cfg_viewMode === "slideshow"
    readonly property bool isAlbum:     cfg_contentSource === "album"
    readonly property bool isPeople:    cfg_contentSource === "people"

    // ------------------------------------------------------------------
    // Helpers
    // ------------------------------------------------------------------
    KeyStore {
        id: keyStore
    }

    ErrorTexts {
        id: errorTexts
    }

    // What went wrong while loading albums or people
    property string _loadError: API.ErrorKind.NONE

    Deadline {
        id: deadline
    }

    // fetch: API.fetchAlbums or API.fetchPeople; accept(entry) adds one row
    function _loadList(fetch, model, accept) {
        const server = API.cleanUrl(cfg_serverUrl);
        model.clear();
        _loadError = API.ErrorKind.NONE;
        keyStore.load(server, function(ok, key) {
            if (!ok) {
                _loadError = API.ErrorKind.LOCKED;
                return;
            }
            if (key === "") {
                _loadError = API.ErrorKind.NOT_CONNECTED;
                return;
            }
            fetch(server, key, deadline.guard(function(err, entries) {
                if (err) {
                    _loadError = err.kind;
                    return;
                }
                entries.forEach(accept);
            }));
        });
    }

    // ------------------------------------------------------------------
    Kirigami.FormLayout {
        anchors.fill: parent

        // ── View mode ──────────────────────────────────────────────────
        QQC2.ComboBox {
            id: viewModeCombo
            Kirigami.FormData.label: i18n("View mode:")
            model: [ i18n("Slideshow"), i18n("Daily Photo") ]
            onActivated: cfg_viewMode = (currentIndex === 0) ? "slideshow" : "daily"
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

        Kirigami.Separator { Kirigami.FormData.isSection: true }

        // ── Content source ─────────────────────────────────────────────
        QQC2.ComboBox {
            id: sourceCombo
            Kirigami.FormData.label: i18n("Content source:")
            model: [
                i18n("Recent"), i18n("Favorites"), i18n("Random"),
                i18n("Album"),  i18n("People")
            ]
            property var sourceValues: ["recent","favorites","random","album","people"]
            onActivated: cfg_contentSource = sourceValues[currentIndex]
        }

        // ── Album multi-picker ─────────────────────────────────────────
        ChoicePicker {
            Kirigami.FormData.label: i18n("Albums:")
            visible: isAlbum
            idText: cfg_albumId
            names: cfg_albumName
            noneText: i18n("No albums selected")
            oneText: i18n("1 album")
            manyText: i18n("%1 albums selected", chosenCount)
            onChosen: function(idText, names) {
                cfg_albumId = idText;
                cfg_albumName = names;
            }
            onLoadRequested: displayPage._loadList(API.fetchAlbums, entries, function(album) {
                entries.append({ entryId: album.id, entryName: album.albumName || i18n("Unnamed Album") });
            })
        }

        // ── People multi-picker ────────────────────────────────────────
        ChoicePicker {
            Kirigami.FormData.label: i18n("People:")
            visible: isPeople
            idText: cfg_personId
            names: cfg_personName
            noneText: i18n("No people selected")
            oneText: i18n("1 person")
            manyText: i18n("%1 people selected", chosenCount)
            onChosen: function(idText, names) {
                cfg_personId = idText;
                cfg_personName = names;
            }
            onLoadRequested: displayPage._loadList(API.fetchPeople, entries, function(person) {
                entries.append({ entryId: person.id, entryName: person.name });
            })
        }

        QQC2.Label {
            Layout.fillWidth: true
            Layout.preferredWidth: Kirigami.Units.gridUnit * 20
            visible: displayPage._loadError !== API.ErrorKind.NONE
            text: errorTexts.listText(displayPage._loadError)
            wrapMode: Text.Wrap
            color: Kirigami.Theme.negativeTextColor
        }

        Kirigami.Separator { Kirigami.FormData.isSection: true }

        // ── Display options ────────────────────────────────────────────
        QQC2.CheckBox {
            Kirigami.FormData.label: i18n("Border:")
            text: i18n("Remove widget border and background")
            checked: cfg_noBorder
            onToggled: cfg_noBorder = checked
        }

        RowLayout {
            Kirigami.FormData.label: i18n("Opacity:")
            spacing: Kirigami.Units.smallSpacing

            QQC2.Slider {
                id: opacitySlider
                from: 0.1; to: 1.0; stepSize: 0.05
                value: cfg_widgetOpacity
                Layout.preferredWidth: Kirigami.Units.gridUnit * 10
                onMoved: cfg_widgetOpacity = value
            }

            QQC2.Label {
                text: Math.round(opacitySlider.value * 100) + "%"
                Layout.minimumWidth: Kirigami.Units.gridUnit * 2
            }
        }
    }
}
