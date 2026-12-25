import QtQuick
import QtTest
import "../../contents/ui"
import "../../contents/ui/ImmichApi.js" as API
import "../../contents/ui/Framing.js" as Framing

// Faces from the server to the cut of the photo on screen.
FeedCase {
    id: test
    name: "FramedPhoto"
    when: windowShown
    width: 400
    height: 300
    visible: true

    // The faces of "tall-…" of tests/fake_immich.py, in parts of the photo.
    readonly property var tall: [[0.25, 0.1, 0.75, 0.3], [0.1, 0.5, 0.3, 0.6]]

    // For the words of CompactPhoto.
    function i18n(text) {
        return text;
    }

    Component { id: feeds; PhotoFeed {} }
    Component { id: faders; PhotoFader { fadeDuration: 100 } }
    Component { id: spies; SignalSpy {} }
    Component { id: compacts; CompactPhoto { width: 40; height: 40 } }

    function makeFeed(version, key) {
        const url = server.replace("v4", version || "v4");
        const feed = createTemporaryObject(feeds, test, { serverUrl: url, apiKey: key || "key" });
        tryVerify(function() { return feed.photos.length > 0; });
        return feed;
    }

    function makeFader(feed, width, height) {
        return createTemporaryObject(faders, test, { feed: feed, width: width, height: height });
    }

    function framed(fader) {
        const found = [];
        for (const child of fader.children) {
            if (child.hasOwnProperty("isWhole") && String(child.source) !== "") {
                found.push(child);
            }
        }
        found.sort(function(a, b) { return b.z - a.z; });
        return found[0];
    }

    function read(version, assetId, faces) {
        const got = { photo: null };
        const url = server.replace("v4", version);
        API.readPhoto(url, "key", assetId, faces || API.Faces.ASK, function(err, photo) { got.photo = photo; });
        until(function() { return got.photo !== null; });
        return got.photo;
    }

    function asked(part) {
        return requests().filter(function(path) { return path.includes(part); }).length;
    }

    function test_facesOfEveryVersion_data() {
        return [{ tag: "v2", own: 0 }, { tag: "v3", own: 1 }, { tag: "v4", own: 1 }];
    }

    function test_facesOfEveryVersion(data) {
        const before = asked("/faces?id=tall-" + data.tag);
        compare(read(data.tag, "tall-" + data.tag).info.faces, tall);
        compare(asked("/faces?id=tall-" + data.tag) - before, data.own);
    }

    function test_editedFaces_data() {
        return [{ tag: "v2" }, { tag: "v3" }, { tag: "v4" }];
    }

    // The boxes are of the edited picture, the one shown.
    function test_editedFaces(data) {
        compare(read(data.tag, "edited-" + data.tag).info.faces, [[0.25, 0.1, 0.5, 0.5]]);
    }

    function test_refusedFacesKeepTheRest() {
        change("fail=403&only=faces");
        const got = read("v4", "tall-refused");
        compare(got.info.faces, undefined);
        compare(got.info.place, "Hamburg");
        verify(got.refusedFaces);
    }

    function test_failedFacesAreLeftOut() {
        change("fail=500&only=faces");
        const got = read("v4", "tall-failed");
        compare(got.info.faces, undefined);
        compare(got.info.place, "Hamburg");
        verify(!got.refusedFaces);
    }

    // The next showing asks again.
    function test_failedFacesAreAskedAnew() {
        const fader = makeFader(makeFeed(), 200, 250);
        change("fail=500&only=faces&once=1");
        fader.show("tall-again");
        tryCompare(fader, "shownId", "tall-again");
        compare(fader.shownFaces, []);
        fader.show("tall-other");
        tryCompare(fader, "shownId", "tall-other");
        fader.show("tall-again");
        tryCompare(fader, "shownId", "tall-again");
        compare(fader.shownFaces, tall);
    }

    // A key without the right is not asked again for every photo.
    function test_refusedFacesAreNotAskedAgain() {
        const feed = makeFeed();
        change("fail=403&only=faces");
        feed.askAbout("tall-first");
        tryVerify(function() { return feed.info("tall-first") !== null; });
        const before = asked("/faces?");
        feed.askAbout("tall-second");
        tryVerify(function() { return feed.info("tall-second") !== null; });
        compare(asked("/faces?"), before);
    }

    // Without the right, photos looked up are not asked about again; the next list asks anew.
    function test_rightGivenLaterCounts() {
        const feed = makeFeed();
        const got = { faces: null };
        const ask = function() {
            got.faces = null;
            feed.askFaces("tall-late", function(faces) { got.faces = faces; });
            tryVerify(function() { return got.faces !== null; });
            return got.faces;
        };
        change("fail=403&only=faces");
        // On screen, so a new list does not forget what is known of it.
        feed.lookUp("tall-late");
        compare(ask(), []);
        const before = asked("tall-late");
        compare(ask(), []);
        compare(asked("tall-late"), before);

        change("");
        const spy = createTemporaryObject(spies, test, { target: feed, signalName: "refreshed" });
        feed.refresh();
        tryCompare(spy, "count", 1);
        compare(ask(), tall);
    }

    function test_cutIsSetBeforeThePhotoShows_data() {
        return [{ tag: "v2" }, { tag: "v4" }];
    }

    function test_cutIsSetBeforeThePhotoShows(data) {
        const fader = makeFader(makeFeed(data.tag), 200, 250);
        fader.show("tall-cut");
        tryCompare(fader, "shownId", "tall-cut");
        compare(fader.shownFaces, tall);
        compare(framed(fader).faces, tall);
        compare(framed(fader).isWhole, false);
    }

    // A slow record does not hold the photo, and its faces move nothing any more.
    function test_slowFacesDoNotHoldThePhoto() {
        const feed = makeFeed();
        const fader = makeFader(feed, 200, 250);
        fader.framingWait = 50;
        fader.show("tardy-one");
        tryCompare(fader, "shownId", "tardy-one");
        compare(feed.info("tardy-one"), null);
        tryVerify(function() { return feed.info("tardy-one") !== null; });
        compare(fader.shownFaces, []);
    }

    function test_failedLookUpDoesNotHoldThePhoto() {
        const feed = makeFeed();
        const fader = makeFader(feed, 200, 250);
        fader.framingWait = 60000;
        // The picture's request may reach the server first: held back until the look-up took the
        // failure, which ends the hold.
        change("fail=500&only=tall-broken&once=1&hold=assets/tall-broken/");
        feed.askAbout("tall-broken");
        fader.show("tall-broken");
        tryCompare(fader, "shownId", "tall-broken");
    }

    // With no photo below, one that waits for its faces would show cut in the middle and jump.
    function test_waitingPhotoIsNotSeen() {
        const fader = makeFader(makeFeed(), 200, 250);
        change("slow_record=1");
        fader.show("tall-flash");
        tryVerify(function() { return framed(fader) && framed(fader).status === Image.Ready; });
        compare(fader.shownId, "");
        compare(framed(fader).opacity, 0);
        tryCompare(fader, "isCovering", true);
        compare(framed(fader).opacity, 1);
    }

    function test_tallPhotoOnAWideAreaIsWhole() {
        const fader = makeFader(makeFeed(), 400, 250);
        fader.show("tall-wide");
        tryCompare(fader, "shownId", "tall-wide");
        const picture = framed(fader);
        compare(picture.isWhole, true);
        verify(findChild(picture, "backdrop") !== null);
        const image = findChild(picture, "picture");
        fuzzyCompare(image.width, 125, 0.5);
        fuzzyCompare(image.height, 250, 0.5);
    }

    // Another size is cut anew at once, without a fade.
    function test_resizeCutsAnew() {
        const fader = makeFader(makeFeed(), 400, 250);
        fader.show("tall-resized");
        tryCompare(fader, "shownId", "tall-resized");
        tryCompare(fader, "isCovering", true);
        const spy = createTemporaryObject(spies, test, { target: fader, signalName: "shown" });
        fader.width = 200;
        const picture = framed(fader);
        compare(picture.isWhole, false);
        compare(picture.opacity, 1);
        // The loader deletes it a moment later.
        tryVerify(function() { return findChild(picture, "backdrop") === null; });
        compare(spy.count, 0);
    }

    // The server is away: the kept photo is cut as before.
    function test_keptPhotoBringsItsFaces() {
        const changes = { serverUrl: server, apiKey: "key", kind: "favorites", widgetId: "framing-kept" };
        const first = createTemporaryObject(feeds, test, changes);
        tryVerify(function() { return first.photos.length > 0; });
        const shown = makeFader(first, 200, 250);
        shown.show("tall-kept");
        tryCompare(shown, "shownId", "tall-kept");
        // Until it is written.
        wait(1300);
        shown.destroy();
        first.destroy();

        change("fail=drop");
        const feed = createTemporaryObject(feeds, test, changes);
        tryVerify(function() { return feed.showsKept(); });
        const fader = makeFader(feed, 200, 250);
        fader.show("tall-kept");
        tryCompare(fader, "shownId", "tall-kept");
        compare(fader.shownFaces, tall);
    }

    // The panel cuts around the faces, also where a large widget would show the whole photo.
    function test_panelPhotoIsCutAroundFaces() {
        const fader = makeFader(makeFeed(), 200, 250);
        fader.show("tall-panel");
        tryCompare(fader, "shownId", "tall-panel");
        const compact = createTemporaryObject(compacts, test,
            { photo: fader.shownSource, faces: [[0.4, 0.0, 0.6, 0.1]] });
        const picture = findChild(compact, "picture");
        tryVerify(function() { return picture.status === Image.Ready && picture.height > picture.parent.height; });
        verify(picture.y > -1);
        compare(picture.parent.isWhole, false);
    }

    // Too small for a backdrop.
    function test_smallWidgetOnlyCuts() {
        const fader = makeFader(makeFeed(), 160, 90);
        fader.show("tall-small");
        tryCompare(fader, "shownId", "tall-small");
        compare(framed(fader).isWhole, false);
    }
}
