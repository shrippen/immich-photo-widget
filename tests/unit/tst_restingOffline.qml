import QtQuick
import QtTest

// Resting with kept photos standing in: behind a locked screen nobody asks whether the server is
// back; on battery that goes on.
OfflineCase {
    id: test
    name: "RestingOffline"

    // Questions about single photos since `before`, a length of requests().
    function questions(before) {
        return requests().slice(before).filter(function(path) { return /\/assets\/[^\/]+$/.test(path); }).length;
    }

    // A widget whose photos stopped coming: three kept ones stand in for the list.
    function standIn() {
        setWidget();
        const s = start();
        tryVerify(function() { return s.view.shownId !== ""; });
        next(s);
        next(s);
        wait(written);
        change("fail=503");
        s.view.advance();
        tryVerify(function() { return s.feed.photos.length === 3; });
        // What is on its way arrives.
        wait(200);
        return s;
    }

    function test_noQuestionUnwatched() {
        const s = standIn();
        s.view.isResting = true;
        s.feed.isUnwatched = true;
        const before = requests().length;
        wait(3500);
        compare(questions(before), 0);

        // Asked for at once afterwards, long before the next of the growing pauses ends.
        change("");
        s.feed.isUnwatched = false;
        s.view.isResting = false;
        tryVerify(function() { return s.feed.photos.length === 30; }, 500);
    }

    function test_askedOnceAfterwards() {
        const s = standIn();
        s.feed.isUnwatched = true;
        wait(3500);
        const before = requests().length;
        s.feed.isUnwatched = false;
        wait(300);
        compare(questions(before), 1);
    }

    function test_batteryKeepsAsking() {
        const s = standIn();
        s.view.isResting = true;
        const shown = s.view.shownId;
        change("");
        tryVerify(function() { return s.feed.photos.length === 30; }, 8000);
        compare(s.view.shownId, shown);
    }

    // Kept photos rest like others: a turn that came due is made once afterwards.
    function test_keptPhotosRest() {
        const s = standIn();
        s.view.intervalSeconds = 1;
        s.view.isResting = true;
        const shown = s.view.shownId;
        wait(2500);
        compare(s.view.shownId, shown);
        s.view.isResting = false;
        tryVerify(function() { return s.view.shownId !== shown; }, 500);
    }
}
