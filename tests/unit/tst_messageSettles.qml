import QtQuick
import QtTest
import org.kde.kirigami as Kirigami
import "../../contents/ui"
import "../../contents/ui/ErrorKinds.js" as Errors

// A message and the caption below it settle into one form at every size: none of their parts may
// take its size or place from a choice that changes it.
TestCase {
    id: test
    name: "MessageSettles"
    when: windowShown
    width: 600
    height: 400
    visible: true

    // More changes while it settles is a circle. The caption alone glides to its place in some
    // thirty steps.
    readonly property int mostChanges: 150
    // The glide of the caption, and as long again.
    readonly property int settleTime: 2 * Kirigami.Units.longDuration
    readonly property int mostRounds: 20
    // What the bar takes at the bottom, in some of the views with a photo.
    readonly property int barRoom: 48

    Component {
        id: messages

        Item {
            id: box

            property alias view: message
            property alias caption: below
            property int changes: 0

            function _count() {
                // Stops a circle, which would hang the test instead of failing it. Not from within
                // the binding that changed: Qt would call that a loop of its own.
                if (++changes === test.mostChanges + 1) {
                    Qt.callLater(_stop);
                }
            }

            function _stop() {
                message.problem = "";
                below.info = null;
            }

            function watch() {
                const parts = [findChild(message, "icon"), findChild(message, "heading"),
                               findChild(message, "sentence"), findChild(message, "button"),
                               findChild(message, "cornerNote"), findChild(message, "noteText"),
                               below, findChild(below, "caption")];
                for (const part of parts) {
                    part.visibleChanged.connect(_count);
                    part.widthChanged.connect(_count);
                    part.heightChanged.connect(_count);
                    part.yChanged.connect(_count);
                }
            }

            MessageView {
                id: message
                anchors.fill: parent
            }

            // As PhotoControls places it.
            PhotoCaption {
                id: below
                bottomRoom: Math.max(message.noteRoom, message.lift)
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            }
        }
    }

    function i18n(text) {
        const args = Array.from(arguments).slice(1);
        return (text.startsWith("%") ? text : text + " " + text).replace(/%(\d)/g, function(all, n) { return args[n - 1]; });
    }

    function init() {
        failOnWarning(/Binding loop|Polish loop|recursive rearrange/);
    }

    function test_settles_data() {
        return [{ tag: "no photo", hasPhoto: false, lift: 0 },
                { tag: "photo", hasPhoto: true, lift: 0 },
                { tag: "photo and bar", hasPhoto: true, lift: barRoom }];
    }

    function make(data, kind, width, height) {
        const box = createTemporaryObject(messages, test, { width: width, height: height });
        box.watch();
        box.view.hasPhoto = data.hasPhoto;
        box.view.lift = data.lift;
        box.view.problem = kind;
        if (data.hasPhoto) {
            box.caption.info = { taken: "", place: "A long place name, ".repeat(3), people: [] };
        }
        return { box: box, tag: kind + " " + width + "x" + height };
    }

    // All problems and sizes at once, to wait only once for them.
    function test_settles(data) {
        const all = [];
        const kinds = Object.values(Errors.ErrorKind).filter(function(k) { return k !== Errors.ErrorKind.NONE; });
        for (const kind of kinds) {
            for (let width = 80; width <= 440; width += 72) {
                for (let height = 80; height <= 340; height += 52) {
                    all.push(make(data, kind, width, height));
                }
            }
        }
        // On a busy computer the glide takes longer: wait until nothing moves, a circle never ends
        // that way and runs into its limit.
        let before = [];
        let after = [];
        for (let round = 0; round < mostRounds; round++) {
            before = all.map(function(one) { return one.box.changes; });
            wait(settleTime);
            after = all.map(function(one) { return one.box.changes; });
            if (String(before) === String(after)) {
                break;
            }
        }
        for (let i = 0; i < all.length; i++) {
            verify(after[i] <= mostChanges, all[i].tag + " circles");
            compare(after[i], before[i], all[i].tag + " still changes");
        }
    }
}
