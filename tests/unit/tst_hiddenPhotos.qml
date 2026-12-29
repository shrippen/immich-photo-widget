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

    // The server is away as it opens: said so, and the pictures come once it is back.
    function test_away_data() {
        return [{ tag: "server", fail: "503", says: "The photos come back by themselves." },
                { tag: "key", fail: "401", says: "The photo server does not accept the API key. Please connect again in the settings." }];
    }

    function test_away(data) {
        const s = hidden(["favorite-0001", "own"]);
        change("fail=" + data.fail);
        const page = openPage(s);
        const says = findChild(page, "problem");
        tryVerify(function() { return says.visible; });
        compare(says.text, data.says);
        compare(tile(page, "own").name, "Photo");

        change("");
        page.askEvery = 50;
        tryVerify(function() { return tile(page, "own")._uri.startsWith("data:image/"); });
        tryVerify(function() { return tile(page, "own").name.startsWith("Hamburg"); });
        tryVerify(function() { return !says.visible; });
    }

    // One broken picture among others is not the server's trouble, also when asked for again.
    function test_oneBroken_data() {
        return [{ tag: "failing", id: "failing-1" }, { tag: "damaged", id: "damaged-1" }];
    }

    function test_oneBroken(data) {
        const s = hidden(["favorite-0001", data.id]);
        const page = openPage(s);
        tryVerify(function() { return tile(page, "favorite-0001")._uri !== ""; });
        page.askEvery = 50;
        wait(400);
        verify(!findChild(page, "problem").visible);
    }

    // Alone, a broken one is not blamed on the connection either.
    function test_onlyBroken() {
        const s = hidden(["failing-1"]);
        const page = openPage(s);
        tryVerify(function() { return findChild(page, "problem").visible; });
        verify(!findChild(page, "problem").text.includes("does not answer"));
    }

    function many() {
        return Array.from({ length: 100 }, function(x, n) { return "favorite-" + String(n + 100).padStart(4, "0"); });
    }

    // More than the window shows: those further down are not missing.
    function test_manyRest() {
        const page = openPage(hidden(many()));
        page.askEvery = 50;
        tryVerify(function() { return !page._isIncomplete; });
        const tries = page._tries;
        wait(300);
        compare(page._tries, tries);
    }

    // It breaks off while scrolling: said, and no longer once all that is seen is there.
    function test_awayWhileScrolling_data() {
        return [{ tag: "503", fail: "503" }, { tag: "401", fail: "401" }];
    }

    function test_awayWhileScrolling(data) {
        const page = openPage(hidden(many()));
        const says = findChild(page, "problem");
        const grid = findChild(page, "hiddenGrid");
        tryVerify(function() { return !page._isIncomplete; });
        verify(!says.visible);

        change("fail=" + data.fail);
        grid.positionViewAtEnd();
        tryVerify(function() { return says.visible; });
        change("");
        grid.positionViewAtBeginning();
        tryVerify(function() { return !says.visible; });
    }

    // The server is back, but the only photo is deleted by now.
    function test_awayThenGone() {
        const s = hidden(["missing-1"]);
        change("fail=503");
        const page = openPage(s);
        tryVerify(function() { return findChild(page, "problem").visible; });
        change("");
        page.askEvery = 50;
        tryVerify(function() { return !findChild(page, "problem").visible; });
    }

    // The picture came, date and place did not: they are asked for again.
    function test_wordsLater() {
        const s = hidden(["own"]);
        change("fail=503");
        const page = openPage(s);
        tryVerify(function() { return findChild(page, "problem").visible && !s.feed._records._asked["own"]; });
        page._pictureEnded("own", null);
        change("");
        page.askEvery = 50;
        tryVerify(function() { return tile(page, "own").name.startsWith("Hamburg"); });
    }

    // A proxy says 404 while Immich starts.
    function test_startingServer() {
        const s = hidden(["own"]);
        change("fail=404");
        const page = openPage(s);
        wait(200);
        change("");
        page.askEvery = 50;
        tryVerify(function() { return tile(page, "own")._uri !== "" && tile(page, "own").name !== "Photo"; });
    }

    // Less and less often, and not at all while nobody looks.
    function test_asksLess() {
        const s = hidden(["own"]);
        change("fail=503");
        const page = openPage(s);
        page.askEvery = 50;
        tryVerify(function() { return page._tries >= 3; });
        verify(page._wait >= 400);
        s.feed.isUnwatched = true;
        const tries = page._tries;
        wait(1000);
        compare(page._tries, tries);
    }

    // The feed has seen that the server is back: no waiting for the next try.
    function test_backAtOnce() {
        const s = hidden(["own"]);
        change("fail=503");
        const page = openPage(s);
        tryVerify(function() { return findChild(page, "problem").visible && !s.feed._records._asked["own"]; });
        change("");
        s.feed.photoDue();
        tryVerify(function() { return tile(page, "own")._uri !== "" && tile(page, "own").name !== "Photo"; });
    }

    // One hidden in the widget while the window is open comes in front.
    function test_hiddenMeanwhile() {
        const s = hidden(["favorite-0001"]);
        const page = openPage(s);
        s.actions.conceal("favorite-0002");
        compare(page._ids, ["favorite-0002", "favorite-0001"]);
        tryVerify(function() { return tile(page, "favorite-0002") !== null; });
        findChild(page, "revealAll").clicked();
        compare(s.settings.hiddenPhotos, []);
        compare(page._ids.length, 2);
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
