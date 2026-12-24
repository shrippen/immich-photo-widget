import QtQuick

// One of a pair seen large, see LeaveCase; also after closing the large view.
LeaveCase {
    name: "PairsLeaveLarge"

    function test_left_data() {
        return rows(LeaveCase.State.LARGE_LEFT, function(which, how) {
            switch (which) {
            case "none":
                return ["tall-1", "broad-2", "broad-0", "tall-1+tall-3", "broad-2", "broad-0"];
            case "right":
                return ["tall-1", "broad-2", "broad-0", "tall-1", "broad-2", "broad-0"];
            case "left":
                return how === "list" ? ["broad-0", "broad-2", "broad-5", "broad-0", "broad-2", "broad-5"]
                                      : ["broad-2", "tall-3", "broad-0", "broad-2", "tall-3", "broad-0"];
            default:
                return how === "list" ? ["broad-0", "broad-2", "broad-5", "broad-0", "broad-2", "broad-5"]
                                      : ["broad-2", "broad-4", "broad-0", "broad-2", "broad-4", "broad-0"];
            }
        });
    }

    function test_left(data) {
        check(data);
    }

    function test_right_data() {
        return rows(LeaveCase.State.LARGE_RIGHT, function(which, how) {
            switch (which) {
            case "none":
                return ["tall-3", "broad-4", "broad-2", "tall-1+tall-3", "broad-2", "broad-0"];
            // Closed, the walk is behind the first again.
            case "left":
                return ["tall-3", "broad-4", "broad-2", "tall-3", "broad-2", "broad-0"];
            case "right":
                return how === "list" ? ["broad-0", "tall-1", "broad-5", "broad-0", "tall-1", "broad-5"]
                                      : ["broad-4", "broad-5", "broad-2", "broad-4", "broad-5", "broad-2"];
            default:
                return how === "list" ? ["broad-0", "broad-2", "broad-5", "broad-0", "broad-2", "broad-5"]
                                      : ["broad-4", "broad-5", "broad-2", "broad-4", "broad-5", "broad-2"];
            }
        });
    }

    function test_right(data) {
        check(data);
    }
}
