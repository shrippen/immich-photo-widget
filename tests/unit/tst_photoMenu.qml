import QtQuick
import QtTest
import "../../contents/ui"

// The context menu: its entries, and the photo they are about.
ActionCase {
    id: test
    name: "PhotoMenu"

    function entries(menu) {
        const out = [];
        for (let i = 0; i < menu.entries.length; i++) {
            const entry = menu.entries[i];
            if (entry.visible && !entry.isSeparator) {
                out.push(entry.text);
            }
        }
        return out;
    }

    function test_menu() {
        const s = connectTo("v4");
        const menu = createTemporaryObject(menus, test, { actions: s.actions });
        tryCompare(s.view, "shownId", "own");
        compare(entries(menu), ["View large", "Next photo", "Pause", "Add to favorites", "Don't show this photo again",
                                "Choose photos…"]);
        s.actions.togglePause();
        compare(entries(menu)[2], "Resume");
        s.actions.hide();
        tryCompare(s.view, "shownId", "other-album");
        compare(entries(menu), ["View large", "Add to favorites", "Don't show this photo again",
                                "Show hidden photos again",
                                "Choose photos…"]);
        s.actions.hide();
        tryCompare(s.view, "shownId", "");
        compare(entries(menu), ["Show hidden photos again", "Choose photos…"]);
    }

    function trigger(menu, text) {
        Array.from(menu.entries).find(function(a) { return a.text === text; }).trigger();
    }

    // The slideshow went on under the open menu (QA round 1, Q1-01).
    function test_menuMeansItsPhoto() {
        const s = connectTo("v4", { photoCount: 5 });
        const menu = createTemporaryObject(menus, test, { actions: s.actions });
        tryCompare(s.view, "shownId", "own");
        menu.aim.open();
        s.view.advance();
        tryCompare(s.view, "shownId", "other-album");

        trigger(menu, "Add to favorites");
        tryVerify(function() { return s.feed.isFavorite("own"); });
        verify(!s.feed.isFavorite("other-album"));
        tryVerify(function() { return serverMark("v4", "own"); });
    }

    function test_menuHidesItsPhoto() {
        const s = connectTo("v4");
        const menu = createTemporaryObject(menus, test, { actions: s.actions });
        tryCompare(s.view, "shownId", "own");
        menu.aim.open();
        s.view.advance();
        tryCompare(s.view, "shownId", "other-album");

        trigger(menu, "Don't show this photo again");
        compare(s.settings.hiddenPhotos, ["own"]);
        compare(s.view.shownId, "other-album");
    }

    // A turn came due under the menu: what was chosen is seen on its photo first.
    function test_menuKeepsItsPhoto_data() {
        return [{ tag: "large", text: "View large" }, { tag: "favorite", text: "Add to favorites" }];
    }

    function test_menuKeepsItsPhoto(data) {
        const s = connectTo("v4");
        const menu = createTemporaryObject(menus, test, { actions: s.actions });
        s.view.isResting = Qt.binding(function() { return menu.aim.isHolding; });
        tryCompare(s.view, "shownId", "own");
        menu.aim.open();
        s.view.intervalSeconds = 1;
        tryVerify(function() { return s.view._isDue; });

        trigger(menu, data.text);
        wait(500);
        compare(s.view.shownId, "own");
        tryCompare(s.view, "shownId", "other-album");
    }

    // Opened again: held without a gap a due turn could slip through.
    function test_menuAgain() {
        const s = connectTo("v4");
        const menu = createTemporaryObject(menus, test, { actions: s.actions });
        const gaps = createTemporaryObject(spies, test, { target: menu.aim, signalName: "isHoldingChanged" });
        tryCompare(s.view, "shownId", "own");
        menu.aim.open();
        menu.aim.open();
        compare(gaps.count, 1);
    }

    // Opened before the first photo came: the entries are about the one that comes.
    function test_menuBeforeThePhoto() {
        const s = connectTo("v4", { kind: "favorites" });
        const menu = createTemporaryObject(menus, test, { actions: s.actions });
        compare(s.actions.photoId, "");
        menu.aim.open();
        tryVerify(function() { return s.actions.isFavorite; });
        verify(menu.aim.isFavorite);
    }

    // The photo stays while the menu is read, but not for good: Plasma does not tell when a menu closes.
    function test_menuHoldsThePhoto() {
        const s = connectTo("v4");
        const menu = createTemporaryObject(menus, test, { actions: s.actions });
        tryCompare(s.view, "shownId", "own");
        verify(!menu.aim.isHolding);

        menu.aim.open();
        verify(menu.aim.isHolding);
        trigger(menu, "Pause");
        verify(!menu.aim.isHolding);

        menu.aim.holdTime = 50;
        menu.aim.open();
        tryCompare(menu.aim, "isHolding", false);
    }

    function test_menuFavorite() {
        const s = connectTo("v4", { kind: "favorites" });
        const menu = createTemporaryObject(menus, test, { actions: s.actions });
        tryVerify(function() { return s.view.shownId !== ""; });
        compare(entries(menu)[3], "Remove from favorites");
    }

    function test_menuDaily() {
        const s = connectTo("v4", {}, dailies);
        const menu = createTemporaryObject(menus, test, { actions: s.actions });
        tryVerify(function() { return s.view.shownId !== ""; });
        compare(entries(menu), ["View large", "Add to favorites", "Don't show this photo again",
                                "Choose photos…"]);
    }
}
