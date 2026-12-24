import QtQuick

// The table of LeaveCase with the pair at the end of the list. Each entry: seen, after Next, after
// Back; large also after closing. In the order: nothing, left, right, both of them leave.
// kept: held but no longer listed, where Next or Back differs from nothing leaving.
LeaveCase {
    name: "PairsLeaveEnd"

    function rule(table) {
        return function(which, how, kept) {
            const at = ["none", "left", "right", "both"].indexOf(which);
            // Merely no longer listed, some go on from the top instead.
            const top = how === "list" && table.fromTop && table.fromTop[which];
            return top || table.kept && table.kept[kept] || table.rows[at];
        };
    }

    function test_visible_data() {
        return rows(LeaveCase.State.PAIR, rule({
            rows: [
                ["tall-1+tall-3", "broad-0", "broad-4"],
                ["tall-3", "broad-0", "broad-4"],
                ["tall-1", "broad-0", "broad-4"],
                ["broad-0", "broad-2", "broad-4"]
            ]
        }), LeaveCase.Layout.END);
    }

    function test_visible(data) {
        check(data);
    }

    function test_firstRead_data() {
        return rows(LeaveCase.State.LEFT_READ, rule({
            rows: [
                ["tall-1+tall-3", "broad-0", "broad-4"],
                ["tall-3", "broad-0", "broad-4"],
                ["tall-1", "broad-0", "broad-4"],
                ["broad-0", "broad-2", "broad-4"]
            ]
        }), LeaveCase.Layout.END);
    }

    function test_firstRead(data) {
        check(data);
    }

    function test_secondRead_data() {
        return rows(LeaveCase.State.RIGHT_READ, rule({
            rows: [
                ["tall-1+tall-3", "broad-0", "broad-4"],
                ["tall-3", "broad-0", "broad-4"],
                ["tall-1", "broad-0", "broad-4"],
                ["broad-0", "broad-2", "broad-4"]
            ]
        }), LeaveCase.Layout.END);
    }

    function test_secondRead(data) {
        check(data);
    }

    function test_left_data() {
        return rows(LeaveCase.State.LARGE_LEFT, rule({
            rows: [
                ["tall-1", "tall-3", "broad-4", "tall-1+tall-3", "broad-0", "broad-4"],
                ["tall-3", "broad-0", "broad-4", "tall-3", "broad-0", "broad-4"],
                ["tall-1", "broad-0", "broad-4", "tall-1", "broad-0", "broad-4"],
                ["broad-0", "broad-2", "broad-4", "broad-0", "broad-2", "broad-4"]
            ],
            kept: { right: ["tall-1", "broad-0", "broad-4", "tall-1+tall-3", "broad-0", "broad-4"],
                    both: ["tall-1", "broad-0", "broad-4", "tall-1+tall-3", "broad-0", "broad-4"] },
            fromTop: { left: ["broad-0", "broad-2", "tall-3", "broad-0", "broad-2", "tall-3"] }
        }), LeaveCase.Layout.END);
    }

    function test_left(data) {
        check(data);
    }

    function test_right_data() {
        return rows(LeaveCase.State.LARGE_RIGHT, rule({
            rows: [
                ["tall-3", "broad-0", "tall-1", "tall-1+tall-3", "broad-0", "broad-4"],
                ["tall-3", "broad-0", "broad-4", "tall-3", "broad-0", "broad-4"],
                ["broad-0", "broad-2", "tall-1", "broad-0", "broad-2", "tall-1"],
                ["broad-0", "broad-2", "broad-4", "broad-0", "broad-2", "broad-4"]
            ],
            fromTop: { right: ["broad-0", "broad-2", "tall-1", "broad-0", "broad-2", "tall-1"] },
            kept: { left: ["tall-3", "broad-0", "broad-4", "tall-1+tall-3", "broad-0", "broad-4"],
                    both: ["tall-3", "broad-0", "broad-4", "tall-1+tall-3", "broad-0", "broad-4"] }
        }), LeaveCase.Layout.END);
    }

    function test_right(data) {
        check(data);
    }
}
