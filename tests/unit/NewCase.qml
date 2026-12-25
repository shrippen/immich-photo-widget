import QtQuick
import "../../contents/ui"
import "../../contents/ui/ErrorKinds.js" as Errors

// A shared album with new photos, and a slideshow of it.
FeedServerCase {
    id: newCase

    readonly property Component slideshows: Component {
        SlideshowView { width: 200; height: 150; intervalSeconds: 3600 }
    }

    function i18n(text) {
        const args = Array.from(arguments).slice(1);
        return text.replace(/%(\d)/g, function(all, n) { return args[n - 1]; });
    }

    // e.g. "2026-12-23", this many days before today
    function ago(days) {
        const date = new Date();
        date.setDate(date.getDate() - days);
        return Qt.formatDate(date, "yyyy-MM-dd");
    }

    function album(changes, version = "v4") {
        return feed(Object.assign({ serverUrl: host + version, kind: "album", ids: ["shared"] }, changes));
    }

    function loaded(list) {
        tryVerify(function() { return !list.loading && (list.photos.length > 0 || list.error !== ""); });
        return list;
    }

    function ids(list) {
        return list.photos.map(function(p) { return p.id; });
    }

    function until(isDone) {
        const end = Date.now() + 5000;
        while (!isDone() && Date.now() < end) {
            wait(1);
        }
        verify(isDone());
    }

    // A slideshow of the shared album with `count` photos, `fresh` of them new.
    function watch(count, fresh, changes = {}) {
        change(news(count, fresh));
        const list = loaded(feed(Object.assign(
            { kind: "album", ids: ["shared"], useAll: true, shuffle: false }, changes)));
        const view = createTemporaryObject(slideshows, newCase, { feed: list });
        until(function() { return view.shownId !== ""; });
        return view;
    }

    // e.g. "extra=shared:30&uploaded=shared-0020:2026-12-23"
    function news(count, fresh) {
        return "extra=shared:" + count + "&uploaded="
            + fresh.map(function(n) { return name(n) + ":" + ago(1); }).join();
    }

    function name(n) {
        return "shared-" + String(n).padStart(4, "0");
    }

    function turn(view, act) {
        const before = view.shownId;
        act();
        until(function() { return view.shownId !== before && view.shownId !== ""; });
        return view.shownId;
    }

    function on(view) {
        return turn(view, function() { view.advance(); });
    }

    function at(view, id) {
        return view.feed.photos.findIndex(function(p) { return p.id === id; });
    }

    function follower(view, id) {
        return view.feed.photos[(at(view, id) + 1) % view.feed.photos.length].id;
    }
}
