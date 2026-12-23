import QtQuick
import QtTest
import "../../contents/ui"
import "../../contents/ui/ErrorKinds.js" as Errors

// The connection breaks and comes back under the real list, view and message.
FeedCase {
    id: test
    name: "Recovery"
    when: windowShown
    width: 200
    height: 150
    visible: true

    function i18n(text) {
        return text;
    }

    Component { id: feeds; PhotoFeed {} }
    Component { id: slideshows; SlideshowView { anchors.fill: parent; intervalSeconds: 3600 } }
    Component { id: dailies; DailyPhotoView { anchors.fill: parent; widgetId: "recovery"; sourceId: feed.chosenSource } }

    // As main.qml puts them together.
    Component {
        id: messages
        MessageView {
            required property var feed
            required property var photos
            anchors.fill: parent
            problem: feed.error !== Errors.ErrorKind.NONE ? feed.error : feed.photoError
            hasPhoto: photos.shownId !== ""
        }
    }

    // The note in the corner.
    function note(message) {
        for (const child of message.children) {
            if (child.color === message.noteBackground) {
                return child;
            }
        }
        return null;
    }

    function start(changes) {
        const feed = createTemporaryObject(feeds, test,
            Object.assign({ serverUrl: server, apiKey: "key", kind: "album", ids: ["shared"] }, changes));
        const view = createTemporaryObject(slideshows, test, { feed: feed });
        const message = createTemporaryObject(messages, test, { feed: feed, photos: view });
        tryVerify(function() { return view.shownId !== ""; });
        return { feed: feed, view: view, note: note(message) };
    }

    // The next turn of the slideshow falls into an outage, which ends right after.
    function missTurn(s) {
        change("fail=drop");
        s.view.advance();
        tryCompare(s.feed, "photoError", Errors.ErrorKind.UNREACHABLE);
        verify(s.note.visible);
        change("");
    }

    function test_listIsBack_data() {
        return [
            { tag: "album", changes: {} },
            // In random photos the refresh waits for the end of the list.
            { tag: "random", changes: { kind: "random", ids: [] } }
        ];
    }

    function test_listIsBack(data) {
        const s = start(data.changes);
        const before = s.view.shownId;
        missTurn(s);
        s.feed.refresh();

        tryVerify(function() { return s.view.shownId !== before; });
        compare(s.feed.photoError, Errors.ErrorKind.NONE);
        // In random photos the list can have failed, too: the photo that came back makes it ask
        // at once, and the note stays until the answer is there.
        tryVerify(function() { return !s.note.visible; });
    }

    function test_onlyShownPhotoLeft() {
        const s = start({});
        const shown = s.view.shownId;
        missTurn(s);
        change("archived=" + (shown === "own" ? "daughters" : "own"));
        s.feed.refresh();

        tryVerify(function() { return s.feed.photos.length === 1; });
        tryVerify(function() { return !s.note.visible; });
        compare(s.view.shownId, shown);
    }

    function test_photoIsBack() {
        const s = start({});
        change("fail=drop&only=shared");
        s.feed.refresh();
        tryCompare(s.feed, "error", Errors.ErrorKind.UNREACHABLE);
        change("");
        s.view.advance();

        // Well before the next try of the list is due.
        tryCompare(s.feed, "error", Errors.ErrorKind.NONE, 2000);
        verify(!s.note.visible);
    }

    function listRequests() {
        return requests().filter(function(path) { return path.includes("/search/"); }).length;
    }

    // A server that fails on the list is not asked again with every photo.
    function test_listErrorKeepsItsPace() {
        const s = start({});
        change("fail=500&only=metadata");
        s.feed.refresh();
        tryCompare(s.feed, "error", Errors.ErrorKind.SERVER);
        const asked = listRequests();
        const before = s.view.shownId;
        s.view.advance();
        tryVerify(function() { return s.view.shownId !== before; });
        wait(200);
        compare(listRequests(), asked);
    }

    // The slideshow shows the next photo, and whatever list request that starts has ended.
    function turn(s) {
        const before = s.view.shownId;
        s.view.advance();
        tryVerify(function() { return s.view.shownId !== before; });
        wait(100);
        tryCompare(s.feed, "loading", false);
    }

    function test_listTriedEarlyOnce_data() {
        return [{ tag: "drop" }, { tag: "late" }];
    }

    // Photos keep loading while the list does not: its waits still grow.
    function test_listTriedEarlyOnce(data) {
        const s = start({});
        const outage = "fail=" + data.tag + "&only=metadata";
        // Shorter than the late answer of the server.
        s.feed.patience = 100;
        change(outage);
        s.feed.refresh();
        tryCompare(s.feed, "error", Errors.ErrorKind.UNREACHABLE);
        const first = pause(s.feed);
        let asked = listRequests();

        for (let i = 0; i < 6; i++) {
            turn(s);
        }
        compare(listRequests(), asked + 1);
        compare(pause(s.feed), 2 * first);

        // Once the list has loaded, the next outage gets its early try again.
        change("");
        retryNow(s.feed);
        tryCompare(s.feed, "error", Errors.ErrorKind.NONE);
        change(outage);
        s.feed.refresh();
        tryCompare(s.feed, "error", Errors.ErrorKind.UNREACHABLE);
        asked = listRequests();
        turn(s);
        compare(listRequests(), asked + 1);
    }

    // First the list alone is cut off, then everything: the return of a photo is news again.
    function test_secondOutageTriesEarly() {
        // More than two photos: the turn after a missed one must not be the one on screen.
        const s = start({ kind: "favorites", ids: [] });
        change("fail=drop&only=metadata");
        s.feed.refresh();
        tryCompare(s.feed, "error", Errors.ErrorKind.UNREACHABLE);
        turn(s);

        missTurn(s);
        s.view.advance();
        // Well before the next try of the list is due.
        tryCompare(s.feed, "error", Errors.ErrorKind.NONE, 2000);
        verify(!s.note.visible);
    }

    function test_photoOfTheDay() {
        const feed = createTemporaryObject(feeds, test,
            { serverUrl: server, apiKey: "key", kind: "album", ids: ["shared"], keepsPlace: false });
        change("fail=drop&only=thumbnail");
        const view = createTemporaryObject(dailies, test, { feed: feed });
        tryCompare(feed, "photoError", Errors.ErrorKind.UNREACHABLE);
        change("");
        feed.refresh();

        // The view itself looks only once a minute.
        tryVerify(function() { return view.shownId !== ""; });
    }
}
