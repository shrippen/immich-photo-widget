import QtQuick
import QtTest
import "../../contents/ui/ImmichApi.js" as API
import "../../contents/ui/Database.js" as Database

// Base of the tests of PhotoFeed. Only this file knows the inside of the feed and switches the
// fake server: a rebuilt feed changes the tests here alone.
TestCase {
    id: base

    readonly property string server: "http://127.0.0.1:18283/v4"

    // tryVerify looks every 50 ms only, too slow for tests with many turns.
    function until(isDone) {
        const end = Date.now() + 5000;
        while (!isDone() && Date.now() < end) {
            wait(1);
        }
        verify(isDone());
    }

    // Each test starts without kept photos: they outlive it.
    function init() {
        Database.run(function(tx) {
            tx.executeSql("DROP TABLE IF EXISTS widget_photo");
        });
    }

    // Changes the server while the widget runs; "" sets it back.
    function change(query) {
        const got = { done: false };
        // A change can be lost in the failure it ends, e.g. right after "drop": then once more.
        const send = function() {
            API._json(server, "", "change?" + query, null, function(err) {
                if (err) {
                    send();
                    return;
                }
                got.done = true;
            });
        };
        send();
        until(function() { return got.done; });
    }

    // The paths the server was asked for.
    function requests() {
        const log = { paths: null };
        // As with change(): Qt may lose a request right after dropped ones, unsent.
        const send = function() {
            API._json(server, "", "requests", null, function(err, paths) {
                if (err) {
                    send();
                    return;
                }
                log.paths = paths;
            });
        };
        send();
        until(function() { return log.paths !== null; });
        return log.paths;
    }

    function cleanup() {
        change("");
    }

    // How many photos the feed remembers as favorite or not.
    function marksKept(feed) {
        return Object.keys(feed._records._favorites).length;
    }

    // The first photos have arrived.
    function hasLoaded(feed) {
        return feed._source !== null;
    }

    // Waits to try again after a failure.
    function isWaiting(feed) {
        return feed._retry.running;
    }

    // How long it waits before the next try.
    function pause(feed) {
        return feed._retry.interval;
    }

    // Instead of waiting for the next try.
    function retryNow(feed) {
        feed._retry.triggered();
    }

    // The server of a loaded list is from now on at another address.
    function moveServer(feed, url) {
        feed._source.settings.server = url;
    }

    // As a list loaded on an earlier day.
    function makeOld(feed) {
        feed._memory.today = feed._source.day = "2000-01-01";
    }

    function isOld(feed) {
        return feed._source.day === "2000-01-01";
    }

    // Instead of waiting for the next look at the clock.
    function lookAtClock(feed) {
        feed._memory.looked();
    }

    // Instead of waiting for the next look for new photos.
    function refreshNow(feed) {
        feed._refresh.triggered();
    }

    // Waits to ask about the photo on screen again.
    function isLookingAgain(feed) {
        return feed._records._lookAgain.running;
    }

    // Instead of waiting for that.
    function lookNow(feed) {
        feed._records._lookAgain.stop();
        feed._records._lookAgain.triggered();
    }

    // The kept photos stand in for the list, as after an outage.
    function useKept(feed) {
        verify(feed._standIn.use());
    }

    // The server answers again, without a new list.
    function serverAnswers(feed) {
        feed._serverAnswers();
    }

    // Lets a feed that never loaded ask again on refresh().
    function allowRefresh(feed) {
        feed._source = { streams: [] };
    }
}
