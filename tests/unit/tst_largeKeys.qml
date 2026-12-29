import QtQuick
import QtTest

// The keys of the large view.
LargeCase {
    id: test
    name: "LargeKeys"

    function test_browseKeys() {
        const s = connected();
        openLarge(s);
        keyClick(Qt.Key_Right);
        tryCompare(s.view, "shownId", "favorite-0001");
        keyClick(Qt.Key_Left);
        tryCompare(s.view, "shownId", "favorite-0000");
        keyClick(Qt.Key_Space);
        compare(s.view.paused, true);
        keyClick(Qt.Key_Space);
        compare(s.view.paused, false);
        keyClick(Qt.Key_Escape);
        compare(s.closes.count, 1);
    }

    function test_heartAndHideKeys() {
        const s = connected();
        const large = openLarge(s);
        tryVerify(function() { return s.actions.isFavorite; });
        keyClick(Qt.Key_H);
        compare(s.actions.isFavorite, false);

        keyClick(Qt.Key_Delete);
        compare(s.settings.hiddenPhotos.length, 1);
        tryCompare(s.view, "shownId", "favorite-0001");
        const undo = findChild(large, "noticeButton");
        verify(undo.visible);
        compare(undo.text, "Undo");
        mouseClick(undo);
        tryCompare(s.view, "shownId", "favorite-0000");
        compare(s.settings.hiddenPhotos.length, 0);
        compare(s.closes.count, 0);
    }

    // TestCase cannot hold a key down: the button gets the repeats as Keys would hand them on.
    function test_heldEnterHidesOne() {
        const s = listed(["one", "two", "three", "four"]);
        const hide = findChild(openLarge(s), "hide");
        hide.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        for (let i = 0; i < 2; i++) {
            // Each repeat meets the next photo.
            wait(300);
            hide.pressByKey({ isAutoRepeat: true });
        }
        compare(s.settings.hiddenPhotos, ["one"]);
    }

    // With Ctrl they belong to others, e.g. a shortcut of the desktop.
    function test_modifiedKeys() {
        const s = listed(["one", "two"]);
        openLarge(s);
        keyClick(Qt.Key_Right, Qt.ControlModifier);
        keyClick(Qt.Key_Delete, Qt.ControlModifier);
        wait(100);
        compare(s.view.shownId, "one");
        compare(s.settings.hiddenPhotos.length, 0);
    }

    function test_tabThroughButtons() {
        const s = listed(["one", "two", "three"]);
        const large = openLarge(s);
        const reached = [];
        for (let i = 0; i < 12; i++) {
            keyClick(Qt.Key_Tab);
            const item = large.Window.window.activeFocusItem;
            reached.push(item.objectName || item.Accessible.name);
            verify(item.Accessible.name !== "");
        }
        for (const name of ["back", "pause", "next", "favorite", "hide", "close", "Photo 1 of 3", "Photo 3 of 3"]) {
            verify(reached.includes(name), name + " not in " + reached.join());
        }
        verify(!reached.includes("large"));
        // The buttons come before the strip.
        compare(reached[0], "back");
    }

    function test_keysOnButtons() {
        const s = listed(["one", "two", "three"]);
        const large = openLarge(s);
        findChild(large, "next").forceActiveFocus(Qt.TabFocusReason);
        // Space presses the button; it does not pause.
        keyClick(Qt.Key_Space);
        tryCompare(s.view, "shownId", "two");
        keyClick(Qt.Key_Return);
        tryCompare(s.view, "shownId", "three");
        compare(s.view.paused, false);

        findChild(large, "close").forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        // Kante presses an own button with a short animation.
        tryCompare(s.closes, "count", 1);
    }
}
