import QtQuick
import QtTest
import "../../contents/ui"
import "../../contents/ui/Kante"

// The strip's frames stand out on the dark ground, whatever the theme's accent, and show in full.
TestCase {
    id: test
    name: "StripFrames"
    when: windowShown
    width: 800
    height: 100
    visible: true

    Component {
        id: feeds
        QtObject {
            property var photos: [{ id: "one" }, { id: "two" }, { id: "three" }]
            signal photoDue()
            signal refreshed()
            function info(id) {} function askAbout(assetId) {}
            function loadSmall(photoId, callback) {}
        }
    }
    Component { id: strips; PhotoStrip { width: 800 } }

    function i18n(text) {
        const args = Array.from(arguments).slice(1);
        return (text).replace(/%(\d)/g, function(all, n) { return args[n - 1]; });
    }

    // A frame of this tile: seen on the stage, and not under the picture.
    function frameOf(tile) {
        const frame = tile.background.border;
        verify(KanteStyle.contrastOf(frame.color, KanteStyle.stageColor) >= 3, "" + frame.color);
        verify(tile.padding >= frame.width);
        return frame;
    }

    function tiles(item) {
        const own = item.pictureId !== undefined ? [item] : [];
        return Array.from(item.children).reduce(function(all, child) { return all.concat(tiles(child)); }, own);
    }

    function test_frames() {
        const feed = createTemporaryObject(feeds, test);
        const strip = createTemporaryObject(strips, test, { feed: feed });
        // After the feed: the strip looks the photo up in it.
        strip.currentId = "one";
        tryVerify(function() { return tiles(strip).length === 3; });
        const current = tiles(strip)[0];
        const other = tiles(strip)[1];

        verify(frameOf(current).width > 0);
        compare(other.background.border.width, 0);

        other.forceActiveFocus(Qt.TabFocusReason);
        const focused = frameOf(other);
        verify(focused.width > 0);
        // Not to be mistaken for the one on screen.
        verify(!Qt.colorEqual(focused.color, current.background.border.color));
    }
}
