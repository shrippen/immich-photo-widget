import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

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

    // The page scrolls along, so that the item with the focus is in view as a whole.
    function _reveal(item) {
        const top = item.mapToItem(photosPage.flickable.contentItem, 0, 0).y;
        const lowest = top + item.height - photosPage.flickable.height;
        photosPage.flickable.contentY = Math.min(top, Math.max(photosPage.flickable.contentY, lowest));
    }

    // ------------------------------------------------------------------
    ColumnLayout {
        anchors { left: parent.left; right: parent.right; top: parent.top }
        spacing: Kirigami.Units.largeSpacing

        // Plasma opens this page first, so somebody new lands here.
        Kirigami.InlineMessage {
            Layout.fillWidth: true
            visible: cfg_serverUrl === "" || cfg_keyRevision <= 0
            text: i18n("Connect to your photo server first: choose “%1” on the left.", i18n("Connection"))
        }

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
        TilePicker {
            wanted: isAlbum
            serverUrl: cfg_serverUrl
            revision: cfg_keyRevision
            idText: cfg_albumId
            names: cfg_albumName
            noneText: i18n("No albums selected")
            countText: i18np("1 album", "%1 albums selected", chosenCount)
            emptyText: i18n("There are no albums here yet.")
            iconName: "folder-pictures"
            fetch: serverLink.fetchAlbums
            loadPicture: serverLink.loadCover
            entryOf: function(album) {
                return { entryId: album.id, entryName: album.albumName || i18n("Unnamed Album"),
                         count: album.assetCount, pictureId: album.albumThumbnailAssetId || "" };
            }
            onFocused: function(tile) {
                photosPage._reveal(tile);
            }
            onChosen: function(idText, names) {
                cfg_albumId = idText;
                cfg_albumName = names;
            }
        }

        // ── People multi-picker ────────────────────────────────────────
        TilePicker {
            wanted: isPeople
            serverUrl: cfg_serverUrl
            revision: cfg_keyRevision
            idText: cfg_personId
            names: cfg_personName
            noneText: i18n("No people selected")
            countText: i18np("1 person", "%1 people selected", chosenCount)
            emptyText: i18n("People appear here once you have given them a name in Immich.")
            shape: ChoiceTile.Shape.Face
            iconName: "user-identity"
            fetch: serverLink.fetchPeople
            loadPicture: serverLink.loadFace
            entryOf: function(person) {
                const name = (person.name || "").trim();
                return { entryId: person.id, entryName: name, count: -1, pictureId: person.id,
                         isUnlisted: name === "" };
            }
            onFocused: function(tile) {
                photosPage._reveal(tile);
            }
            onChosen: function(idText, names) {
                cfg_personId = idText;
                cfg_personName = names;
            }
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
