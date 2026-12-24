import QtQuick

// A photo which has left the list still stands, the next one does not come; then it is hidden or
// removed: it goes at once.
LeaveCase {
    name: "PairsLeaveAlone"

    function test_goneWhileItStands_data() {
        const views = [
            { view: "single", ids: ["broad-1", "broad-2"], seen: "broad-1", gone: "broad-1" },
            { view: "pair", ids: ["tall-1", "tall-2", "broad-3"], seen: "tall-1+tall-2", gone: "tall-1" },
            { view: "large", ids: ["tall-1", "tall-2", "broad-3"], seen: "tall-1+tall-2", gone: "tall-2" }
        ];
        const cases = [];
        views.forEach(function(c) {
            ["slow", "failing"].forEach(function(next) {
                ["hidden", "drop"].forEach(function(how) {
                    cases.push(Object.assign({ tag: [c.view, next, how].join(", "), next: next, how: how }, c));
                });
            });
        });
        return cases;
    }

    function test_goneWhileItStands(data) {
        const made = make(data.ids);
        const view = made.view;
        expect(view, data.seen, "start");
        if (data.view === "large") {
            view.isEnlarged = true;
            view.showPhoto(data.gone);
            expect(view, data.gone, "large");
        }

        const successor = data.ids[data.ids.length - 1];
        made.feed[data.next === "slow" ? "holding" : "failing"] = [successor];
        made.feed.photos = photos([successor]);
        expect(view, data.gone, "stands");

        leave(made.feed, [data.gone], data.how);
        verify(view.shownId !== data.gone && view.partnerId !== data.gone, "still on screen: " + seen(view));
    }
}
