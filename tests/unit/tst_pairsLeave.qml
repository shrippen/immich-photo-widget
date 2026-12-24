import QtQuick

// A pair on screen or on its way, see LeaveCase.
LeaveCase {
    id: test
    name: "PairsLeave"

    function test_visible_data() {
        return rows(LeaveCase.State.PAIR, function(which, how) {
            switch (which) {
            case "none":
                return ["tall-1+tall-3", "broad-2", "broad-0"];
            case "left":
                return ["tall-3", "broad-2", "broad-0"];
            case "right":
                return ["tall-1", "broad-2", "broad-0"];
            default:
                // Merely not listed any more: from the top. Gone for good: the one that followed.
                return how === "list" ? ["broad-0", "broad-2", "broad-5"] : ["broad-2", "broad-4", "broad-0"];
            }
        });
    }

    function test_visible(data) {
        check(data);
    }
}
