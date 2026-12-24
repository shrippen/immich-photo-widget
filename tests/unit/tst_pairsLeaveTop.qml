import QtQuick

// The large photo leaves, its partner is now first of the list: only that one stays.
LeaveCase {
    name: "PairsLeaveTop"

    function test_largeGoneForItsPartner_data() {
        const cases = [];
        [["tall-1", "tall-2"], ["tall-2", "tall-1"]].forEach(function(photos) {
            ["closed at once", "closed later"].forEach(function(when) {
                cases.push({ tag: photos[0] + " leaves, " + when, gone: photos[0], rest: photos[1],
                             isAtOnce: when === "closed at once" });
            });
        });
        return cases;
    }

    function test_largeGoneForItsPartner(data) {
        const made = make(["tall-1", "tall-2", "broad-3", "broad-4"]);
        const view = made.view;
        expect(view, "tall-1+tall-2", "start");
        view.isEnlarged = true;
        view.showPhoto(data.gone);
        expect(view, data.gone, "large");

        // The partner is read anew, so the view can be closed while it is on its way.
        made.feed.holding = [data.rest];
        leave(made.feed, [data.gone], "list");
        // Only seen still, alone, until the next one is there.
        const isSeen = view.shownId === data.gone && view.partnerId === "";
        verify(!held(view).includes(data.gone) || isSeen, "still held");
        if (data.isAtOnce) {
            view.isEnlarged = false;
            compare(view.partnerId, "");
        }
        made.feed.release();
        expect(view, data.rest, "rest");
        view.isEnlarged = false;
        wait(50);
        compare(seen(view), data.rest);
    }
}
