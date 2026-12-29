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

    // Other words for some texts, as by a longer language or a large font.
    property var words: ({})

    function i18n(text) {
        const args = Array.from(arguments).slice(1);
        return (words[text] || text).replace(/%(\d)/g, function(all, n) { return args[n - 1]; });
    }

    function cleanup() {
        words = ({});
    }

    // A wide button widens the callout with it.
    function test_wideButton() {
        words = { "Open settings": "Open the settings of this widget now, so you can allow it" };
        const actions = createTemporaryObject(actionSets, test);
        const note = createTemporaryObject(notes, test, { actions: actions, room: 560, roomHeight: 300 });
        actions.noticed(PhotoActions.Notice.NOT_ALLOWED);
        wait(settleTime);

        check(note, "wide button");
        const callout = findChild(note, "noticeCallout");
        verify(callout.visible);
        verify(liesIn(findChild(note, "noticeButton"), callout), "button outside the callout");
    }

    // In a small widget a long sentence gets smaller rather than cut off.
    function test_wholeSentence() {
        const sentence = "Your key may not change photos. The settings show which permission is missing.";
        words = { [sentence]: sentence + " " + sentence + " " + sentence };
        const actions = createTemporaryObject(actionSets, test);
        const note = createTemporaryObject(notes, test, { actions: actions, room: 204, roomHeight: 120 });
        actions.noticed(PhotoActions.Notice.NOT_ALLOWED);
        wait(settleTime);

        const text = findChild(note, "noticeText");
        verify(text.visible);
        verify(!text.truncated, "cut off at " + text.fontInfo.pointSize);
    }

    function liesIn(item, note) {
        const at = item.mapToItem(note, 0, 0);
        // Half a pixel: texts have fractions.
        return at.x >= -0.5 && at.y >= -0.5 && at.x + item.width <= note.width + 0.5
            && at.y + item.height <= note.height + 0.5;
    }

    // One callout with room for a button, one without.
    function hasCallout(note) {
        return findChild(note, "noticeCallout").visible || findChild(note, "plainCallout").visible;
    }

    function check(note, size) {
        verify(note.changes <= mostChanges && note.room > 0, size + " circles");
        verify(!hasCallout(note) || note.height <= note.roomHeight + 0.5, size + " callout too high");
        for (const name of ["noticeCallout", "plainCallout", "noticeText", "noticeButton"]) {
            const part = findChild(note, name);
            verify(!part.visible || liesIn(part, note), size + " " + name + " sticks out");
        }
    }

    // The way back later is told where there is room for it, else the short sentence.
    function test_wayBack_data() {
        return [
            { tag: "large", height: 300, text: "This photo is no longer shown. Right-click the widget to show hidden photos again." },
            { tag: "small", height: 78, text: "This photo is no longer shown." }
        ];
    }

    function test_wayBack(data) {
        const actions = createTemporaryObject(actionSets, test);
        const note = createTemporaryObject(notes, test, { actions: actions, room: 380, roomHeight: data.height });
        actions.noticed(PhotoActions.Notice.HIDDEN);
        wait(settleTime);
        verify(findChild(note, "noticeCallout").visible);
        compare(told(note), data.text);
        check(note, data.tag);
    }

    function test_settles_data() {
        const kinds = { hidden: PhotoActions.Notice.HIDDEN, notAllowed: PhotoActions.Notice.NOT_ALLOWED,
                        notOwn: PhotoActions.Notice.NOT_OWN, failed: PhotoActions.Notice.FAILED,
                        shown: PhotoActions.Notice.SHOWN };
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

    function test_afterAnother_data() {
        const kinds = { hidden: PhotoActions.Notice.HIDDEN, notAllowed: PhotoActions.Notice.NOT_ALLOWED,
                        notOwn: PhotoActions.Notice.NOT_OWN, failed: PhotoActions.Notice.FAILED,
                        shown: PhotoActions.Notice.SHOWN };
        const rows = [];
        for (const first in kinds) {
            for (const then in kinds) {
                if (first !== then) {
                    rows.push({ tag: first + ", then " + then, first: kinds[first], then: kinds[then] });
                }
            }
        }
        for (const then in kinds) {
            rows.push({ tag: "first of all " + then, first: -1, then: kinds[then] });
        }
        return rows;
    }

    function told(note) {
        return findChild(note, "noticeCallout").text;
    }

    // A note is as high as one that always had all the room: nothing stays of the button another
    // one had, or of the one it was made with.
    function test_afterAnother(data) {
        const actions = createTemporaryObject(actionSets, test);
        const tall = createTemporaryObject(actionSets, test);
        const all = [];
        for (const width of [256, 310, 440]) {
            // On screen all along, so it sees every change.
            const reference = createTemporaryObject(notes, test,
                { actions: tall, room: width - 16, roomHeight: 400, visible: true });
            // Among them: too low for the callout with a button, high enough without.
            for (let height = 70; height <= 150; height += 8) {
                all.push({ size: width + "x" + height, reference: reference,
                           note: createTemporaryObject(notes, test,
                               { actions: actions, room: width - 16, roomHeight: height - 16 }) });
            }
        }
        if (data.first >= 0) {
            actions.noticed(data.first);
        }
        wait(settleTime);
        // As after its time: the next note is set while this one is gone.
        all.forEach(function(one) { one.note.visible = false; });
        actions.noticed(data.then);
        tall.noticed(data.then);
        wait(settleTime);
        for (const one of all) {
            check(one.note, one.size);
            // With less room it may tell less.
            if (hasCallout(one.note) && told(one.note) === told(one.reference)) {
                compare(one.note.height, one.reference.height, one.size);
            }
        }
    }
}
