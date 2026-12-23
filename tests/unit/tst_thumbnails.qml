import QtQuick
import QtTest
import "../../contents/ui"

// The small pictures kept in memory: the last shown ones, not all a long list had.
TestCase {
    id: test
    name: "Thumbnails"
    when: windowShown
    width: 300
    height: 300
    visible: true

    property var loads: []
    // Ids that do not come
    property var away: []
    // One pixel: a tile shows it without a warning.
    readonly property string pixel: "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1Pe"
        + "AAAADElEQVR4nGNoaGgAAAMEAYFL09IQAAAAAElFTkSuQmCC"

    Component {
        id: queues
        ThumbnailQueue {
            load: function(id, callback) {
                test.loads.push(id);
                if (test.away.includes(id)) {
                    callback({ kind: "unreachable" }, null);
                    return;
                }
                callback(null, id === "seen" ? test.pixel : "data:," + id);
            }
        }
    }
    Component { id: tiles; ChoiceTile { width: 100; height: 100 } }

    function init() {
        loads = [];
        away = [];
    }

    function askMany(queue, from, to) {
        for (let i = from; i < to; i++) {
            queue.ask({ pictureId: "p" + i });
        }
    }

    function held(queue, count) {
        let found = 0;
        for (let i = 0; i < count; i++) {
            found += queue.uri("p" + i) !== "" ? 1 : 0;
        }
        return found;
    }

    function test_keepsTheLastOnes() {
        const queue = createTemporaryObject(queues, test);
        askMany(queue, 0, 300);
        compare(queue.uri("p0"), "");
        compare(queue.uri("p299"), "data:,p299");
        compare(held(queue, 300), queue.kept);

        // Needed again: loaded again, once.
        queue.ask({ pictureId: "p0" });
        compare(queue.uri("p0"), "data:,p0");
        compare(loads.length, 301);
    }

    // What was shown lately counts, not only what was loaded lately.
    function test_shownStays() {
        const queue = createTemporaryObject(queues, test);
        askMany(queue, 0, 2);
        askMany(queue, 2, queue.kept);
        compare(queue.uri("p0"), "data:,p0");
        askMany(queue, queue.kept, queue.kept + 1);
        compare(queue.uri("p0"), "data:,p0");
        compare(queue.uri("p1"), "");
    }

    // Asked for again when it is shown again, and only then.
    function test_failureAsksAgain() {
        const queue = createTemporaryObject(queues, test);
        away = ["a"];
        queue.ask({ pictureId: "a" });
        wait(100);
        compare(loads.length, 1);

        away = [];
        queue.ask({ pictureId: "a" });
        compare(queue.uri("a"), "data:,a");
        compare(loads.length, 2);
    }

    function test_seenTileKeepsPicture() {
        const queue = createTemporaryObject(queues, test);
        const tile = createTemporaryObject(tiles, test, { pictures: queue, pictureId: "seen" });
        compare(tile._uri, pixel);
        askMany(queue, 0, 300);
        compare(queue.uri("seen"), "");
        compare(tile._uri, pixel);
    }
}
