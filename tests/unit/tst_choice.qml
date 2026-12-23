import QtQuick
import QtQuick.Controls as QQC2
import QtTest
import "../../contents/ui"
import "../../contents/ui/Choice.js" as Choice

TestCase {
    id: test
    name: "Choice"
    when: windowShown
    width: 300
    height: 300
    visible: true

    function i18n(text) {
        return text;
    }

    Component {
        id: pickers

        ChoicePicker {
            width: 300
            noneText: "none"
            oneText: "one"
            manyText: chosenCount + " chosen"
        }
    }

    Component { id: spies; SignalSpy {} }

    function find(item, accepts) {
        if (accepts(item)) {
            return item;
        }
        for (const child of item.children) {
            const found = find(child, accepts);
            if (found) {
                return found;
            }
        }
        return null;
    }

    function summary(picker) {
        return find(picker, function(i) { return i instanceof QQC2.Label; }).text;
    }

    function test_ids() {
        compare(Choice.ids(""), []);
        compare(Choice.ids("a,b,"), ["a", "b"]);
    }

    function test_toggle() {
        const none = Choice.read("", []);
        const one = Choice.toggle(none, "a", "Oslo, 2024");
        const two = Choice.toggle(one, "b", "Rome");
        compare(Choice.idText(two), "a,b");
        compare(two.names, ["Oslo, 2024", "Rome"]);

        const rest = Choice.toggle(two, "a", "Oslo, 2024");
        compare(Choice.idText(rest), "b");
        compare(rest.names, ["Rome"]);

        // The earlier choices stay as they were.
        compare(none.ids, []);
        compare(two.ids, ["a", "b"]);
    }

    function test_summary_data() {
        return [
            { tag: "none", idText: "", names: [], summary: "none" },
            { tag: "one", idText: "a", names: ["Rome"], summary: "Rome" },
            { tag: "unnamed", idText: "a", names: [], summary: "one" },
            { tag: "two", idText: "a,b", names: ["Rome", "Oslo"], summary: "2 chosen" },
        ];
    }

    function test_summary(data) {
        const picker = createTemporaryObject(pickers, test, { idText: data.idText, names: data.names });
        compare(summary(picker), data.summary);
    }

    function test_clickEntry() {
        const picker = createTemporaryObject(pickers, test);
        const spy = createTemporaryObject(spies, test, { target: picker, signalName: "chosen" });
        picker.entries.append({ entryId: "a", entryName: "Rome" });

        const list = find(picker, function(i) { return i instanceof ListView; });
        tryVerify(function() { return list.itemAtIndex(0) !== null && list.itemAtIndex(0).height > 0; });
        waitForRendering(picker);
        mouseClick(list.itemAtIndex(0));

        compare(spy.count, 1);
        compare(spy.signalArguments[0][0], "a");
        compare(spy.signalArguments[0][1], ["Rome"]);
    }
}
