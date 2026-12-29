import QtQuick
import QtTest
import "../../contents/ui"

// The hidden photos, to see them and bring single ones back (QA round 2, Q2-13).
LargeCase {
    id: test
    name: "HiddenPhotos"

    Component { id: pages; HiddenPhotos { anchors.fill: parent } }
    Component { id: windows; HiddenWindow {} }

    readonly property string june: Qt.locale().standaloneMonthName(5) + " 2019"

    function hidden(ids) {
        const s = connected();
        s.settings.hiddenPhotos = ids;
        return s;
    }

    function openPage(s) {
        const page = keep(createTemporaryObject(pages, test, { actions: s.actions, feed: s.feed }));
        verify(waitForRendering(page));
        s.closes = createTemporaryObject(spies, test, { target: page, signalName: "closeRequested" });
        return page;
    }

    function tile(page, id) {
        return findChild(page, "hidden-" + id);
    }

    // The last hidden one first, with its picture and what is known about it.
    function test_tiles() {
        const s = hidden(["favorite-0001", "own"]);
        const page = openPage(s);
        compare(page._ids, ["own", "favorite-0001"]);
        tryVerify(function() { return tile(page, "own").name === "Hamburg, " + june + " · Lina and Ruth"; });
        tryVerify(function() { return tile(page, "own")._uri.startsWith("data:image/"); });
        verify(!tile(page, "own").Accessible.checked);
    }

    // One comes back, the tile stays, so a slip can be taken back.
    function test_oneAndBack() {
        const s = hidden(["favorite-0001", "favorite-0002"]);
        const page = openPage(s);
        verify(!s.feed.photos.some(function(p) { return p.id === "favorite-0001"; }));

        mouseClick(tile(page, "favorite-0001"));
        compare(s.settings.hiddenPhotos, ["favorite-0002"]);
        verify(tile(page, "favorite-0001").Accessible.checked);
        verify(!tile(page, "favorite-0002").Accessible.checked);
        tryVerify(function() { return s.feed.photos.some(function(p) { return p.id === "favorite-0001"; }); });

        mouseClick(tile(page, "favorite-0001"));
        compare(s.settings.hiddenPhotos, ["favorite-0002", "favorite-0001"]);
        verify(!tile(page, "favorite-0001").Accessible.checked);
    }

    function test_all() {
        const s = hidden(["favorite-0001", "favorite-0002"]);
        const page = openPage(s);
        const all = findChild(page, "revealAll");
        verify(all.enabled);
        all.clicked();
        compare(s.settings.hiddenPhotos, []);
        verify(tile(page, "favorite-0002").Accessible.checked);
        verify(!all.enabled);

        findChild(page, "done").clicked();
        compare(s.closes.count, 1);
    }

    function test_keys() {
        const s = hidden(["favorite-0001", "favorite-0002", "favorite-0003"]);
        const page = openPage(s);
        page.start();
        verify(tile(page, "favorite-0003").activeFocus);
        keyClick(Qt.Key_Right);
        verify(tile(page, "favorite-0002").activeFocus);
        keyClick(Qt.Key_Space);
        compare(s.settings.hiddenPhotos, ["favorite-0001", "favorite-0003"]);
        keyClick(Qt.Key_Escape);
        compare(s.closes.count, 1);
    }

    // The photo no longer exists: the tile stays without a picture and can be let go.
    function test_gonePhoto() {
        const s = hidden(["nowhere"]);
        const page = openPage(s);
        compare(tile(page, "nowhere").name, "Photo");
        tile(page, "nowhere").clicked();
        compare(s.settings.hiddenPhotos, []);
    }

    function test_window() {
        const s = hidden(["favorite-0001"]);
        const window = createTemporaryObject(windows, test, { actions: s.actions, feed: s.feed });
        const content = findChild(window, "content");
        verify(!window.visible);
        compare(content.item, null);
        compare(window.title, "Hidden photos");
        compare(window.transientParent, null);

        window.open(test);
        verify(window.visible);
        verify(content.item !== null);
        content.item.closeRequested();
        tryCompare(window, "visible", false);
        tryCompare(content, "item", null);
    }
}
