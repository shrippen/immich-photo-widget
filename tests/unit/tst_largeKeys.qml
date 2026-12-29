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

    function test_pauseMark_data() {
        return [{ tag: "widget", isLarge: false }, { tag: "large", isLarge: true }];
    }

    // Seen without pointing at the photo (QA round 2, Q2-10).
    function test_pauseMark(data) {
        const s = connected();
        const view = data.isLarge ? openLarge(s) : controlsFor(s);
        const mark = findChild(view, "pauseMark");
        verify(!mark.visible);
        s.actions.togglePause();
        verify(mark.visible);
        compare(mark.opacity, 1);

        // "Undo" lies there for a moment.
        s.actions.hide();
        tryVerify(function() { return findChild(view, "noticeButton").visible; });
        compare(mark.opacity, data.isLarge ? 1 : 0);
        s.actions.togglePause();
        verify(!mark.visible);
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

    // TestCase cannot hold a key down: tests/test_held_keys.py does, where PySide6 is there.
    function test_heldKeysAreRepeats() {
        const hide = findChild(openLarge(listed(["one", "two"])), "hide");
        for (const key of [Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter]) {
            verify(hide.isRepeat({ key: key, isAutoRepeat: true }), key);
            verify(!hide.isRepeat({ key: key, isAutoRepeat: false }), key);
        }
        verify(!hide.isRepeat({ key: Qt.Key_Right, isAutoRepeat: true }));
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
