import QtQuick
import QtTest
import "../../contents/ui/ErrorKinds.js" as Errors

// One state with the widget: its photo, and what it says when there is none.
LargeCase {
    id: test
    name: "LargeMessages"

    function test_sameViewNoSecondLoad() {
        const s = listed(["one", "two"]);
        const large = openLarge(s);
        const picture = findChild(large, "largePhoto");
        compare(picture.source.toString(), s.view.shownSource.toString());
        compare(picture.fillMode, Image.PreserveAspectFit);
        compare(s.feed.asked.length, 1);

        keyClick(Qt.Key_Right);
        tryCompare(s.view, "shownId", "two");
        compare(picture.source.toString(), s.view.shownSource.toString());
        compare(s.feed.asked.length, 2);
    }

    function test_slideshowGoesOn() {
        const s = listed(["one", "two"]);
        s.view.intervalSeconds = 1;
        openLarge(s);
        compare(s.view.paused, false);
        tryCompare(s.view, "shownId", "two", 3000);
    }

    function test_photoOfTheDay() {
        const s = listed(["one", "two"], dailies);
        const large = openLarge(s);
        const id = s.view.shownId;
        verify(!findChild(large, "strip").visible);
        verify(!findChild(large, "next").visible);
        verify(findChild(large, "favorite").visible);
        keyClick(Qt.Key_Right);
        keyClick(Qt.Key_Space);
        wait(100);
        compare(s.view.shownId, id);
        compare(s.feed.askedSmall.length, 0);
    }

    // Why there is no photo is said, not shown by closing or by a black screen.
    function test_hideLastSays() {
        const s = listed(["one"]);
        const large = openLarge(s);
        const note = findChild(large, "notice");
        const message = findChild(large, "message");
        note.duration = 300;
        keyClick(Qt.Key_Delete);
        s.state.error = Errors.ErrorKind.ALL_HIDDEN;
        // "Undo" first.
        verify(!message.visible);
        tryCompare(message, "visible", true);
        verify(message.covers);

        mouseClick(findChild(large, "button"));
        tryCompare(s.view, "shownId", "one");
        compare(s.closes.count, 0);
    }

    // The server goes away, then the photo: the message of the widget, not a black screen.
    function test_outageWithoutPhoto() {
        const s = listed(["one", "two", "three"]);
        const large = openLarge(s);
        s.feed.server = "http://127.0.0.1:9";
        keyClick(Qt.Key_Delete);
        tryCompare(s.feed, "photoError", Errors.ErrorKind.UNREACHABLE);
        findChild(large, "notice").visible = false;

        const heading = findChild(large, "heading");
        tryCompare(heading, "visible", true);
        // It stays, and so does the way out.
        large.idleTime = 100;
        large.wake();
        wait(500);
        verify(large.isAwake);
        tryCompare(findChild(large, "closer"), "opacity", 1);

        mouseClick(findChild(large, "button"));
        compare(s.state.retries, 1);
    }

    // The photo stays when only the next one does not come: the note of the widget.
    function test_outageKeepsPhoto() {
        const s = listed(["one", "two"]);
        const large = openLarge(s);
        s.feed.server = "http://127.0.0.1:9";
        keyClick(Qt.Key_Right);
        tryCompare(s.feed, "photoError", Errors.ErrorKind.UNREACHABLE);
        const note = findChild(large, "cornerNote");
        verify(note.visible);
        compare(s.view.shownId, "one");

        // The rest leaves, the way out stays beside the note and takes a click.
        doze(large);
        verify(note.visible);
        tryCompare(findChild(large, "closer"), "opacity", 1);
        mouseClick(findChild(large, "close"));
        compare(s.closes.count, 1);
    }

    function test_messageOpensSettings() {
        const s = listed(["one"]);
        const large = openLarge(s);
        const asked = createTemporaryObject(spies, test, { target: s.actions, signalName: "settingsRequested" });
        s.state.error = Errors.ErrorKind.KEY;
        const message = findChild(large, "message");
        verify(message.covers);
        // As on the widget, the buttons of the photo make way.
        verify(!findChild(large, "favorite").visible);

        mouseClick(findChild(large, "button"));
        compare(asked.count, 1);
        compare(s.closes.count, 1);
    }
}
