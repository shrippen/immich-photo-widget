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

    // The view as the widget has it: held while the keyboard is at a button.
    function held(s) {
        s.view.isResting = Qt.binding(function() { return s.actions.isKeyed; });
    }

    function letTurnComeDue(s) {
        s.view.intervalSeconds = 1;
        tryVerify(function() { return s.view._isDue; });
        s.view.intervalSeconds = 3600;
    }

    // A turn came due meanwhile: "View large" must open on the photo it was pressed for.
    function test_dueTurnDropped() {
        const s = connected();
        const controls = controlsFor(s);
        held(s);
        findChild(controls, "large").forceActiveFocus(Qt.TabFocusReason);
        const seen = s.view.shownId;
        letTurnComeDue(s);

        // On to the next button: held without a gap.
        s.actions.keysHere();
        compare(s.view._askedId, seen);

        // The large window takes the focus.
        keyClick(Qt.Key_Return);
        findChild(controls, "photo").forceActiveFocus();
        wait(300);
        compare(s.view.shownId, seen);
    }

    // Else windows that come and go could put off every turn of a slow slideshow.
    function test_dueTurnMadeUp() {
        const s = connected();
        const controls = controlsFor(s);
        held(s);
        findChild(controls, "next").forceActiveFocus(Qt.TabFocusReason);
        const seen = s.view.shownId;
        letTurnComeDue(s);
        findChild(controls, "photo").forceActiveFocus();
        tryVerify(function() { return s.view.shownId !== seen; });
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

    // "Resume" says that the photos go on, although the focus stays at its button. With the next
    // button somebody looks for something else: held again.
    function test_resumeGoesOn() {
        const s = connected();
        const controls = controlsFor(s);
        held(s);
        findChild(controls, "pause").forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Space);
        verify(s.actions.paused);
        verify(s.actions.isKeyed);

        keyClick(Qt.Key_Space);
        verify(!s.actions.paused);
        verify(!s.actions.isKeyed);
        const seen = s.view.shownId;
        s.view.intervalSeconds = 1;
        tryVerify(function() { return s.view.shownId !== seen; });
        findChild(controls, "favorite").forceActiveFocus(Qt.TabFocusReason);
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

    function test_turns_data() {
        return [{ tag: "widget", isLarge: false, told: 0 }, { tag: "large", isLarge: true, told: 1 }];
    }

    // With the focus on the photo the widget does not talk by itself. The large view does: H and Del
    // mean the photo there.
    function test_turns(data) {
        const s = connected();
        const view = data.isLarge ? openLarge(s) : controlsFor(s);
        const photo = findChild(view, data.isLarge ? "largePhoto" : "photo");
        tryVerify(function() { return photo.Accessible.name !== "Photo"; });
        photo.forceActiveFocus();
        wait(50);
        const spy = told(view);
        const first = s.view.shownId;
        s.view.advance();
        tryVerify(function() { return s.view.shownId !== first; });
        wait(200);
        compare(spy.count, data.told);
    }

    // "Close" lies apart from the other buttons; H and Del work from there, too.
    function test_holdsAtClose() {
        const s = connected();
        const large = openLarge(s);
        findChild(large, "close").forceActiveFocus(Qt.TabFocusReason);
        verify(s.actions.isKeyed);
    }

    // "Undo" goes when it was pressed and keeps the focus: nobody is at a button any more.
    function test_goneButton() {
        const s = connected();
        const large = openLarge(s);
        s.actions.hide();
        const undo = findChild(large, "noticeButton");
        tryVerify(function() { return undo.visible; });
        undo.forceActiveFocus(Qt.TabFocusReason);
        verify(s.actions.isKeyed);
        keyClick(Qt.Key_Space);
        tryVerify(function() { return !undo.visible; });
        tryVerify(function() { return !s.actions.isKeyed; }, 1000);
        keyClick(Qt.Key_Right);
        verify(!s.actions.isKeyed);
    }

    // Without a caption it is at least told that there is another photo.
    function test_turnWithoutCaption() {
        const s = connected();
        const large = openLarge(s);
        s.settings.showDateAndPlace = false;
        s.settings.showPeople = false;
        findChild(large, "largePhoto").forceActiveFocus();
        tryCompare(findChild(large, "largePhoto").Accessible, "name", "Photo");
        wait(50);
        const spy = told(large);
        s.view.advance();
        tryCompare(spy, "count", 1);
        compare(spy.signalArguments[0][0], "Photo");
    }

    // Other keys go on meanwhile, e.g. the arrows.
    function test_largeKeysHold() {
        const s = connected();
        const large = openLarge(s);
        s.actions.keyTime = 400;
        findChild(large, "favorite").forceActiveFocus(Qt.TabFocusReason);
        for (let i = 0; i < 4; i++) {
            wait(200);
            keyClick(Qt.Key_Right);
        }
        verify(s.actions.isKeyed);
    }

    function test_largeFocusHasName() {
        const large = openLarge(connected());
        compare(large.Window.activeFocusItem.objectName, "largePhoto");
    }
}
