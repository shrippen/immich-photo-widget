import QtQuick
import QtTest
import "../../contents/ui"
import "../../contents/ui/Kante"

// When, where and who on the photo, from the record of the fake server.
TestCase {
    id: test
    name: "PhotoCaption"
    when: windowShown
    width: 400
    height: 300
    visible: true

    readonly property string june: Qt.locale().standaloneMonthName(5) + " 2019"

    Component { id: captions; PhotoCaption { width: test.width } }
    Component { id: feeds; PhotoFeed {} }

    function i18n(text) {
        const args = Array.from(arguments).slice(1);
        return text.replace(/%(\d)/g, function(all, n) { return args[n - 1]; });
    }

    function i18np(one, many, count) {
        const args = Array.from(arguments).slice(2);
        return (count === 1 ? one : many).replace(/%(\d)/g, function(all, n) { return args[n - 1]; });
    }

    // Loaded: a feed starts over once after it is set up.
    function makeFeed(version, settings) {
        const feed = createTemporaryObject(feeds, test, Object.assign({
            serverUrl: "http://127.0.0.1:18283/" + version, apiKey: "key"
        }, settings || {}));
        tryVerify(function() { return feed.photos.length > 0; });
        return feed;
    }

    // How often the record of this photo was asked for.
    function asked(version, id) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", "http://127.0.0.1:18283/v4/api/requests", false);
        xhr.send();
        const path = "/" + version + "/api/assets/" + id;
        return JSON.parse(xhr.responseText).filter(function(p) { return p === path; }).length;
    }

    function textFor(version, id, changes) {
        const feed = makeFeed(version);
        const caption = createTemporaryObject(captions, test, changes || {});
        feed.lookUp(id);
        tryVerify(function() { return feed.info(id) !== null; });
        caption.info = feed.info(id);
        return caption.text;
    }

    function test_text_data() {
        const rows = [
            { id: "own", text: "Hamburg, " + june + " · Lina and Ruth" },
            { id: "noplace-1", text: june + " · Lina" },
            { id: "country-1", text: "Italy, " + june },
            // Half an hour before midnight stays in the old year, wherever this computer is.
            { id: "eve-1", text: "Hamburg, " + Qt.locale().standaloneMonthName(11) + " 2019" },
            { id: "four-1", text: "Hamburg, " + june + " · Lina, Ruth, Ben and 2 others" },
            { id: "unnamed-1", text: "Hamburg, " + june + " · Lina" },
            { id: "bare-1", text: "" }
        ];
        const all = [];
        for (const version of ["v2", "v3", "v4"]) {
            for (const row of rows) {
                all.push(Object.assign({ tag: version + " " + row.id, version: version }, row));
            }
        }
        return all;
    }

    function test_text(data) {
        compare(textFor(data.version, data.id), data.text);
    }

    function test_switchedOff() {
        compare(textFor("v4", "own", { showPeople: false }), "Hamburg, " + june);
        compare(textFor("v4", "own", { showDateAndPlace: false }), "Lina and Ruth");
        const off = { showDateAndPlace: false, showPeople: false };
        compare(textFor("v4", "own", off), "");
    }

    function test_album_data() {
        const all = [];
        for (const version of ["v2", "v3", "v4"]) {
            all.push({ tag: version, version: version, kind: "album", ids: ["shared"], from: " · from the album shared" });
            all.push({ tag: version + " mix", version: version, kind: "recent album", ids: ["album:shared"],
                       photo: "daughters", from: " · from the album shared" });
            // Recent brings it, too.
            all.push({ tag: version + " mix, twice", version: version, kind: "recent album", ids: ["album:shared"],
                       photo: "own", from: " · from the album shared" });
            all.push({ tag: version + " recent", version: version, kind: "recent", ids: [], from: "" });
        }
        return all;
    }

    // Where a photo comes from (QA round 2, Q2-14); the widget itself has no room for it.
    function test_album(data) {
        const feed = makeFeed(data.version, { kind: data.kind, ids: data.ids });
        const id = data.photo || "own";
        tryVerify(function() { return feed.photos.some(function(p) { return p.id === id; }); });
        feed.lookUp(id);
        tryVerify(function() { return feed.info(id) !== null; });
        const caption = createTemporaryObject(captions, test, { info: feed.info(id), showAlbum: true });
        compare(caption.text.includes("from the album"), data.from !== "");
        verify(caption.text.endsWith(data.from), caption.text);
        caption.showAlbum = false;
        verify(!caption.text.includes("album"));
    }

    // The album is said once, also of a new photo.
    function test_newWithAlbum() {
        const info = { taken: "2019-06-15T12:00:00", place: "", people: [], isNew: true, album: "Family" };
        const caption = createTemporaryObject(captions, test, { info: info, showAlbum: true });
        compare(caption.spoken, "New · " + june + " · from the album Family");
        caption.showAlbum = false;
        compare(caption.spoken, "New in album Family · " + june);
    }

    function test_threeNames() {
        const caption = createTemporaryObject(captions, test,
                                              { info: { taken: "", place: "", people: ["A", "B", "C"] } });
        compare(caption.text, "A, B and C");
        caption.info = { taken: "", place: "", people: ["A", "B", "C", "D"] };
        compare(caption.text, "A, B, C and 1 other");
        caption.info = null;
        verify(!caption.visible);
    }

    // Heart and text come from one answer, asked for once.
    function test_askedOnce() {
        const feed = makeFeed("v4");
        const before = asked("v4", "once-1");
        feed.lookUp("once-1");
        feed.lookUp("once-1");
        tryVerify(function() { return feed.info("once-1") !== null; });
        feed.lookUp("once-1");
        wait(100);

        compare(asked("v4", "once-1"), before + 1);
        compare(feed.isFavorite("once-1"), false);
    }

    // An answer that comes late belongs to its own photo only.
    function test_lateAnswer() {
        const feed = makeFeed("v4");
        feed.lookUp("tardy-1");
        compare(feed.info("tardy-1"), null);
        feed.lookUp("noplace-2");
        tryVerify(function() { return feed.info("noplace-2") !== null; });
        compare(feed.info("tardy-1"), null);

        tryVerify(function() { return feed.info("tardy-1") !== null; });
        compare(feed.info("noplace-2").place, "");
        compare(feed.info("tardy-1").place, "Hamburg");
    }

    // A change by hand is not undone by the record that was asked for before it.
    function test_lateHeart() {
        const feed = makeFeed("v4");
        feed.lookUp("tardy-2");
        feed.toggleFavorite("tardy-2", function() {});
        tryVerify(function() { return feed.info("tardy-2") !== null; });
        compare(feed.isFavorite("tardy-2"), true);
    }

    function change(query) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", "http://127.0.0.1:18283/v4/api/change?" + query, false);
        xhr.send();
    }

    function cleanup() {
        change("");
    }

    // A failed request is asked again after a pause, without the photo being shown anew.
    function test_asksAgain() {
        const feed = makeFeed("v4", { firstRetry: 200 });
        const before = asked("v4", "again-1");
        change("fail=500&once=1&only=again-1");
        feed.lookUp("again-1");
        tryVerify(function() { return feed.info("again-1") !== null; });
        compare(asked("v4", "again-1"), before + 2);
    }

    // While it keeps failing the pauses grow: at 0, 200 and 600 ms here.
    function test_pausesGrow() {
        const feed = makeFeed("v4", { firstRetry: 200 });
        const before = asked("v4", "again-2");
        change("fail=500&only=again-2");
        feed.lookUp("again-2");
        wait(100);
        compare(asked("v4", "again-2"), before + 1);
        wait(900);
        verify(asked("v4", "again-2") <= before + 3);
        verify(asked("v4", "again-2") >= before + 2);
    }

    // No answer at all ends as a failure, too.
    function test_noAnswer() {
        const feed = makeFeed("v4", { firstRetry: 100 });
        feed.patience = 50;
        change("fail=late&only=again-3");
        feed.lookUp("again-3");
        wait(300);
        compare(feed.info("again-3"), null);
        change("");
        feed.patience = 5000;
        tryVerify(function() { return feed.info("again-3") !== null; });
    }

    // The answer for a photo seen before must not end the retry for the one on screen.
    function test_lateOtherAnswer() {
        const feed = makeFeed("v4", { firstRetry: 1500 });
        change("fail=500&once=1&only=again-5");
        feed.lookUp("tardy-3");
        feed.lookUp("again-5");
        tryVerify(function() { return feed.info("tardy-3") !== null; });
        compare(feed.info("again-5"), null);
        tryVerify(function() { return feed.info("again-5") !== null; });
    }

    // A list that loaded says the server is there.
    function test_asksAfterList() {
        const feed = makeFeed("v4", { firstRetry: 100000 });
        const before = asked("v4", "again-4");
        change("fail=500&once=1&only=again-4");
        feed.lookUp("again-4");
        tryVerify(function() { return asked("v4", "again-4") === before + 1; });
        wait(100);
        feed.refresh();
        tryVerify(function() { return feed.info("again-4") !== null; });
    }

    // Above what takes room at the bottom.
    function test_bottomRoom() {
        const caption = createTemporaryObject(captions, test,
                                              { info: { taken: "", place: "Here", people: [] } });
        const label = findChild(caption, "caption");
        const low = caption.height - label.y - label.height;
        caption.bottomRoom = 50;
        tryVerify(function() { return caption.height - label.y - label.height === low + 50; });
    }

    Component {
        id: onPhotos
        Rectangle {
            width: test.width
            height: test.height
            PhotoCaption {
                objectName: "onPhoto"
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                info: ({ taken: "", place: "A rather long place name, ".repeat(3), people: [] })
            }
        }
    }

    function test_readable_data() {
        const rows = [];
        for (const photo of ["white", "yellow", "black"]) {
            for (const bottomRoom of [0, 50]) {
                rows.push({ tag: photo + " " + bottomRoom, photo: photo, bottomRoom: bottomRoom });
            }
        }
        return rows;
    }

    // Behind every line of the text the photo is shaded enough, whatever its colours.
    function test_readable(data) {
        const photo = createTemporaryObject(onPhotos, test, { color: data.photo });
        const caption = findChild(photo, "onPhoto");
        caption.bottomRoom = data.bottomRoom;
        const label = findChild(caption, "caption");
        tryVerify(function() {
            return caption.height === caption.implicitHeight
                && caption.height - label.y - label.height > data.bottomRoom;
        });
        verify(label.lineCount === 2);
        const picture = grabImage(photo);
        // Left of the text: the shade alone, without letters.
        for (let y = 0; y < label.height; ++y) {
            const behind = picture.pixel(1, caption.y + label.y + y);
            const ratio = KanteStyle.contrastOf(label.color, behind);
            verify(ratio >= 4.5, "line " + y + " " + behind + " " + ratio);
        }
    }
}
