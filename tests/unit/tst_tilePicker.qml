import QtQuick
import QtTest
import "../../contents/ui"

TestCase {
    id: test
    name: "TilePicker"

    Component {
        id: queues

        ThumbnailQueue {
            property var asked: []
            property var answers: []
            load: function(id, callback) {
                asked.push(id);
                answers.push(callback);
            }
        }
    }

    Component {
        id: tiles

        QtObject {
            property string pictureId
            property bool isPooled: false
        }
    }

    function tile(id) {
        return createTemporaryObject(tiles, test, { pictureId: id });
    }

    // Six at a time, each once, none for a tile that is off screen by then.
    function test_queue() {
        const queue = createTemporaryObject(queues, test);
        const all = [];
        for (let i = 0; i < 9; i++) {
            all.push(tile("p" + i));
            queue.ask(all[i]);
        }
        queue.ask(tile("p0"));
        compare(queue.asked.length, 6);

        all[6].isPooled = true;
        all[7].pictureId = "";
        queue.answers[0](null, "data:first");
        compare(queue.asked.length, 7);
        compare(queue.asked[6], "p8");
        compare(queue.uri("p0"), "data:first");

        // A picture that is here is not asked for again; one that did not come is.
        queue.answers[1]({ kind: "gone" }, null);
        queue.ask(tile("p0"));
        compare(queue.asked.length, 7);
        compare(queue.uri("p1"), "");
        queue.ask(tile("p1"));
        compare(queue.asked.length, 8);
        compare(queue.asked[7], "p1");
    }

    // An answer from before reset() is dropped.
    function test_reset() {
        const queue = createTemporaryObject(queues, test);
        queue.ask(tile("p0"));
        queue.reset();
        queue.answers[0](null, "data:old");
        compare(queue.uri("p0"), "");
    }
}
