import QtQuick
import QtTest
import "../../contents/ui"

// The note on the photo settles into one form at every size; its words and button lie inside.
TestCase {
    id: test
    name: "PhotoNotice"
    when: windowShown
    width: 600
    height: 400
    visible: true

    // More changes of its size than this while it settles is a circle.
    readonly property int mostChanges: 20
    // Kante's callout lays out in steps, a few frames long.
    readonly property int settleTime: 100

    Component {
        id: actionSets
        QtObject {
            signal noticed(int notice)
        }
    }

    Component {
        id: notes
        PhotoNotice {
            property int changes: 0

            function _count() {
                // Stops a circle, which would hang the test instead of failing it.
                if (++changes > test.mostChanges) {
                    room = 0;
                    roomHeight = 0;
                }
            }

            onWidthChanged: _count()
            onHeightChanged: _count()
        }
    }

    function i18n(text) {
        return text;
    }

    function liesIn(item, note) {
        const at = item.mapToItem(note, 0, 0);
        // Half a pixel: texts have fractions.
        return at.x >= -0.5 && at.y >= -0.5 && at.x + item.width <= note.width + 0.5
            && at.y + item.height <= note.height + 0.5;
    }

    function check(note, size) {
        verify(note.changes <= mostChanges && note.room > 0, size + " circles");
        const callout = findChild(note, "noticeCallout");
        verify(!callout.visible || note.height <= note.roomHeight + 0.5, size + " callout too high");
        for (const name of ["noticeCallout", "noticeText", "noticeButton"]) {
            const part = findChild(note, name);
            verify(!part.visible || liesIn(part, note), size + " " + name + " sticks out");
        }
    }

    function test_settles_data() {
        const kinds = { hidden: PhotoActions.Notice.HIDDEN, notAllowed: PhotoActions.Notice.NOT_ALLOWED,
                        notOwn: PhotoActions.Notice.NOT_OWN, failed: PhotoActions.Notice.FAILED };
        const rows = [];
        for (const kind in kinds) {
            for (let width = 160; width <= 440; width += 20) {
                rows.push({ tag: kind + " " + width, notice: kinds[kind], width: width });
            }
        }
        return rows;
    }

    // All heights of a width at once, to wait only once for them.
    function test_settles(data) {
        const actions = createTemporaryObject(actionSets, test);
        const all = [];
        for (let height = 78; height <= 140; height += 6) {
            // As PhotoControls gives it room.
            all.push({ size: data.width + "x" + height,
                       note: createTemporaryObject(notes, test,
                           { actions: actions, room: data.width - 16, roomHeight: height - 16 }) });
        }
        actions.noticed(data.notice);
        wait(settleTime);
        const settled = all.map(function(one) { return one.note.changes; });
        wait(settleTime);
        for (let i = 0; i < all.length; i++) {
            compare(all[i].note.changes, settled[i], all[i].size + " still changes");
            check(all[i].note, all[i].size);
        }
    }
}
