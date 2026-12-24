import QtQuick
import QtTest
import org.kde.plasma.workspace.dbus as DBus
import "../../contents/ui/PhotoSource.js" as Source

// The tiles and the word of "Themes", on the page "Photos".
PhotosCase {
    id: test
    name: "ThemePicker"

    function themes(page) {
        return findAll(page, function(i) { return i.objectName === "themePicker"; })[0];
    }

    function theme(page, name) {
        return findChild(themes(page), name);
    }

    function word(page) {
        return findChild(themes(page), "themeWord");
    }

    function open(props) {
        const page = openPage(Object.assign({ cfg_contentSource: "themes" }, props));
        tryVerify(function() { return themes(page).visible; });
        return page;
    }

    function test_onlyForThemes() {
        const page = openPage({ cfg_contentSource: "recent" });
        verify(!themes(page).visible);
    }

    // Several may be chosen, by the pointer and the keys; no server is asked for the tiles.
    function test_choose() {
        const page = open({});
        const before = requests().length;
        mouseClick(theme(page, "snow"));
        theme(page, "beach").forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Space);
        compare(page.cfg_themes, "beach snow");
        verify(theme(page, "beach").isChosen && theme(page, "snow").isChosen);
        keyClick(Qt.Key_Tab);
        verify(theme(page, "snow").activeFocus);
        keyClick(Qt.Key_Return);
        compare(page.cfg_themes, "beach");
        compare(asked(before, /albums|people|search/).length, 0);
    }

    function test_stored() {
        const page = open({ cfg_themes: "food party moon", cfg_themeWord: "Oldtimer" });
        verify(theme(page, "food").isChosen && theme(page, "party").isChosen);
        compare(word(page).text, "Oldtimer");
        // Opening writes nothing.
        compare(page.cfg_themes, "food party moon");
    }

    function test_typed() {
        const page = open({});
        word(page).forceActiveFocus(Qt.TabFocusReason);
        keyClick("o");
        keyClick("x");
        compare(page.cfg_themeWord, "ox");
    }

    function test_englishHint_data() {
        return [
            { tag: "de_DE", hint: true },
            { tag: "ja_JP", hint: true },
            { tag: "en_US", hint: false },
            { tag: "C", hint: false }
        ];
    }

    // Under the field, and told with it, only where the surface is not English.
    function test_englishHint(data) {
        const page = open({});
        themes(page).locale = data.tag;
        const says = "Not the right photos? Try the English word.";
        compare(findChild(themes(page), "englishHint").visible, data.hint);
        compare(word(page).Accessible.description, data.hint ? says : "");
    }

    // Every theme has a name and an icon of its own.
    function test_looks() {
        const page = open({});
        const names = new Set();
        const icons = new Set();
        const all = "beach snow mountains flowers animals food party".split(" ");
        for (const name of all) {
            names.add(theme(page, name).name);
            icons.add(theme(page, name).iconName);
        }
        compare(names.size, all.length);
        compare(icons.size, all.length);
    }
}
