import QtQuick
import QtQuick.Templates as T
import org.kde.kirigami as Kirigami

import "Kante"
import "ErrorKinds.js" as Errors

/**
 * The photos before and after the one on screen, small; a click jumps there. Only the tiles seen
 * exist, so only their pictures are asked for.
 *
 *   [ .. ] [ .. ] [current] [ .. ] [ .. ]
 */
Item {
    id: strip

    required property var feed
    // The photo on screen
    property string currentId
    // Set while the one on screen comes in between: the strip stays at this one.
    property string anchorId: ""

    signal picked(string photoId)
    // Tiles without a picture ask for it once more.
    signal askAgain()

    // How long a tile stays without before it asks by itself.
    property int askEvery: 30000

    readonly property int most: 9
    readonly property real tileWidth: Kirigami.Units.gridUnit * 5
    readonly property real tileHeight: Kirigami.Units.gridUnit * 7 / 2

    readonly property int count: feed.photos.length
    // A hidden strip has no tiles, so it asks for nothing.
    readonly property int shown: !visible ? 0 : Math.max(0, Math.min(count, most, Math.floor(
        (width + row.spacing) / (tileWidth + row.spacing))))
    // Where the photo on screen is; it stays while that is in no list, e.g. just hidden.
    property int _at: 0
    // The one on screen in the middle, but no gap at the ends of the list.
    readonly property int _first: Math.max(0, Math.min(_at - Math.floor(shown / 2), count - shown))

    implicitHeight: tileHeight

    // The theme's accent, lighter where it would sink into the dark stage.
    readonly property color _accent: KanteStyle.readable(KanteStyle.accentColor, KanteStyle.stageColor, 3)

    function _locate() {
        const id = anchorId || currentId;
        const at = feed.photos.findIndex(function(p) { return p.id === id; });
        if (at >= 0) {
            _at = at;
        }
    }

    // A new photo on screen came from the server, so what failed before may come now.
    onCurrentIdChanged: {
        _locate();
        askAgain();
    }
    onAnchorIdChanged: _locate()
    Component.onCompleted: _locate()

    Connections {
        target: strip.feed
        function onPhotosChanged() {
            strip._locate();
        }
        // A large photo that an outage kept away is worth a try now, so are the small ones.
        function onPhotoDue() {
            strip.askAgain();
        }
        function onRefreshed() {
            strip._checkTiles();
        }
    }

    // The feed does not notice every outage, e.g. in a pause.
    Timer {
        interval: strip.askEvery
        repeat: true
        running: strip.shown > 0
        onTriggered: strip.askAgain()
    }

    readonly property Lifetime _life: Lifetime {}

    // A list that waits for its end keeps archived photos: their tiles go. The photo on screen is
    // the view's to ask about.
    function _checkTiles() {
        const ids = feed.photos.slice(_first, _first + shown).map(function(p) { return p.id; });
        ids.filter(function(id) { return id !== strip.currentId; }).forEach(function(id) {
            strip.feed.checkPhoto(id, strip._life.bind(function(err) {
                if (err && err.kind === Errors.ErrorKind.GONE) {
                    strip.feed.drop(id);
                }
            }));
        });
    }

    ThumbnailQueue {
        id: pictures
        load: function(photoId, callback) { strip.feed.loadSmall(photoId, callback); }
    }

    component Tile: T.AbstractButton {
        id: tile

        required property int index
        readonly property var photo: strip.feed.photos[strip._first + index]
        // For ThumbnailQueue
        readonly property string pictureId: photo ? photo.id : ""
        readonly property bool isCurrent: pictureId === strip.currentId
        property string uri: ""
        readonly property var info: strip.feed.info(pictureId)

        // Fetch is called a moment later; a tile gone by then must not run it.
        readonly property Lifetime _life: Lifetime {}
        readonly property var fetchLater: _life.bind(fetch)

        function fetch() {
            uri = pictures.uri(pictureId);
            pictures.ask(tile);
        }

        width: strip.tileWidth
        height: strip.tileHeight
        // The frame's room: under the picture it would not show.
        padding: KanteStyle.lineWidth * 2
        focusPolicy: Qt.TabFocus
        Accessible.role: Accessible.Button
        // Number, and date and place where known, e.g. "Photo 3 of 9, Hamburg, June 2019".
        readonly property string place: i18n("Photo %1 of %2", strip._first + index + 1, strip.count)
        Accessible.name: words.spoken ? i18n("%1, %2", place, words.spoken) : place
        // Not as checked: Qt puts the button's own state over that when a screen reader starts.
        Accessible.selectable: true
        Accessible.selected: isCurrent
        Accessible.onPressAction: clicked()
        Keys.onReturnPressed: clicked()
        Keys.onEnterPressed: clicked()
        onClicked: strip.picked(pictureId)

        // Once all is in place: a tile about to move must not ask for its first photo.
        // Asked only for the photo somebody stops at, also one that moves into the tile.
        function _askAbout() {
            if (activeFocus) {
                strip.feed.askAbout(pictureId);
            }
        }
        onActiveFocusChanged: _askAbout()

        // For its words alone: the date and place as the caption writes them.
        PhotoCaption {
            id: words
            visible: false
            info: tile.info
            showPeople: false
        }

        onPictureIdChanged: {
            uri = pictures.uri(pictureId);
            Qt.callLater(fetchLater);
            _askAbout();
        }
        Component.onCompleted: Qt.callLater(fetchLater)

        Connections {
            target: strip
            function onAskAgain() {
                if (tile.uri === "") {
                    Qt.callLater(tile.fetchLater);
                }
            }
        }

        Connections {
            target: pictures
            function onArrived(pictureId, uri) {
                if (pictureId === tile.pictureId) {
                    tile.uri = uri;
                }
            }
        }

        contentItem: Item {
            opacity: tile.isCurrent || tile.hovered || tile.visualFocus ? 1 : 0.6

            Image {
                id: picture
                anchors.fill: parent
                source: tile.uri
                // Decoded small, for sharp screens twice the size.
                sourceSize: Qt.size(width * 2, height * 2)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: false
            }

            Kirigami.Icon {
                anchors.centerIn: parent
                width: Kirigami.Units.iconSizes.medium
                height: width
                visible: tile.uri === ""
                source: "image-x-generic"
                color: KanteStyle.stageTextColor
                isMask: true
            }
        }

        background: Rectangle {
            color: "transparent"
            radius: Kirigami.Units.cornerRadius
            border.width: tile.visualFocus || tile.isCurrent ? tile.padding : 0
            // Light for the keyboard focus, the accent for the photo on screen.
            border.color: tile.visualFocus ? KanteStyle.stageTextColor : strip._accent
        }
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: Kirigami.Units.smallSpacing

        Repeater {
            model: strip.shown
            delegate: Tile {}
        }
    }
}
