import QtQuick

// A pair on its way, see LeaveCase.
LeaveCase {
    name: "PairsLeaveLoading"

    // On its way, the first or the second picture read.
    function onTheWay(state) {
        return rows(state, function(which) {
            switch (which) {
            case "none":
                return ["tall-1+tall-3", "broad-2", "broad-0"];
            case "left":
                return ["tall-3", "broad-2", "broad-0"];
            case "right":
                return ["tall-1", "broad-2", "broad-0"];
            default:
                return ["broad-2", "broad-4", "broad-0"];
            }
        });
    }

    function test_firstRead_data() {
        return onTheWay(LeaveCase.State.LEFT_READ);
    }

    function test_firstRead(data) {
        check(data);
    }

    function test_secondRead_data() {
        return onTheWay(LeaveCase.State.RIGHT_READ);
    }

    function test_secondRead(data) {
        check(data);
    }

    // The partner leaves while the pair loads: the place stays that of the first.
    function test_placeWhenThePartnerLeaves_data() {
        return [
            { tag: "going back", ids: ["broad-1", "tall-2", "broad-3", "tall-4", "broad-5"],
              walk: ["broad-1", "tall-2+tall-4", "broad-3"], how: "goBack", gone: "tall-4",
              shown: "tall-2", next: "broad-3" },
            { tag: "going on", ids: ["tall-1", "broad-2", "tall-3", "tall-4", "tall-5", "broad-6"],
              walk: ["tall-1+tall-3", "broad-2"], how: "advance", gone: "tall-5",
              shown: "tall-4", next: "broad-6" }
        ];
    }

    function test_placeWhenThePartnerLeaves(data) {
        const made = make(data.ids);
        const feed = made.feed;
        const view = made.view;
        data.walk.forEach(function(expected, at) {
            if (at > 0) {
                view.advance();
            }
            expect(view, expected, "walk");
        });

        // Both pictures are read anew; the second is held back, the first is read.
        tryCompare(view, "isCovering", true);
        tryVerify(function() { return readCount(view) === 1; });
        feed.holding = [data.gone];
        data.how === "goBack" ? view.goBack() : view.advance();
        tryVerify(function() { return readCount(view) === 2; });
        leave(feed, [data.gone], "drop");
        feed.release();
        expect(view, data.shown, "left");
        view.advance();
        expect(view, data.next, "next");
    }

    // What is on screen is hidden while the next pair loses its second: the first still comes.
    function test_screenHiddenWhileThePairLoses() {
        const made = make(["tall-1", "tall-2", "tall-3", "tall-4"]);
        const feed = made.feed;
        const view = made.view;
        expect(view, "tall-1+tall-2", "start");
        tryCompare(view, "isCovering", true);
        tryVerify(function() { return readCount(view) === 2; });
        feed.holding = ["tall-4"];
        view.advance();
        tryVerify(function() { return readCount(view) === 3; });

        leave(feed, ["tall-1", "tall-2", "tall-4"], "hidden");
        feed.release();
        expect(view, "tall-3", "left");
        wait(100);
        compare(readCount(view), 1);
    }

    // Hidden while it fades in: the one before it must not stay below.
    function test_hiddenWhileFading() {
        const made = make(["broad-0", "broad-1", "broad-2"]);
        const feed = made.feed;
        const view = made.view;
        expect(view, "broad-0", "start");
        tryCompare(view, "isCovering", true);
        Array.from(view.children).find(function(c) { return c.hasOwnProperty("fadeDuration"); })
            .fadeDuration = 5000;
        view.advance();
        expect(view, "broad-1", "fading");

        feed.holding = ["broad-2"];
        view.advance();
        leave(feed, ["broad-1"], "hidden");
        compare(readCount(view), 0);
        feed.release();
        expect(view, "broad-2", "next");
    }

    // A new list takes nothing that is on screen or fading out: the fade goes on.
    function test_fadeGoesOnWhereNothingLeaves() {
        const made = make(["broad-0", "broad-1"]);
        const view = made.view;
        expect(view, "broad-0", "start");
        until(function() { return view.isCovering && readCount(view) === 1; });
        fader(view).fadeDuration = 5000;
        view.advance();
        expect(view, "broad-1", "fading");

        made.feed.photos = photos(["broad-0", "broad-1", "broad-2", "broad-3"]);
        compare(readCount(view), 2);

        // The one below leaves: the fade ends, and it is gone.
        made.feed.photos = photos(["broad-1", "broad-2", "broad-3"]);
        compare(readCount(view), 1);
        compare(seen(view), "broad-1");
    }
}
