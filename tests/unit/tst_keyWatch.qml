import QtQuick
import QtTest

// The keyboard at the buttons: the photo stays, and what is on screen is told.
LargeCase {
    id: test
    name: "KeyWatch"

    function told(view) {
        return createTemporaryObject(spies, test, { target: findChild(view, "keyWatch"), signalName: "told" });
    }

    function test_holdsAtButtons_data() {
        return [{ tag: "widget", isLarge: false }, { tag: "large", isLarge: true }];
    }

    function test_holdsAtButtons(data) {
        const s = connected();
        const view = data.isLarge ? openLarge(s) : controlsFor(s);
        verify(!s.actions.isKeyed);
        findChild(view, "favorite").forceActiveFocus(Qt.TabFocusReason);
        verify(s.actions.isKeyed);

        findChild(view, data.isLarge ? "largePhoto" : "photo").forceActiveFocus();
        verify(!s.actions.isKeyed);
    }

    // A turn came due meanwhile: "View large" must open on the photo it was pressed for.
    function test_dueTurnDropped() {
        const s = connected();
        const controls = controlsFor(s);
        s.view.isResting = Qt.binding(function() { return s.actions.isKeyed; });
        findChild(controls, "large").forceActiveFocus(Qt.TabFocusReason);
        const seen = s.view.shownId;
        s.view.intervalSeconds = 1;
        tryVerify(function() { return s.view._isDue; });
        s.view.intervalSeconds = 3600;

        // On to the next button: held without a gap.
        s.actions.keysHere();
        compare(s.view._askedId, seen);

        findChild(controls, "photo").forceActiveFocus();
        wait(300);
        compare(s.view.shownId, seen);
    }

    // The focus stays where somebody left it.
    function test_notForGood() {
        const s = connected();
        const controls = controlsFor(s);
        s.actions.keyTime = 100;
        const next = findChild(controls, "next");
        next.forceActiveFocus(Qt.TabFocusReason);
        tryCompare(s.actions, "isKeyed", false);
        keyClick(Qt.Key_Return);
        verify(s.actions.isKeyed);
    }

    function test_tellsNextPhoto() {
        const s = connected();
        const controls = controlsFor(s);
        tryVerify(function() { return s.actions.info !== null; });
        const spy = told(controls);
        findChild(controls, "next").forceActiveFocus(Qt.TabFocusReason);
        const before = findChild(controls, "photo").Accessible.name;
        tryCompare(spy, "count", 1);
        compare(spy.signalArguments[0][0], before);

        keyClick(Qt.Key_Return);
        // Said although these photos share a caption.
        tryCompare(spy, "count", 2);
    }

    // A slideshow merely left with the focus on the photo does not talk.
    function test_quietByItself() {
        const s = connected();
        const large = openLarge(s);
        tryVerify(function() { return findChild(large, "largePhoto").Accessible.name !== "Photo"; });
        const spy = told(large);
        const first = s.view.shownId;
        s.view.advance();
        tryVerify(function() { return s.view.shownId !== first; });
        wait(200);
        compare(spy.count, 0);
        keyClick(Qt.Key_Right);
        tryCompare(spy, "count", 1);
    }

    function test_largeFocusHasName() {
        const large = openLarge(connected());
        compare(large.Window.activeFocusItem.objectName, "largePhoto");
    }
}
