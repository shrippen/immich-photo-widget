import QtQuick
import QtTest
import "../../contents/ui"

// What opens the large view of a photo.
LargeCase {
    id: test
    name: "LargeOpen"

    Component { id: menus; PhotoMenu {} }

    function test_leftClickOnly() {
        const s = listed(["one", "two"]);
        const controls = controlsFor(s);
        mouseClick(controls, 180, 40, Qt.RightButton);
        mouseClick(controls, 180, 40, Qt.MiddleButton);
        compare(s.opened.count, 0);
        mouseClick(controls, 180, 40);
        compare(s.opened.count, 1);
    }

    function test_buttonsDoNotOpen() {
        const s = listed(["one", "two"]);
        const controls = controlsFor(s);
        mouseMove(controls, 180, 40);
        mouseClick(findChild(controls, "next"));
        tryCompare(s.view, "shownId", "two");
        compare(s.opened.count, 0);
        mouseClick(findChild(controls, "large"));
        compare(s.opened.count, 1);
    }

    // A drag moves the widget or its desktop; it is no click.
    function test_dragDoesNotOpen() {
        const s = listed(["one"]);
        const controls = controlsFor(s);
        mouseDrag(controls, 100, 40, 120, 80);
        compare(s.opened.count, 0);
    }

    function test_firstTouchShowsBar() {
        const s = listed(["one", "two"]);
        const controls = controlsFor(s);
        mouseMove(test, test.width - 1, test.height - 1);
        const bar = findChild(controls, "next").parent.parent;
        tryCompare(bar, "opacity", 0);

        // On an unseen button, too.
        tap(findChild(controls, "next"));
        compare(s.opened.count, 0);
        compare(s.view.shownId, "one");
        verify(bar.isShown);
        tryCompare(bar, "opacity", 1);

        tap(controls);
        compare(s.opened.count, 1);
    }

    // A finger rests for many frames. Qt then makes up a hover at that spot, which must not take
    // the tap away.
    function test_restingFinger() {
        const s = listed(["one", "two"]);
        const controls = controlsFor(s);
        mouseMove(test, test.width - 1, test.height - 1);
        const next = findChild(controls, "next");
        const bar = next.parent.parent;
        tryCompare(bar, "isShown", false);
        verify(waitForRendering(controls));

        const touch = touchEvent(controls);
        touch.press(0, next).commit();
        for (let frame = 0; frame < 3; frame++) {
            verify(waitForRendering(controls));
        }
        touch.release(0, next).commit();
        verify(bar.isShown);
        compare(s.view.shownId, "one");
        compare(s.opened.count, 0);

        // The finger is gone: so is the bar, after its while.
        bar.revealTime = 100;
        bar.reveal();
        tryCompare(bar, "isShown", false);
    }

    function test_restingFingerOnPhoto() {
        const s = listed(["one", "two"]);
        const controls = controlsFor(s);
        mouseMove(test, test.width - 1, test.height - 1);
        const bar = findChild(controls, "next").parent.parent;
        tryCompare(bar, "isShown", false);
        verify(waitForRendering(controls));

        const touch = touchEvent(controls);
        touch.press(0, controls, 180, 60).commit();
        for (let frame = 0; frame < 3; frame++) {
            verify(waitForRendering(controls));
        }
        touch.release(0, controls, 180, 60).commit();
        compare(s.opened.count, 0);
        verify(bar.isShown);
    }

    function test_smallTouchOpensAtOnce() {
        const s = listed(["one"]);
        const controls = controlsFor(s, { width: 100, height: 80, detail: "photo" });
        tap(controls);
        compare(s.opened.count, 1);
    }

    function test_nothingToOpen() {
        const s = listed(["one"]);
        const controls = controlsFor(s);
        controls.covered = true;
        mouseClick(controls, 180, 40);
        compare(s.opened.count, 0);
    }

    function test_menuEntry() {
        const s = listed(["one"]);
        const menu = createTemporaryObject(menus, test, { actions: s.actions });
        const spy = createTemporaryObject(spies, test, { target: s.actions, signalName: "largeRequested" });
        compare(menu.entries[0].text, "View large");
        verify(menu.entries[0].visible);
        menu.entries[0].trigger();
        compare(spy.count, 1);
    }

    // "Large" is the first to go in a narrow widget.
    function test_narrowBar_data() {
        return [{ tag: "all five", room: 208, large: true, favorite: true },
                { tag: "four", room: 207, large: false, favorite: true },
                { tag: "three", room: 160, large: false, favorite: false }];
    }

    function test_narrowBar(data) {
        const s = listed(["one", "two"]);
        const controls = controlsFor(s);
        const bar = findChild(controls, "next").parent.parent;
        bar.room = data.room;
        compare(findChild(controls, "large").visible, data.large);
        compare(findChild(controls, "favorite").visible, data.favorite);
    }
}
