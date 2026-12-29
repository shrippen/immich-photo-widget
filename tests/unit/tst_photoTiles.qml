import QtQuick
import QtQuick.Controls as QQC2
import QtTest
import org.kde.plasma.workspace.dbus as DBus
import "../../contents/ui/ErrorKinds.js" as Errors

// The tiles of albums and people on the Photos page.
PhotosCase {
    id: test
    name: "PhotoTiles"

    function test_commaInName_data() {
        return [
            { tag: "album", source: "album", cfg: "cfg_albumName" },
            { tag: "person", source: "people", cfg: "cfg_personName" },
        ];
    }

    function test_commaInName(data) {
        const page = connected(data.source);
        picker(page)._rows = ["Oslo, 2024", "Rome"].map(function(name, row) {
            return { entryId: "id" + row, entryName: name, count: -1, pictureId: "" };
        });

        tile(page, "Oslo, 2024").clicked();
        compare(summary(page), "Oslo, 2024");

        tile(page, "Rome").clicked();
        tile(page, "Oslo, 2024").clicked();
        compare(summary(page), "Rome");
        compare(page[data.cfg], ["Rome"]);
    }

    function test_counted_data() {
        return [
            { tag: "album", source: "album", one: "1 album", two: "2 albums selected" },
            { tag: "person", source: "people", one: "1 person", two: "2 people selected" },
        ];
    }

    // Entries without a name are counted.
    function test_counted(data) {
        const page = connected(data.source);
        picker(page)._rows = ["", "Rome"].map(function(name, row) {
            return { entryId: "id" + row, entryName: name, count: -1, pictureId: "" };
        });

        tile(page, "").clicked();
        compare(summary(page), data.one);

        tile(page, "Rome").clicked();
        compare(summary(page), data.two);
    }

    function test_load_data() {
        return [
            { tag: "album", source: "album", rows: 2, first: "second", second: "2 items · shared",
              subtitle: "1 item", pictured: 1 },
            // The fifth has no name, so it is not offered.
            { tag: "person", source: "people", rows: 4, first: "Person 1", subtitle: "", pictured: 0 },
        ];
    }

    // Loads by itself, with the pictures of what it shows; the key is in no address.
    function test_load(data) {
        const before = requests().length;
        const page = connected(data.source);

        compare(grid(page).count, data.rows);
        compare(tiles(page)[0].name, data.first);
        compare(tiles(page)[0].subtitle, data.subtitle);
        if (data.second) {
            compare(tiles(page)[1].subtitle, data.second);
        }
        tryVerify(function() { return tiles(page)[data.pictured]._uri.startsWith("data:image/"); });
        compare(asked(before, /key/).filter(function(p) { return !p.includes("api-keys"); }), []);
        compare(asked(before, data.source === "album" ? /people/ : /albums/), []);

        tiles(page)[0].clicked();
        compare(summary(page), data.first);
        verify(tiles(page)[0].isChosen);
    }

    // Each list once per opening, again after another connection.
    function test_loadsOnce() {
        const before = requests().length;
        const page = connected("album");
        page.cfg_contentSource = "people";
        tryVerify(function() { return picker(page)._isReady; });
        page.cfg_contentSource = "album";
        wait(100);
        compare(asked(before, /\/albums$/).length, 1);
        compare(asked(before, /\/people\?page=1$/).length, 1);

        page.cfg_keyRevision = 2;
        tryVerify(function() { return asked(before, /\/albums$/).length === 2; });
    }

    function test_noConnection_data() {
        return [
            { tag: "no address", source: "album", url: "", revision: 1 },
            { tag: "never connected", source: "people", url: server, revision: 0 },
            { tag: "nothing to choose", source: "recent", url: "", revision: 0 },
        ];
    }

    // Said on top of the page, whatever the source.
    function test_noConnection(data) {
        const before = requests().length;
        const page = openPage({ cfg_contentSource: data.source, cfg_serverUrl: data.url,
                                cfg_keyRevision: data.revision });
        wait(100);
        verify(says(page, notConnected));
        verify(!says(page, "Try again"));
        compare(asked(before, /albums|people/), []);
    }

    function test_connectedSaysNothing() {
        const page = openPage({ cfg_serverUrl: server, cfg_keyRevision: 1 });
        verify(!says(page, notConnected));
    }

    function test_empty_data() {
        return [
            { tag: "album", source: "album", says: "There are no albums here yet." },
            { tag: "people", source: "people",
              says: "People appear here once you have given them a name in Immich." },
        ];
    }

    function test_empty(data) {
        const page = connected(data.source);
        picker(page)._rows = [];
        verify(says(page, data.says));
    }

    // What was chosen and is gone stands in front and can be unchosen.
    function test_gone() {
        const stored = { cfg_albumId: "shared,lost", cfg_albumName: ["Old name", "Rome"] };
        const page = connected("album", stored);
        tryVerify(function() { return grid(page).count === 3; });

        compare(tiles(page)[0].name, "Rome");
        compare(tiles(page)[0].subtitle, "No longer there");
        verify(tiles(page)[0].isChosen);
        // Loading writes nothing, not even a new name.
        compare(page.cfg_albumId, stored.cfg_albumId);
        compare(page.cfg_albumName, stored.cfg_albumName);

        tiles(page)[0].clicked();
        compare(page.cfg_albumId, "shared");
        compare(page.cfg_albumName, ["Old name"]);
        verify(!tiles(page)[0].isChosen);
    }

    function test_search() {
        change("albums=9");
        const page = connected("album", { cfg_albumId: "album-001", cfg_albumName: ["Album 001"] });
        const search = findAll(picker(page), function(i) { return i.placeholderText !== undefined; })[0];
        verify(search.visible);

        search.text = "ALBUM 00";
        tryCompare(grid(page), "count", 9);
        search.text = "m 004";
        tryCompare(grid(page), "count", 1);
        tiles(page)[0].clicked();
        compare(page.cfg_albumId, "album-001,album-004");

        search.text = "nothing like it";
        tryVerify(function() { return says(page, "Nothing found."); });
        search.text = "";
        tryCompare(grid(page), "count", 9);
        verify(tile(page, "Album 001").isChosen);
    }

    function test_noSearchForFew() {
        change("albums=8");
        const page = connected("album");
        verify(!findAll(picker(page), function(i) { return i.placeholderText !== undefined; })[0].visible);
    }

    function test_manyAlbums() {
        change("albums=300");
        const before = requests().length;
        const page = connected("album");
        compare(grid(page).count, 300);
        tryVerify(function() { return tiles(page)[0]._uri !== ""; });
        wait(500);

        const first = asked(before, /thumbnail/).length;
        verify(first > 0 && first <= 20, first);
        verify(grid(page).height < page.height);

        // Further down: only what is there now is asked for.
        grid(page).positionViewAtEnd();
        tryVerify(function() {
            const last = tile(page, "Album 299");
            return last !== undefined && last._uri !== "";
        });
        wait(300);
        verify(asked(before, /thumbnail/).length <= first * 2 + 4);
    }

    // A picture that does not come leaves the icon and says nothing.
    function test_noPicture() {
        const page = connected("album");
        picker(page)._rows = [{ entryId: "a", entryName: "a", count: 1, pictureId: "missing-a" }];
        wait(300);
        compare(tiles(page)[0]._uri, "");
        compare(tiles(page)[0].iconName, "folder-pictures");
    }

    // A single row does not scroll; the arrow keys go on all the same.
    function test_arrowsInOneRow() {
        const page = connected("album");
        const first = tiles(page)[0];
        first.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Right);
        verify(tiles(page)[1].activeFocus);
    }

    function test_tileKeys() {
        change("albums=12");
        const page = connected("album");
        const columns = grid(page).columns;
        const first = tiles(page)[0];
        compare(first.Accessible.role, Accessible.CheckBox);
        compare(first.Accessible.name, "Album 000");
        compare(first.Accessible.description, "0 items");

        first.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Space);
        verify(first.Accessible.checked);
        keyClick(Qt.Key_Right);
        verify(tile(page, "Album 001").activeFocus);
        keyClick(Qt.Key_Return);
        keyClick(Qt.Key_Down);
        keyClick(Qt.Key_Enter);
        compare(page.cfg_albumName, ["Album 000", "Album 001", "Album 00" + (1 + columns)]);

        // Tab leaves the grid, Shift+Tab comes back to the same tile.
        const last = tile(page, "Album 00" + (1 + columns));
        keyClick(Qt.Key_Tab);
        verify(!tiles(page).some(function(t) { return t.activeFocus; }));
        keyClick(Qt.Key_Backtab, Qt.ShiftModifier);
        verify(last.activeFocus);
        keyClick(Qt.Key_Backtab, Qt.ShiftModifier);
        verify(!tiles(page).some(function(t) { return t.activeFocus; }));
    }

    function names(page) {
        return tiles(page).map(function(t) { return t.name; });
    }

    function test_albumsOfOthers_data() {
        return [{ tag: "v2" }, { tag: "v3" }, { tag: "v4" }];
    }

    // Each album once, also one shared with me.
    function test_albumsOfOthers(data) {
        const url = server.replace("v4", data.tag);
        store("key", url);
        change("theirs=1");

        const page = openPage({ cfg_contentSource: "album", cfg_serverUrl: url, cfg_keyRevision: 1 });
        tryVerify(function() { return picker(page)._isReady; });
        compare(names(page), ["second", "shared", "theirs"]);
    }

    // Up to v2 the list takes two requests; without one it is not complete.
    function test_sharedListFails() {
        const url = server.replace("v4", "v2");
        store("key", url);
        change("fail=503&only=shared%3Dtrue");

        const page = openPage({ cfg_contentSource: "album", cfg_serverUrl: url, cfg_keyRevision: 1 });
        tryVerify(function() { return errors(page, "has a problem") === 1; });
        compare(picker(page)._rows, []);
    }

    // Sorted as the system's language sorts; choosing moves nothing.
    function test_sortedByName() {
        const page = connected("album");
        picker(page).fetch = function(url, callback) {
            callback(null, ["Rome", "öl", "berlin", "Zoo"].map(function(name) {
                return { id: name, albumName: name };
            }));
        };
        page.cfg_keyRevision = 2;
        tryCompare(grid(page), "count", 4);
        // Whatever language the tests run in
        const sorted = ["Rome", "öl", "berlin", "Zoo"].sort(function(a, b) { return a.localeCompare(b); });
        compare(names(page), sorted);

        tile(page, "Rome").clicked();
        compare(names(page), sorted);
    }

    function labels(item) {
        return findAll(item, function(i) { return i instanceof QQC2.Label && i.visible; });
    }

    // Empty space between the last line of a tile and its padding, in lines.
    function spareLines(item) {
        const last = labels(item).pop();
        const bottom = last.mapToItem(item, 0, last.height).y;
        // Not bottomPadding: that takes up what a short name leaves.
        return (item.height - item.padding - bottom) / last.height * last.lineCount;
    }

    // A person has no count: no line is kept free for it.
    function test_peopleWithoutSpareLine() {
        const page = connected("people");
        const view = grid(page);
        tryVerify(function() { return spareLines(tiles(page)[0]) < 0.5; });
        compare(labels(tiles(page)[0]).length, 1);
        const low = view.cellHeight;

        // A long name gets its second line.
        picker(page)._rows = [{ entryId: "a", entryName: "Maximilian Alexander von und zu Hohenstein",
                                count: -1, pictureId: "" }];
        tryVerify(function() { return view.cellHeight > low; });
        tryVerify(function() { return spareLines(tiles(page)[0]) > -0.1; });
        compare(labels(tiles(page)[0])[0].lineCount, 2);
    }

    // A click on a tile of the half row leaves the grid where it is.
    function test_clickDoesNotScrollGrid() {
        change("albums=20");
        const page = connected("album");
        const view = grid(page);
        // Third row: half in the grid
        const item = tile(page, "Album " + String(view.columns).padStart(3, "0"));
        const top = item.mapToItem(view, 0, 0).y;
        verify(top < view.height && top + item.height > view.height, top + " " + view.height);
        waitForRendering(page);

        mouseClick(item, item.width / 2, (view.height - top) / 2);
        wait(400);
        verify(item.isChosen);
        compare(view.contentY, view.originY);
    }

    // Whose name was removed in Immich is still there: a normal tile, with the stored name.
    function test_personWithoutName() {
        const stored = { cfg_personId: "p0,p9", cfg_personName: ["Oma", "Opa"] };
        const page = connected("people", stored);
        tryVerify(function() { return grid(page).count === 6; });

        // Also those further down, which have no tile yet
        compare(picker(page)._all.map(function(e) { return e.entryName; }),
                ["Opa", "Oma", "Person 1", "Person 2", "Person 3", "Person 4"]);
        compare(tile(page, "Opa").subtitle, "No longer there");
        const item = tile(page, "Oma");
        compare(item.subtitle, "");
        compare(item.iconName, "user-identity");
        verify(item.isChosen);
        tryVerify(function() { return item._uri.startsWith("data:image/"); });
        compare(page.cfg_personName, stored.cfg_personName);
    }

    // A name is never read as markup, wherever it stands.
    function test_namesArePlainText() {
        const name = "<h1>Rome</h1> & <img src='x'>";
        const page = connected("album", { cfg_albumId: "a", cfg_albumName: [name] });
        picker(page)._rows = [{ entryId: "a", entryName: name, count: 1, pictureId: "" }];
        const item = tiles(page)[0];

        const shown = labels(picker(page)).concat(labels(item)).filter(function(l) {
            // A tile's name has an unseen space after "&".
            return l.text.replace(/\u200b/g, "") === name;
        });
        compare(shown.length, 2);
        shown.forEach(function(label) { compare(label.textFormat, Text.PlainText); });
        compare(item.tip.contentItem.text, name);
        compare(item.tip.contentItem.textFormat, Text.PlainText);
    }

    // "&" in a name is a letter like any other: no Alt shortcut, shown as written.
    function test_ampersandInName() {
        const page = connected("album");
        picker(page)._rows = ["Oma & Opa", "R&B"].map(function(name, row) {
            return { entryId: "id" + row, entryName: name, count: -1, pictureId: "" };
        });
        const item = tile(page, "R&B");
        compare(item.Accessible.name, "R&B");
        waitForRendering(page);

        keyClick(Qt.Key_B, Qt.AltModifier);
        keyClick(Qt.Key_Space, Qt.AltModifier);
        wait(100);
        verify(!item.isChosen);
        verify(!tile(page, "Oma & Opa").isChosen);

        // What is seen, without what cannot be seen
        const seen = labels(item).map(function(l) { return l.text.replace(/\u200b/g, ""); });
        compare(seen, ["R&B"]);
    }

    // Name and count stand right under the picture, also where the tile has room for two lines.
    function test_nameUnderPicture() {
        const page = connected("album");
        picker(page)._rows = [{ entryId: "a", entryName: "Sea", count: 1, pictureId: "" }];
        tryVerify(function() { return tiles(page).length === 1; });
        const item = tiles(page)[0];
        const picture = findAll(item, function(i) { return i.objectName === "cover"; })[0];
        const name = labels(item)[0];

        tryVerify(function() {
            const gap = name.mapToItem(item, 0, 0).y - picture.mapToItem(item, 0, picture.height).y;
            return gap >= 0 && gap <= 10;
        });
    }

    // A name whose letters come from another, higher font stays inside its tile.
    function test_higherFontFits() {
        const page = connected("album");
        const name = "สมชาย ใจดี สมหญิง รักไทย กรุงเทพ มหานคร";
        picker(page)._rows = [{ entryId: "a", entryName: name, count: 24, pictureId: "" }];
        tryVerify(function() { return tiles(page).length === 1; });
        const item = tiles(page)[0];

        tryVerify(function() {
            const last = labels(item).pop();
            return last.mapToItem(item, 0, last.height).y <= item.height - item.padding;
        });
    }

    function test_loadFails_data() {
        return [
            { tag: "no key", key: "", isLocked: false, says: "Connect to your photo server" },
            { tag: "locked", key: "key", isLocked: true, says: "wallet with the API key is locked" },
            { tag: "wrong key", key: "typo", isLocked: false, says: "does not accept the API key" },
        ];
    }

    function errors(page, text) {
        return findAll(page, function(i) {
            return i instanceof QQC2.Label && i.visible && i.text.includes(text);
        }).length;
    }

    function test_loadFails(data) {
        if (data.key !== "") {
            store(data.key);
        }
        DBus.SessionBus.isLocked = data.isLocked;

        const page = openPage({ cfg_contentSource: "album", cfg_serverUrl: server, cfg_keyRevision: 1 });
        tryVerify(function() { return errors(page, data.says) === 1; });
        verify(says(page, "Try again"));
    }

    // Each list has its own error, and "Try again" loads it anew.
    function test_retry() {
        store("key");
        change("fail=503&only=albums&once=1");
        const page = openPage({ cfg_contentSource: "album", cfg_serverUrl: server, cfg_keyRevision: 1 });
        tryVerify(function() { return errors(page, "has a problem") === 1; });

        page.cfg_contentSource = "people";
        tryVerify(function() { return picker(page)._isReady; });
        compare(errors(page, "has a problem"), 0);

        page.cfg_contentSource = "album";
        compare(errors(page, "has a problem"), 1);
        findAll(page, function(i) { return i.visible && i.text === "Try again"; })[0].clicked();
        tryVerify(function() { return picker(page)._isReady; });
        compare(errors(page, "has a problem"), 0);
    }

    // Answers that come too late are dropped.
    function test_lateAnswer() {
        const page = openPage({ cfg_contentSource: "album" });
        const list = picker(page);
        const answers = [];
        list.fetch = function(url, callback) { answers.push(callback); };
        page.cfg_serverUrl = server;
        page.cfg_keyRevision = 1;
        tryCompare(answers, "length", 1);
        page.cfg_serverUrl = server + "0";
        tryCompare(answers, "length", 2);

        answers[0](null, [{ id: "old", albumName: "old" }]);
        verify(!list._isReady);
        answers[1](null, [{ id: "new", albumName: "new" }]);
        answers[0]({ kind: Errors.ErrorKind.SERVER }, null);
        verify(list._isReady);
        compare(grid(page).count, 1);
    }

    function test_closedWhileLoading() {
        store("key");
        change("albums=20");
        const page = openPage({ cfg_contentSource: "album", cfg_serverUrl: server, cfg_keyRevision: 1 });
        tryVerify(function() { return picker(page)._isReady; });
        failOnWarning(/TypeError|ReferenceError/);
        page.destroy();
        wait(300);
    }

    // Whether all of the tile is in the part of the page that shows.
    function isInView(page, item) {
        const top = item.mapToItem(page.flickable, 0, 0).y;
        return top >= -1 && top + item.height <= page.flickable.height + 1;
    }

    function focused(page) {
        return tiles(page).find(function(t) { return t.activeFocus; });
    }

    // The page scrolls along with the arrow keys.
    function test_focusStaysInView() {
        change("albums=20");
        const page = connected("album");
        page.height = 400;
        const columns = grid(page).columns;

        tiles(page)[0].forceActiveFocus(Qt.TabFocusReason);
        tryVerify(function() { return isInView(page, focused(page)); });
        verify(page.flickable.contentY > 0);

        for (let row = 1; row < 5; row++) {
            keyClick(Qt.Key_Down);
            tryVerify(function() {
                return focused(page).name === "Album " + String(row * columns).padStart(3, "0")
                       && isInView(page, focused(page));
            });
        }

        // Scrolled away with the wheel, a key brings it back.
        page.flickable.contentY = 0;
        keyClick(Qt.Key_Up);
        tryVerify(function() { return isInView(page, focused(page)); });
    }

    // A click must reach its tile: the page does not move under the pointer.
    function test_clickDoesNotScroll() {
        const page = connected("album");
        const item = tiles(page)[0];
        page.height = item.mapToItem(page.flickable.contentItem, 0, item.height / 2).y;
        waitForRendering(page);

        mouseClick(item, item.width / 2, item.height / 4);
        wait(50);
        compare(page.cfg_albumId, "second");
        compare(page.flickable.contentY, 0);
    }
}
