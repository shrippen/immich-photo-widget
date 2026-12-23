import QtQuick
import QtTest
import "../../contents/ui/Choice.js" as Choice

TestCase {
    id: test
    name: "Choice"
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
}
