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

    property bool waitsForKey: false
    property bool walletLocked: false

    function loadKey() {
        const server = serverUrl;
        walletLocked = false;
        waitsForKey = server !== "";
        if (!waitsForKey) {
            return;
        }

        keyStore.load(server, function(ok, key) {
            // The address changed meanwhile: its own key is on the way.
            if (server !== root.serverUrl) {
                return;
            }
            waitsForKey = false;
            walletLocked = !ok;
            photoFeed.apiKey = key;
        });
    }

    // Later, so that several reasons at once ask for the wallet's password only once.
    Component.onCompleted: Qt.callLater(loadKey)
    // The key of the old server must not go to the new one.
    onServerUrlChanged: {
        photoFeed.apiKey = "";
        Qt.callLater(loadKey);
    }

    Connections {
        target: Plasmoid.configuration
        function onKeyRevisionChanged() {
            Qt.callLater(root.loadKey);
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
        // The photo of the day comes from all photos, not only from the newest ones.
        shuffle: root.config.shufflePhotos || root.config.viewMode !== "slideshow"
        refreshSeconds: root.config.refreshInterval
        keepsPlace: root.config.viewMode === "slideshow"
    }

    ErrorTexts {
        id: errorTexts
    }

    // ---- The visible widget ----

    fullRepresentation: Item {
        id: widget

        readonly property string problem: {
            if (root.walletLocked) {
                return API.ErrorKind.LOCKED;
            }
            return photoFeed.error !== API.ErrorKind.NONE ? photoFeed.error : photoFeed.photoError;
        }
        readonly property bool isBusy: root.waitsForKey || photoFeed.loading
        readonly property bool isEmpty: photoFeed.photos.length === 0 || !view.item || view.item.shownId === ""

        implicitWidth:  Kirigami.Units.gridUnit * 20
        implicitHeight: Kirigami.Units.gridUnit * 15

        Loader {
            id: view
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
            visible: widget.isBusy && photoFeed.photos.length === 0
        }

        // Keeps the message readable on a photo.
        Rectangle {
            anchors.fill: message
            anchors.margins: -Kirigami.Units.largeSpacing
            visible: message.visible && !widget.isEmpty
            radius: Kirigami.Units.cornerRadius
            color: Kirigami.Theme.backgroundColor
        }

        ColumnLayout {
            id: message
            anchors.centerIn: parent
            width: parent.width - Kirigami.Units.gridUnit * 2
            spacing: Kirigami.Units.largeSpacing
            // Photos stay on screen without a connection; what only the settings solve is told anyway.
            visible: widget.problem !== API.ErrorKind.NONE && !root.waitsForKey
                     && (errorTexts.needsSettings(widget.problem) || (widget.isEmpty && !widget.isBusy))

            PlasmaComponents3.Label {
                Layout.fillWidth: true
                text: errorTexts.text(widget.problem)
                wrapMode: Text.Wrap
                horizontalAlignment: Text.AlignHCenter
            }

            PlasmaComponents3.Button {
                Layout.alignment: Qt.AlignHCenter
                visible: errorTexts.needsSettings(widget.problem)
                icon.name: "configure"
                text: i18n("Open settings")
                onClicked: Plasmoid.internalAction("configure").trigger()
            }

            PlasmaComponents3.Button {
                Layout.alignment: Qt.AlignHCenter
                visible: !errorTexts.needsSettings(widget.problem)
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
