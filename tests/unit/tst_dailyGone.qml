import QtQuick
import QtTest
import "../../contents/ui"
import "../../contents/ui/ErrorKinds.js" as Errors
import "../../contents/ui/ImmichApi.js" as API

// The photo of the day is hidden or removed while another one loads: it goes at once.
TestCase {
    id: test
    name: "DailyGone"
    when: windowShown
    width: 200
    height: 150
    visible: true

    Component {
        id: feeds
        // Once `isHolding`, pictures wait for release(), then come or fail.
        FakeFeed {
            property bool isHolding: false
            property var waiting: []

            function loadPhoto(id, callback) {
                asked = asked.concat([id]);
                const load = function(isLost) {
                    if (isLost) {
                        callback({ kind: Errors.ErrorKind.UNREACHABLE }, null);
                        return;
                    }
                    API.loadPhoto(server, key, id, callback);
                };
                if (isHolding) {
                    waiting = waiting.concat([{ id: id, load: load }]);
                    return;
                }
                load(false);
            }

            function release(isLost) {
                isHolding = false;
                waiting.forEach(function(w) { w.load(isLost); });
                waiting = [];
            }
        }
    }
    Component { id: views; DailyPhotoView { anchors.fill: parent } }
    Component { id: spies; SignalSpy { signalName: "shownIdChanged" } }

    // Ids of their own for each run: the store outlives it.
    readonly property string run: String(Date.now())

    function start(tag) {
        const feed = createTemporaryObject(feeds, test);
        feed.list(["a", "b", "c"]);
        const view = createTemporaryObject(views, test, {
            feed: feed, widgetId: run + tag, sourceId: "recent"
        });
        tryVerify(function() { return view.shownId !== ""; });
        return { feed: feed, view: view, first: view.shownId };
    }

    function other(feed, id) {
        return feed.photos.find(function(p) { return p.id !== id; }).id;
    }

    function hide(feed, id) {
        feed.hidden = [id];
        feed.photos = feed.photos.filter(function(p) { return p.id !== id; });
    }

    function gone_data() {
        const cases = [];
        ["hidden", "dropped"].forEach(function(how) {
            ["slow", "failing"].forEach(function(next) {
                cases.push({ tag: how + ", " + next, how: how, isLost: next === "failing" });
            });
        });
        return cases;
    }

    function leave(feed, id, how) {
        how === "hidden" ? hide(feed, id) : feed.drop(id);
    }

    function test_shownGoes_data() {
        return gone_data();
    }

    function test_shownGoes(data) {
        const s = start("shown " + data.tag);
        s.feed.isHolding = true;
        s.view.showPhoto(other(s.feed, s.first));

        leave(s.feed, s.first, data.how);
        compare(s.view.shownId, "");
        s.feed.release(data.isLost);
        wait(100);
        verify(s.view.shownId !== s.first);
    }

    // The check finds it archived; the next one is slow or does not come.
    function test_archived_data() {
        return [{ tag: "slow", isLost: false }, { tag: "failing", isLost: true }];
    }

    function test_archived(data) {
        const s = start("archived " + data.tag);
        s.feed.isHolding = true;
        s.feed.archived = [s.first];
        s.feed.photoDue();

        compare(s.view.shownId, "");
        s.feed.release(data.isLost);
        wait(100);
        verify(s.view.shownId !== s.first);
    }

    // The one on its way goes: it is never seen, another one comes.
    function test_comingGoes_data() {
        return [{ tag: "hidden", how: "hidden" }, { tag: "dropped", how: "dropped" }];
    }

    function test_comingGoes(data) {
        const s = start("coming " + data.tag);
        const coming = other(s.feed, s.first);
        const seen = [];
        s.view.shownIdChanged.connect(function() { seen.push(s.view.shownId); });
        s.feed.isHolding = true;
        s.view.showPhoto(coming);

        leave(s.feed, coming, data.how);
        s.feed.release(false);
        tryVerify(function() { return s.view.shownId !== "" && s.view.shownId !== coming; });
        wait(100);
        verify(!seen.includes(coming), "seen: " + seen);
    }
}
