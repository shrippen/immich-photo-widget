import QtQuick
import QtTest
import "../../contents/ui"
import "../../contents/ui/ErrorKinds.js" as Errors

TestCase {
    id: test
    name: "Slideshow"
    when: windowShown
    width: 200
    height: 150
    visible: true

    readonly property int slowPhoto: 600

    Component { id: feeds; FakeFeed {} }
    Component { id: spies; SignalSpy {} }
    Component { id: views; SlideshowView { anchors.fill: parent; intervalSeconds: 3600 } }

    function start(ids) {
        const feed = createTemporaryObject(feeds, test);
        feed.list(ids);
        const view = createTemporaryObject(views, test, { feed: feed });
        return { feed: feed, view: view };
    }

    // How opaque the photos are together; below 1 the desktop shines through.
    function coverage(view) {
        const images = [];
        function collect(item) {
            if (item.hasOwnProperty("isWhole")) {
                images.push(item);
            }
            for (const child of item.children) {
                collect(child);
            }
        }
        collect(view);
        return images.reduce(function(sum, i) {
            return Math.max(sum, i.status === Image.Ready ? i.opacity : 0);
        }, 0);
    }

    function test_fadeWaitsForPhoto() {
        const s = start(["one", "slow-two"]);
        tryCompare(s.view, "shownId", "one");
        tryVerify(function() { return coverage(s.view) === 1; });

        s.view.advance();
        wait(slowPhoto / 2);
        compare(coverage(s.view), 1);
        compare(s.view.shownId, "one");
        tryCompare(s.view, "shownId", "slow-two");

        // Half way through the fade the desktop must not shine through either.
        wait(slowPhoto / 2);
        compare(coverage(s.view), 1);
    }

    function test_skipsBrokenPhotos() {
        const s = start(["one", "missing-two", "damaged-three", "four"]);
        // "Choose something else" is no advice for one missing photo.
        const spy = createTemporaryObject(spies, test, { target: s.feed, signalName: "photoErrorChanged" });
        tryCompare(s.view, "shownId", "one");
        s.view.advance();
        tryCompare(s.view, "shownId", "four");
        s.view.goBack();
        tryCompare(s.view, "shownId", "one");
        compare(spy.count, 0);
    }

    function test_onlyBrokenPhotosEnd() {
        const s = start(["missing-one", "missing-two"]);
        tryVerify(function() { return s.feed.asked.length === 11; });
        wait(200);
        compare(s.feed.asked.length, 11);
    }

    // Each turn tries as many again.
    function test_nextTurnTriesAgain() {
        const s = start(["missing-one", "missing-two"]);
        tryVerify(function() { return s.feed.asked.length === 11; });
        wait(200);
        s.view.advance();
        tryVerify(function() { return s.feed.asked.length === 22; });
        wait(200);
        compare(s.feed.asked.length, 22);
    }

    // The server went away: ask once, not for every photo.
    function test_offlineWaits() {
        const s = start(["one", "two", "three"]);
        tryCompare(s.view, "shownId", "one");
        tryVerify(function() { return coverage(s.view) === 1; });
        s.feed.server = "http://127.0.0.1:9";
        s.view.advance();
        wait(300);
        compare(s.feed.asked, ["one", "two"]);
        compare(coverage(s.view), 1);
    }

    function test_wrongKeyWaits() {
        const s = start(["one", "two", "three"]);
        tryCompare(s.view, "shownId", "one");
        s.feed.key = "typo";
        s.view.advance();
        wait(300);
        compare(s.feed.asked, ["one", "two"]);
        compare(s.feed.photoError, Errors.ErrorKind.KEY);

        s.feed.key = "key";
        s.view.advance();
        tryCompare(s.view, "shownId", "three");
        compare(s.feed.photoError, Errors.ErrorKind.NONE);
    }

    function test_newListKeepsPlace() {
        const s = start(["one", "two", "three"]);
        tryCompare(s.view, "shownId", "one");
        s.view.advance();
        tryCompare(s.view, "shownId", "two");

        s.feed.list(["zero", "one", "two", "three"]);
        wait(100);
        compare(s.view.shownId, "two");
        s.view.advance();
        tryCompare(s.view, "shownId", "three");
        compare(s.feed.ends, 1);
    }

    function test_newSourceStartsOver() {
        const s = start(["one", "two"]);
        tryCompare(s.view, "shownId", "one");
        s.feed.list([]);
        s.feed.list(["three", "four"]);
        tryCompare(s.view, "shownId", "three");
    }

    function test_backAndForth() {
        const s = start(["one", "two"]);
        tryCompare(s.view, "shownId", "one");
        for (const id of ["two", "one", "two"]) {
            s.view.advance();
            tryCompare(s.view, "shownId", id);
        }
    }

    // A refresh of the newest photos drops the oldest one, which can be the paused one.
    function pausedOnLast(ids) {
        const s = start(ids);
        tryCompare(s.view, "shownId", ids[0]);
        s.view.advance();
        tryCompare(s.view, "shownId", ids[1]);
        s.view.togglePause();
        return s;
    }

    function test_pauseKeepsLostPhoto() {
        const s = pausedOnLast(["one", "two", "three"]);
        s.feed.list(["zero", "one", "three"]);
        wait(200);
        compare(s.view.shownId, "two");
        // Again: the list has lost it for a while already.
        s.feed.list(["new", "zero", "one", "three"]);
        wait(200);
        compare(s.view.shownId, "two");
        // The one that followed it comes next.
        s.view.advance();
        tryCompare(s.view, "shownId", "three");
    }

    function test_pauseLostPhotoBack() {
        const s = pausedOnLast(["one", "two", "three"]);
        s.feed.list(["zero", "one", "three"]);
        s.view.goBack();
        tryCompare(s.view, "shownId", "one");
    }

    function test_pauseLostThenHidden() {
        const s = pausedOnLast(["one", "two", "three"]);
        s.feed.list(["zero", "one", "three"]);
        s.feed.hidden = ["two"];
        s.feed.list(["zero", "one", "three"]);
        tryCompare(s.view, "shownId", "three");
    }

    // An archived or no longer chosen photo must not stay below the message.
    function test_emptyListClears() {
        const s = start(["one", "two"]);
        tryCompare(s.view, "shownId", "one");
        s.feed.list([]);
        compare(s.view.shownId, "");
        compare(coverage(s.view), 0);
    }

    function test_tellsWhenNothingWorks() {
        const s = start(["damaged-one"]);
        tryCompare(s.feed, "photoError", Errors.ErrorKind.SERVER);
        compare(s.view.shownId, "");

        // The message stays while the slideshow tries on.
        const spy = createTemporaryObject(spies, test, { target: s.feed, signalName: "photoErrorChanged" });
        s.view.advance();
        wait(300);
        compare(spy.count, 0);
    }

    function test_goneOnTheWayBack_data() {
        // The photo on screen, the one "Back" asks for and the one before that.
        return [{ tag: "in the list", shown: "three", gone: "two", expected: "one" },
                { tag: "at its start", shown: "two", gone: "one", expected: "four" }];
    }

    // "Back" to a photo that goes while it loads keeps going back.
    function test_goneOnTheWayBack(data) {
        const s = start(["one", "two", "three", "four"]);
        tryCompare(s.view, "shownId", "one");
        s.view.showPhoto(data.shown);
        tryCompare(s.view, "shownId", data.shown);

        s.view.goBack();
        s.feed.drop(data.gone);
        tryCompare(s.view, "shownId", data.expected);
    }

    // The photo that follows one gone is on its way forward, also after "Back": gone as well, the
    // next one comes, not the one before.
    function test_goneTwiceAfterBack() {
        const s = start(["one", "two", "three", "slow-four", "five"]);
        tryCompare(s.view, "shownId", "one");
        s.view.showPhoto("slow-four");
        tryCompare(s.view, "shownId", "slow-four");
        s.view.goBack();
        tryCompare(s.view, "shownId", "three");

        s.feed.drop("three");
        compare(s.view._askedId, "slow-four");
        s.feed.drop("slow-four");
        tryCompare(s.view, "shownId", "five");
    }

    // The same going forward: not back to the photo on screen.
    function test_goneAfterNewListAhead() {
        const s = start(["one", "two", "three", "slow-four", "five"]);
        tryCompare(s.view, "shownId", "one");
        s.view.showPhoto("three");
        tryCompare(s.view, "shownId", "three");
        s.view.advance();
        compare(s.view._askedId, "slow-four");

        s.feed.list(["one", "two", "three", "five"]);
        s.feed.drop("slow-four");
        tryCompare(s.view, "shownId", "five");
    }

    // A new list has lost the photo "Back" asks for before it is found to be gone.
    function test_goneAfterNewList() {
        const s = start(["one", "two", "three", "slow-four", "five", "six"]);
        tryCompare(s.view, "shownId", "one");
        s.view.showPhoto("five");
        tryCompare(s.view, "shownId", "five");
        s.view.goBack();
        compare(s.view._askedId, "slow-four");

        s.feed.list(["one", "two", "three", "five", "six"]);
        s.feed.drop("slow-four");
        tryCompare(s.view, "shownId", "three");
    }

    // A jump goes on forward, also after "Back".
    function test_goneAfterJump() {
        const s = start(["one", "two", "three", "four"]);
        tryCompare(s.view, "shownId", "one");
        s.view.goBack();
        tryCompare(s.view, "shownId", "four");

        s.view.showPhoto("two");
        s.feed.drop("two");
        tryCompare(s.view, "shownId", "three");
    }

    // The photo on its way appears after the one on screen has left the list, in a pause or rest.
    function test_nextAfterTheListLostTheOneBefore_data() {
        return [{ tag: "paused", hold: "paused" }, { tag: "resting", hold: "isResting" }];
    }

    function test_nextAfterTheListLostTheOneBefore(data) {
        const s = start(["one", "slow-two", "three"]);
        tryCompare(s.view, "shownId", "one");
        s.view.advance();
        s.view[data.hold] = true;
        s.feed.list(["slow-two", "three"]);
        tryCompare(s.view, "shownId", "slow-two");

        s.view.advance();
        tryCompare(s.view, "shownId", "three");
    }
}
