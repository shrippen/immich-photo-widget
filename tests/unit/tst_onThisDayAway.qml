import QtQuick
import QtTest
import "../../contents/ui/DailyStore.js" as DailyStore

// “On this day” while the server is away: over midnight and after a start on the next day.
OfflineCase {
    id: test
    name: "OnThisDayAway"

    readonly property var memories: ({ kind: "memories" })

    function ids(feed) {
        return feed.photos.map(function(p) { return p.id; }).join(" ");
    }

    function isRemembered(feed, id) {
        const info = feed.info(id);
        return info !== null && info.isMemory === true;
    }

    // The requests for memories since `before`, a length of requests().
    function asked(before) {
        return requests().slice(before).filter(function(p) { return p.includes("/memories?"); }).length;
    }

    // Looks every remembered photo up and shows it again, so it is kept with its details.
    function keepAll(s) {
        tryVerify(function() { return s.view.shownId !== ""; });
        for (let i = 0; i < 6; i++) {
            const id = s.view.shownId;
            s.feed.lookUp(id);
            tryVerify(function() { return s.feed.info(id) !== null; });
            next(s);
        }
        wait(written);
    }

    function test_midnightServerAway() {
        setWidget();
        const s = start(memories);
        keepAll(s);
        verify(isRemembered(s.feed, s.view.shownId));

        change("fail=drop");
        makeOld(s.feed);
        lookAtClock(s.feed);
        until(function() { return isWaiting(s.feed); });
        // Counted once the failed try is over: Qt repeats a dropped one by itself.
        const before = requests().length;

        // Yesterday's photos go on, without the years and without asking again.
        for (let i = 0; i < 6; i++) {
            lookAtClock(s.feed);
            next(s);
            verify(s.view.shownId !== "");
            verify(!isRemembered(s.feed, s.view.shownId), s.view.shownId);
        }
        compare(asked(before), 0);

        change("memories=own,late&added=1");
        retryNow(s.feed);
        tryVerify(function() { return s.feed.photos.some(function(p) { return p.id === "late"; }); });
        s.feed.lookUp("own");
        tryVerify(function() { return isRemembered(s.feed, "own"); });
    }

    function test_startNextDay() {
        setWidget();
        const first = start(memories);
        keepAll(first);
        first.view.destroy();
        first.feed.destroy();
        wait(0);
        verify(!rows(widget).includes("isMemory"), rows(widget));

        change("fail=drop");
        const s = start(memories);
        tryVerify(function() { return s.view.shownId !== "" && s.view.isCovering; });
        for (let i = 0; i < 4; i++) {
            verify(!isRemembered(s.feed, s.view.shownId), s.view.shownId);
            next(s);
        }

        change("memories=own");
        retryNow(s.feed);
        s.feed.lookUp("own");
        tryVerify(function() { return isRemembered(s.feed, "own"); });
    }

    function test_dailyMidnightServerAway() {
        setWidget();
        change("memories=daughters");
        const s = daily(memories);
        tryVerify(function() { return s.view.shownId === "daughters" && s.view.isCovering; });
        s.feed.lookUp("daughters");
        tryVerify(function() { return isRemembered(s.feed, "daughters"); });
        wait(written);

        change("fail=drop");
        makeOld(s.feed);
        DailyStore.forget(widget);
        lookAtClock(s.feed);
        until(function() { return isWaiting(s.feed); });
        const before = requests().length;
        for (let i = 0; i < 3; i++) {
            lookAtClock(s.feed);
            s.view.update();
            wait(100);
            compare(s.view.shownId, "daughters");
        }
        verify(!isRemembered(s.feed, "daughters"));
        compare(asked(before), 0);

        change("memories=own");
        retryNow(s.feed);
        tryVerify(function() { return s.view.shownId === "own"; });
        s.feed.lookUp("own");
        tryVerify(function() { return isRemembered(s.feed, "own"); });
    }

    function test_dailyStartNextDay() {
        setWidget();
        change("memories=daughters");
        const first = daily(memories);
        tryVerify(function() { return first.view.shownId === "daughters" && first.view.isCovering; });
        first.feed.lookUp("daughters");
        tryVerify(function() { return isRemembered(first.feed, "daughters"); });
        wait(written);
        first.view.destroy();
        first.feed.destroy();
        wait(0);
        DailyStore.forget(widget);

        change("fail=drop");
        const s = daily(memories);
        tryVerify(function() { return s.view.shownId === "daughters" && s.view.isCovering; });
        verify(!isRemembered(s.feed, "daughters"));

        change("memories=own");
        retryNow(s.feed);
        tryVerify(function() { return s.view.shownId === "own"; });
    }

    // Changed to the photo of the day while yesterday's list waits for the server.
    function test_toDailyWhileAway() {
        setWidget();
        const s = start({ kind: "memories", shuffle: true });
        keepAll(s);
        change("fail=drop");
        makeOld(s.feed);
        lookAtClock(s.feed);
        until(function() { return isWaiting(s.feed); });
        s.view.destroy();
        // As WidgetState does for the photo of the day.
        s.feed.keepsPlace = false;

        const view = createTemporaryObject(dailies, test, { feed: s.feed });
        tryVerify(function() {
            view.update();
            return view.shownId !== "" && view.isCovering;
        });

        // Not stored as today's: the server back, today's memory comes.
        change("memories=own");
        retryNow(s.feed);
        tryVerify(function() { return view.shownId === "own"; });
    }

    // Hidden after midnight while today's list does not come: another photo, not an empty widget.
    function test_dailyHiddenWhileOutdated() {
        setWidget();
        const s = daily(memories);
        tryVerify(function() { return s.view.shownId !== "" && s.view.isCovering; });
        const first = s.view.shownId;
        makeOld(s.feed);
        change("fail=503&only=memories");

        s.feed.hidden = [first];
        tryVerify(function() { return s.view.shownId !== "" && s.view.shownId !== first; });
    }
}
