import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import org.kde.plasma.components 3.0 as PlasmaComponents3

import "ImmichApi.js" as API
import "PhotoSource.js" as Source

PlasmoidItem {
    id: root

    readonly property var config: Plasmoid.configuration
    readonly property string serverUrl: API.cleanUrl(config.serverUrl)

    Plasmoid.backgroundHints: config.noBorder ? PlasmaCore.Types.NoBackground
                                              : PlasmaCore.Types.DefaultBackground

    preferredRepresentation: fullRepresentation

    // "a,b" -> ["a", "b"]
    function idList(text) {
        return text.split(",").filter(function(id) { return id !== ""; });
    }

    // ---- The key comes from the wallet, never from the configuration ----

    function loadKey() {
        if (serverUrl === "") {
            return;
        }
        keyStore.load(serverUrl, function(key) { photoFeed.apiKey = key; });
    }

    Component.onCompleted: loadKey()
    onServerUrlChanged: loadKey()

    Connections {
        target: Plasmoid.configuration
        function onKeyRevisionChanged() {
            root.loadKey();
        }
    }

    KeyStore {
        id: keyStore
    }

    PhotoFeed {
        id: photoFeed
        serverUrl: root.serverUrl
        kind: root.config.contentSource
        ids: {
            switch (kind) {
            case Source.Kind.ALBUM:
                return root.idList(root.config.albumId);
            case Source.Kind.PEOPLE:
                return root.idList(root.config.personId);
            default:
                return [];
            }
        }
        count: root.config.photoCount
        useAll: root.config.useAllPhotos
        shuffle: root.config.shufflePhotos
        refreshSeconds: root.config.refreshInterval
    }

    ErrorTexts {
        id: errorTexts
    }

    // ---- The visible widget ----

    fullRepresentation: Item {
        implicitWidth:  Kirigami.Units.gridUnit * 20
        implicitHeight: Kirigami.Units.gridUnit * 15

        Loader {
            anchors.fill: parent
            opacity: root.config.widgetOpacity
            sourceComponent: root.config.viewMode === "slideshow" ? slideshow : dailyPhoto
        }

        Component {
            id: slideshow
            SlideshowView {
                feed: photoFeed
                intervalSeconds: root.config.slideshowInterval
            }
        }

        Component {
            id: dailyPhoto
            DailyPhotoView {
                feed: photoFeed
                widgetId: String(Plasmoid.id)
                sourceId: [root.serverUrl, photoFeed.kind].concat(photoFeed.ids).join(" ")
                resetHour: root.config.dailyResetHour
            }
        }

        PlasmaComponents3.BusyIndicator {
            anchors.centerIn: parent
            visible: photoFeed.loading && photoFeed.photos.length === 0
        }

        ColumnLayout {
            anchors.centerIn: parent
            width: parent.width - Kirigami.Units.gridUnit * 2
            spacing: Kirigami.Units.largeSpacing
            visible: photoFeed.error !== API.ErrorKind.NONE && !photoFeed.loading && photoFeed.photos.length === 0

            PlasmaComponents3.Label {
                Layout.fillWidth: true
                text: errorTexts.text(photoFeed.error)
                wrapMode: Text.Wrap
                horizontalAlignment: Text.AlignHCenter
            }

            PlasmaComponents3.Button {
                Layout.alignment: Qt.AlignHCenter
                visible: errorTexts.needsSettings(photoFeed.error)
                icon.name: "configure"
                text: i18n("Open settings")
                onClicked: Plasmoid.internalAction("configure").trigger()
            }

            PlasmaComponents3.Button {
                Layout.alignment: Qt.AlignHCenter
                // Without a key but with a server the wallet was locked: asking again helps.
                visible: !errorTexts.needsSettings(photoFeed.error)
                         || (photoFeed.error === API.ErrorKind.NOT_CONNECTED && root.serverUrl !== "")
                icon.name: "view-refresh"
                text: i18n("Try again")
                onClicked: {
                    root.loadKey();
                    photoFeed.reload();
                }
            }
        }
    }
}
