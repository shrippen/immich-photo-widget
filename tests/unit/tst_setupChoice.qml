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
        compare(item(s, "chooseNote").visible, data.note !== "");
        compare(item(s, "next").enabled, data.note === "");
        if (data.note !== "") {
            compare(item(s, "chooseNote").text, data.note);
        }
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
        verify(!item(s, "chooseNote").visible);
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
        card(s, "album").clicked();
        card(s, "themes").clicked();
        tryCompare(pickers(s.view), "length", 1);
        compare(item(s, "chooseNote").text, "Choose at least one album.");
        item(s, "snow").clicked();
        verify(!item(s, "next").enabled);
        s.view._choice = Object.assign({}, s.view._choice, { albumId: "shared", albumName: ["shared"] });
        compare(item(s, "chooseNote").visible, false);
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
        verify(!item(s, "chooseNote").visible);
        next(s);
        compare(s.settings[data.ids], data.id);
        compare(s.settings[data.names], ["Old"]);
    }

    // A stored text without a single id is no choice.
    function test_noId() {
        const s = open({ contentSource: "album", albumId: "," });
        toPhotos(s);
        verify(!item(s, "next").enabled);
        verify(item(s, "chooseNote").visible);
        compare(item(s, "chooseNote").text, "Choose at least one album.");
    }
}
