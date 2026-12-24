import QtQuick
import QtTest
import "../../contents/ui"

// Which kept photos are asked about, and when: counted at the server.
FeedCase {
    id: test
    name: "ServerWatch"

    Component { id: watches; ServerWatch { server: test.server; key: "key" } }

    property var gone: []

    function init() {
        gone = [];
    }

    // The records asked for since `before`, in order.
    function askedSince(before) {
        return requests().slice(before).filter(function(p) { return /\/api\/assets\/[^\/]+$/.test(p); })
            .map(function(p) { return p.split("/").pop(); });
    }

    function verified(watch, missing, listed) {
        const before = requests().length;
        watch.verify(missing, listed || [], function(id) { test.gone.push(id); });
        until(function() { return watch._askedNow === ""; });
        return askedSince(before).join();
    }

    function test_onceADayUnlessListed() {
        const watch = createTemporaryObject(watches, test);
        // A list without anything missing uses nothing up.
        compare(verified(watch, [], ["a", "b"]), "");
        compare(verified(watch, ["a"]), "a");
        compare(verified(watch, ["a", "b"]), "b");
        compare(verified(watch, ["a", "b"]), "");
        // Named by a list and gone from the next one: asked at once.
        compare(verified(watch, ["b"], ["a"]), "");
        compare(verified(watch, ["a", "b"]), "a");
        watch._foundAt["b"] -= watch.verifyEvery;
        compare(verified(watch, ["a", "b"]), "b");
    }

    function test_failingOneDoesNotStopTheRest() {
        const watch = createTemporaryObject(watches, test);
        change("fail=500&only=b&deleted=c");
        // "Gone" is asked twice, see ImmichApi._send.
        compare(verified(watch, ["a", "b", "c", "d"]), "a,b,c,c,d");
        compare(gone.join(), "c");
        // Still failing: asked again, after the others.
        compare(verified(watch, ["b", "e"]), "e,b");
    }

    function test_threeFailuresEndTheRound() {
        const watch = createTemporaryObject(watches, test);
        const all = ["a", "b", "c", "d", "e"];
        change("fail=503");
        compare(verified(watch, all), "a,b,c");
        change("");
        compare(verified(watch, all), "d,e,a,b,c");
    }

    function test_refusedKeyEndsIt() {
        const watch = createTemporaryObject(watches, test);
        change("fail=401");
        compare(verified(watch, ["a", "b"]), "a");
        change("");
        compare(verified(watch, ["a", "b"]), "a,b");
    }

    // Qt itself sends a dropped request again.
    function once(asked) {
        return asked.split(",").filter(function(id, i, all) { return id !== all[i - 1]; }).join();
    }

    // The connection breaks for one photo alone, every time.
    function test_oneConnectionBreaks() {
        const watch = createTemporaryObject(watches, test);
        change("fail=drop&only=a");
        compare(once(verified(watch, ["a", "b", "c"])), "a,b,c");
        // Asked again, after the others.
        compare(once(verified(watch, ["a", "d"])), "d,a");
    }

    // Without a connection at all, three failures end the round.
    function test_noConnectionEndsIt() {
        const watch = createTemporaryObject(watches, test);
        const all = ["a", "b", "c", "d", "e"];
        change("fail=drop");
        compare(once(verified(watch, all)), "a,b,c");
        change("");
        compare(verified(watch, all), "d,e,a,b,c");
    }

    // A new list during a round: what is missing only now is asked, too.
    function test_listDuringARound() {
        const watch = createTemporaryObject(watches, test);
        const before = requests().length;
        const tell = function(id) { test.gone.push(id); };
        watch.verify(["tardy-a"], [], tell);
        watch.verify(["tardy-a", "b"], [], tell);
        until(function() { return watch._askedNow === ""; });
        compare(askedSince(before).join(), "tardy-a,b");
    }
}
