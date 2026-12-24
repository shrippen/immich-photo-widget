import QtQuick
import QtTest
import "../../contents/ui"

// The window of the large view, and what leaves it while nothing moves.
LargeCase {
    id: test
    name: "LargeWindow"

    Component { id: windows; LargeWindow {} }

    function test_fades() {
        const s = listed(["one", "two", "three"]);
        const large = openLarge(s);
        const chrome = findChild(large, "chrome");
        const sleeper = findChild(large, "sleeper");
        verify(large.isAwake);
        compare(large.idleTime, 3000);
        doze(large);
        verify(sleeper.visible);
        compare(sleeper.cursorShape, Qt.BlankCursor);

        mouseMove(large, 100, 100);
        verify(large.isAwake);
        tryCompare(chrome, "opacity", 1);
        verify(!sleeper.visible);

        doze(large);
        keyClick(Qt.Key_Shift);
        verify(large.isAwake);
    }

    // What nobody sees must not be pressed.
    function test_touchWhileFaded() {
        const s = listed(["one", "two"]);
        const large = openLarge(s);
        doze(large);
        tap(findChild(large, "close"));
        compare(s.closes.count, 0);
        verify(large.isAwake);
        verify(waitForRendering(large));
        tap(findChild(large, "close"));
        compare(s.closes.count, 1);
    }

    function test_keyboardFocusStays() {
        const s = listed(["one", "two"]);
        const large = openLarge(s);
        large.idleTime = 100;
        keyClick(Qt.Key_Tab);
        wait(300);
        verify(large.isAwake);
    }

    function test_window() {
        const s = listed(["one", "two"]);
        const state = createTemporaryObject(states, test, { feed: s.feed });
        const window = createTemporaryObject(windows, test,
                                             { actions: s.actions, feed: s.feed, widgetState: state });
        const content = findChild(window, "content");
        verify(!window.visible);
        compare(content.item, null);
        compare(window.title, "Photo");
        verify(window.flags & Qt.FramelessWindowHint);
        compare(window.transientParent, null);

        window.open(test);
        verify(window.visible);
        compare(window.visibility, Window.FullScreen);
        const large = content.item;
        verify(large !== null);
        // Once per widget: opening again changes nothing.
        window.open(test);
        compare(content.item, large);

        large.closeRequested();
        tryCompare(window, "visible", false);
        tryCompare(content, "item", null);
        compare(s.view.shownId, "one");

        window.open(test);
        verify(content.item !== null);
        window.close();
    }
}
