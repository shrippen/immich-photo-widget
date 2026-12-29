import QtQuick
import QtTest
import "../../contents/ui/Permissions.js" as Permissions

// What step 3 shows for the choice of the chosen source.
SetupCase {
    id: test
    name: "SetupChoice"

    // The empty-choice text of each picker on screen.
    function pickers(item, found = []) {
        if (item.noneText !== undefined && item.visible) {
            found.push(item.noneText);
        }
        for (const child of item.children) {
            pickers(child, found);
        }
        return found;
    }

    function test_picker_data() {
        return [
            { tag: "recent", picker: "", note: "" },
            { tag: "album", picker: "No albums selected", note: "Choose at least one album." },
            { tag: "people", picker: "No people selected", note: "Choose at least one person." },
            { tag: "themes", picker: "", note: "Choose at least one theme or type a word." }
        ];
    }

    function test_picker(data) {
        const s = open();
        toPhotos(s);
        card(s, data.tag).clicked();
        tryCompare(pickers(s.view), "length", data.picker === "" ? 0 : 1);
        compare(pickers(s.view).join(), data.picker);
        compare(waitsFor(s), data.note);
        compare(item(s, "next").enabled, data.note === "");
    }

    function test_preset_data() {
        return [
            { tag: "another", clicks: ["people"], source: "people" },
            { tag: "two others", clicks: ["people", "random"], source: "random people" },
            { tag: "itself first", clicks: ["recent", "random"], source: "recent random" },
            { tag: "back again", clicks: ["random", "recent"], source: "recent random" },
            { tag: "chosen before", stored: "favorites", clicks: ["random"], source: "favorites random" }
        ];
    }

    // The first pick takes the place of the preselected "Recent" (QA round 2, Q2-02).
    function test_preset(data) {
        const s = open({ contentSource: data.stored || "recent" });
        toPhotos(s);
        for (const kind of data.clicks) {
            card(s, kind).clicked();
        }
        compare(s.view._shown.contentSource, data.source);
    }

    // The setup once more, e.g. "Change" of the wallpaper: "Recent" was somebody's choice.
    function test_presetAgain() {
        const s = open();
        s.view.isAgain = true;
        toPhotos(s);
        card(s, "random").clicked();
        compare(s.view._shown.contentSource, "recent random");
    }

    function test_wholeList_data() {
        return [{ tag: "few", count: 24, isWhole: true }, { tag: "many", count: 200, isWhole: false }];
    }

    // No list that scrolls inside the step, which scrolls itself (QA round 2, Q2-11).
    function test_wholeList(data) {
        change("albums=" + data.count);
        const s = open();
        toPhotos(s);
        card(s, "album").clicked();
        const grid = function() {
            return find(s.view, function(i) { return i.cellHeight !== undefined && i.visible && i.count === data.count; });
        };
        tryVerify(function() { return grid() !== null; });
        tryVerify(function() { return (grid().contentHeight <= grid().height + 1) === data.isWhole; });
    }

    // Tab reaches one tile, the arrow keys the others, also where the list does not scroll.
    function test_arrowsOnTiles() {
        change("albums=24");
        const s = open();
        toPhotos(s);
        card(s, "album").clicked();
        const tile = function(name) {
            return find(s.view, function(i) { return i.name === name && i.subtitle !== undefined; });
        };
        tryVerify(function() { return tile("Album 000") !== null; });
        tile("Album 000").forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Right);
        tryVerify(function() { return tile("Album 001").activeFocus; });
        keyClick(Qt.Key_Down);
        tryVerify(function() { return !tile("Album 001").activeFocus && tile("Album 000").activeFocus === false; });
        keyClick(Qt.Key_Space);
        compare(s.view._shown.albumId.length > 0, true);
    }

    // A long list scrolls by itself; the step has to follow it.
    function test_arrowsInLongList() {
        change("albums=200");
        const s = open();
        toPhotos(s);
        card(s, "album").clicked();
        const tile = function(name) {
            return find(s.view, function(i) { return i.name === name && i.subtitle !== undefined; });
        };
        tryVerify(function() { return tile("Album 000") !== null; });
        tile("Album 000").forceActiveFocus(Qt.TabFocusReason);
        const focused = function() {
            return find(s.view, function(i) { return i.activeFocus && i.subtitle !== undefined; });
        };
        for (let step = 0; step < 15; step++) {
            keyClick(step < 13 ? Qt.Key_Down : Qt.Key_Up);
            wait(20);
        }
        const page = item(s, "view");
        tryVerify(function() {
            const top = focused().mapToItem(page, 0, 0).y;
            return top >= -1 && (top + focused().height <= page.height + 1 || Math.abs(top) <= 1);
        }, 1000);
    }

    // Over the tiles, too, the wheel turns the page.
    function test_wheelOverTiles() {
        change("albums=24");
        const s = open();
        toPhotos(s);
        card(s, "album").clicked();
        const tile = function() {
            return find(s.view, function(i) { return i.name === "Album 012" && i.subtitle !== undefined; });
        };
        tryVerify(function() { return tile() !== null; });
        const page = item(s, "view");
        tryVerify(function() { return page.contentHeight > 1500; });
        page.contentY = 800;
        waitForRendering(s.view);
        mouseWheel(s.view, s.view.width / 2, s.view.height / 2, 0, -120);
        tryVerify(function() { return page.contentY > 800; }, 1000);
    }

    function find(item, accepts) {
        if (accepts(item)) {
            return item;
        }
        for (const child of item.children) {
            const found = find(child, accepts);
            if (found) {
                return found;
            }
        }
        return null;
    }

    function test_shared_data() {
        return [{ tag: "with people", query: "", isShared: true }, { tag: "not", query: "unshared=1", isShared: false },
                { tag: "a link alone", query: "linked=1", isShared: false }];
    }

    // Which album is shared, and what comes of it (QA round 2, Q2-06).
    function test_shared(data) {
        change(data.query);
        const s = open();
        toPhotos(s);
        card(s, "album").clicked();
        const tile = function(name) {
            return find(s.view, function(i) { return i.name === name && i.subtitle !== undefined; });
        };
        tryVerify(function() { return tile("shared") !== null; });
        compare(tile("shared").subtitle, data.isShared ? "2 items · shared" : "2 items");
        compare(tile("second").subtitle, "1 item");
        compare(item(s, "listNote").visible, data.isShared);
    }

    function test_themes_data() {
        return [{ tag: "a tile" }, { tag: "a word" }];
    }

    // Either is enough; "Done" stores both as they are.
    function test_themes(data) {
        const s = open();
        toPhotos(s);
        only(s, "themes");
        verify(!item(s, "next").enabled);
        if (data.tag === "a tile") {
            item(s, "snow").clicked();
        } else {
            item(s, "themeWord").forceActiveFocus(Qt.TabFocusReason);
            keyClick("o");
        }
        compare(waitsFor(s), "");
        compare(s.settings.themes, "");
        next(s);
        compare(s.settings.contentSource, "themes");
        compare(s.settings.themes, data.tag === "a tile" ? "snow" : "");
        compare(s.settings.themeWord, data.tag === "a tile" ? "" : "o");
    }

    // Several cards: a list for each, and "Done" waits for all of them.
    function test_mix() {
        const s = open();
        toPhotos(s);
        card(s, "recent").clicked();
        card(s, "album").clicked();
        card(s, "themes").clicked();
        tryCompare(pickers(s.view), "length", 1);
        compare(waitsFor(s), "Choose at least one album.");
        item(s, "snow").clicked();
        verify(!item(s, "next").enabled);
        s.view._choice = Object.assign({}, s.view._choice, { albumId: "shared", albumName: ["shared"] });
        compare(waitsFor(s), "");
        next(s);
        compare(s.settings.contentSource, "recent album themes");
    }

    // Without the right there is nothing to choose from; the note says why.
    function test_noRight_data() {
        return [
            { tag: "album", lacking: "album.read" },
            { tag: "people", lacking: "person.read" }
        ];
    }

    function test_noRight(data) {
        const all = Permissions.NEEDED.concat(Permissions.OPTIONAL);
        change("rights=" + all.filter(function(r) { return r !== data.lacking; }).join(","));
        const s = open();
        toPhotos(s);
        card(s, data.tag).clicked();
        wait(50);
        compare(pickers(s.view).join(), "");
        verify(item(s, "chooseNote").visible);
    }

    function test_storedChoice_data() {
        return [
            { tag: "album", ids: "albumId", names: "albumName", id: "shared" },
            { tag: "people", ids: "personId", names: "personName", id: "p1" }
        ];
    }

    // Chosen before: shown as such, and "Done" is ready and keeps it.
    function test_storedChoice(data) {
        const changes = { contentSource: data.tag };
        changes[data.ids] = data.id;
        changes[data.names] = ["Old"];
        const s = open(changes);
        toPhotos(s);
        compare(waitsFor(s), "");
        next(s);
        compare(s.settings[data.ids], data.id);
        compare(s.settings[data.names], ["Old"]);
    }

    // A stored text without a single id is no choice.
    function test_noId() {
        const s = open({ contentSource: "album", albumId: "," });
        toPhotos(s);
        verify(!item(s, "next").enabled);
        compare(waitsFor(s), "Choose at least one album.");
    }
}
