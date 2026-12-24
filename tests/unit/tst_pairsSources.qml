import QtQuick
import QtTest
import "../../contents/ui"
import "../../contents/ui/PhotoSource.js" as Source

// Two portraits stand side by side whatever the list comes from: here the sources whose answers
// are not those of a plain search.
FeedCase {
    id: test
    name: "PairsSources"
    when: windowShown
    width: 640
    height: 360
    visible: true

    Component { id: feeds; PhotoFeed {} }
    Component { id: views; SlideshowView { width: 640; height: 360; intervalSeconds: 3600 } }

    function test_pair_data() {
        return [
            { tag: "on this day", change: "memories=tall-a,turned-c",
              settings: { kind: Source.Kind.MEMORIES } },
            { tag: "themes", change: "", settings: { kind: Source.Kind.THEMES, ids: ["=posed"] } }
        ];
    }

    function test_pair(data) {
        change(data.change);
        const feed = createTemporaryObject(feeds, test, Object.assign({
            serverUrl: server, apiKey: "key"
        }, data.settings));
        const view = createTemporaryObject(views, test, { feed: feed });

        until(function() { return view.shownId !== "" && view.isCovering; });
        compare([view.shownId, view.partnerId].join("+"), "tall-a+turned-c");
        view.destroy();
        wait(0);
    }
}
