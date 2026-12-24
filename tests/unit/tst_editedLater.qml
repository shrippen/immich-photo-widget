import QtQuick
import QtTest
import "../../contents/ui"
import "../../contents/ui/Database.js" as Database
import "../../contents/ui/ImmichApi.js" as API

// A photo cropped in Immich after the widget has shown and kept it.
FeedCase {
    id: test
    name: "EditedLater"
    when: windowShown
    width: 200
    height: 150
    visible: true

    readonly property string photo: "favorite-0000"
    readonly property string other: "favorite-0001"
    // The faces of an edited photo of tests/fake_immich.py; as uploaded this one has none.
    readonly property var cut: [[0.25, 0.1, 0.5, 0.5]]
    // Never the user's own widget, and each test its own.
    property int widgets: 0

    Component { id: feeds; PhotoFeed {} }
    Component { id: faders; PhotoFader { width: 200; height: 150; fadeDuration: 10 } }

    // Passes a feed on, but holds its faces back: the photo is read and not yet on screen.
    Component {
        id: holders
        QtObject {
            property var feed
            property var photos: feed.photos
            property string photoError: ""
            property bool isRead: false
            property var tellFaces: null

            function askFaces(assetId, callback) {
                tellFaces = callback;
            }

            function loadPhoto(assetId, callback) {
                const holder = this;
                feed.loadPhoto(assetId, function() {
                    callback.apply(null, arguments);
                    holder.isRead = true;
                });
            }

            function photoArrived() {
                feed.photoArrived.apply(feed, arguments);
            }
        }
    }

    function start(version) {
        widgets++;
        const feed = createTemporaryObject(feeds, test, { serverUrl: server.replace("v4", version),
            apiKey: "key", kind: "favorites", widgetId: "later-" + widgets });
        tryVerify(function() { return feed.photos.length > 1; });
        return { feed: feed, fader: createTemporaryObject(faders, test, { feed: feed }) };
    }

    function show(view, id) {
        view.fader.show(id);
        tryCompare(view.fader, "shownId", id);
    }

    // Another photo in between: the next showing of this one.
    function showAgain(view) {
        show(view, other);
        show(view, photo);
    }

    function refresh(view) {
        const before = requests().length;
        refreshNow(view.feed);
        until(function() { return !view.feed.loading && requests().length > before; });
    }

    // The row of the photo once the widget has written; null: not kept.
    function row(view) {
        wait(1300);
        let found = null;
        verify(Database.run(function(tx) {
            const rows = tx.executeSql("SELECT * FROM widget_photo WHERE widget = ? AND photo = ?",
                                       [view.feed.widgetId, photo]).rows;
            found = rows.length > 0 ? rows.item(0) : null;
        }));
        return found;
    }

    function picture(version) {
        let uri = "";
        API.loadPhoto(server.replace("v4", version), "key", photo, function(err, data) { uri = data; });
        until(function() { return uri !== ""; });
        return uri;
    }

    function facesOf(kept) {
        return JSON.stringify(JSON.parse(kept.info).faces);
    }

    function versions() {
        return [{ tag: "v2" }, { tag: "v3" }, { tag: "v4" }];
    }

    function test_cutFollowsTheEdit_data() {
        return versions();
    }

    function test_cutFollowsTheEdit(data) {
        const view = start(data.tag);
        show(view, photo);
        compare(view.fader.shownFaces, []);

        change("edited=" + photo);
        refresh(view);
        showAgain(view);
        compare(view.fader.shownFaces, cut);

        // Undone in Immich.
        change("");
        refresh(view);
        showAgain(view);
        compare(view.fader.shownFaces, []);
    }

    function test_keptCopyIsReplaced_data() {
        return versions();
    }

    function test_keptCopyIsReplaced(data) {
        const view = start(data.tag);
        show(view, photo);
        // As the views do: its details are asked again after the next list.
        view.feed.lookUp(photo);
        const old = picture(data.tag);
        compare(row(view).uri, old);

        change("edited=" + photo);
        refresh(view);
        tryVerify(function() {
            const info = view.feed.info(photo);
            return info !== null && String(info.faces) === String(cut);
        });
        // The photo on screen is still the old one: so are the kept faces.
        compare(row(view).uri, old);
        compare(facesOf(row(view)), "[]");

        showAgain(view);
        const kept = row(view);
        compare(kept.uri, picture(data.tag));
        verify(kept.uri !== old);
        compare(facesOf(kept), JSON.stringify(cut));
    }

    // Kept before the widget noted which picture it keeps: it may be any.
    function test_unmarkedCopyIsReplaced_data() {
        return versions();
    }

    function test_unmarkedCopyIsReplaced(data) {
        const view = start(data.tag);
        show(view, photo);
        row(view);
        // As the table was, with a picture of then.
        verify(Database.run(function(tx) {
            tx.executeSql("ALTER TABLE widget_photo RENAME TO newer");
            tx.executeSql("CREATE TABLE widget_photo (widget TEXT NOT NULL, photo TEXT NOT NULL, "
                + "source TEXT NOT NULL, server TEXT NOT NULL, mark INTEGER NOT NULL, uri TEXT NOT NULL, "
                + "size INTEGER NOT NULL, info TEXT, favorite INTEGER, shown INTEGER NOT NULL, "
                + "PRIMARY KEY (widget, photo))");
            tx.executeSql("INSERT INTO widget_photo SELECT widget, photo, source, server, mark, 'old', 3, "
                + "info, favorite, shown FROM newer");
            tx.executeSql("DROP TABLE newer");
        }));

        const again = createTemporaryObject(feeds, test, { serverUrl: view.feed.serverUrl,
            apiKey: "key", kind: "favorites", widgetId: view.feed.widgetId });
        tryVerify(function() { return again.photos.length > 1; });
        const next = { feed: again, fader: createTemporaryObject(faders, test, { feed: again }) };
        compare(row(next).uri, "old");
        show(next, photo);
        compare(row(next).uri, picture(data.tag));
    }

    // A list with the new hash arrives between reading the picture and showing it.
    function test_editedWhileLoading_data() {
        return versions();
    }

    function test_editedWhileLoading(data) {
        const view = start(data.tag);
        const old = picture(data.tag);
        const holder = createTemporaryObject(holders, test, { feed: view.feed });
        const held = createTemporaryObject(faders, test, { feed: holder, framingWait: 60000 });
        held.show(photo);
        tryCompare(holder, "isRead", true);

        change("edited=" + photo);
        refresh(view);
        holder.tellFaces([]);
        tryCompare(held, "shownId", photo);
        compare(row(view).uri, old);

        showAgain(view);
        compare(row(view).uri, picture(data.tag));
        compare(facesOf(row(view)), JSON.stringify(cut));
    }

    // The kept details come back with the copies and must not stay for the new picture.
    function test_keptDetailsLeaveWithTheCopies_data() {
        return versions();
    }

    function test_keptDetailsLeaveWithTheCopies(data) {
        const view = start(data.tag);
        show(view, photo);
        view.feed.lookUp(photo);
        compare(facesOf(row(view)), "[]");

        change("edited=" + photo);
        refresh(view);
        useKept(view.feed);
        serverAnswers(view.feed);
        tryVerify(function() {
            const info = view.feed.info(photo);
            return info !== null && String(info.faces) === String(cut);
        });
        showAgain(view);
        compare(view.fader.shownFaces, cut);
    }
}
