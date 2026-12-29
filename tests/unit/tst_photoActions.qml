import QtQuick
import QtTest
import "../../contents/ui"
import "../../contents/ui/ErrorKinds.js" as Errors
import "../../contents/ui/DailyStore.js" as Store
import "../../contents/ui/ImmichApi.js" as API

// Pause, the bar, the menu, favorites and hidden photos.
TestCase {
    id: test
    name: "PhotoActions"
    when: windowShown
    width: 300
    height: 200
    visible: true

    readonly property string run: String(Date.now())

    // As Plasmoid.configuration.
    Component {
        id: configs
        QtObject {
            property var hiddenPhotos: []
            property bool showDateAndPlace: false
            property bool showPeople: false
        }
    }
    Component { id: feeds; PhotoFeed {} }
    Component { id: fakeFeeds; FakeFeed {} }
    Component { id: slideshows; SlideshowView { anchors.fill: parent; intervalSeconds: 3600 } }
    Component { id: dailies; DailyPhotoView { anchors.fill: parent } }
    Component { id: actionSets; PhotoActions {} }
    Component { id: menus; PhotoMenu {} }
    Component { id: overlays; PhotoControls { anchors.fill: parent } }
    Component { id: spies; SignalSpy {} }
    Component { id: layers; PhotoOverlay {} }

    function i18n(text) {
        const args = Array.from(arguments).slice(1);
        return (text).replace(/%(\d)/g, function(all, n) { return args[n - 1]; });
    }

    function i18np(one, many, count) {
        return (count === 1 ? one : many).replace("%1", count);
    }

    // Goes first: what it looks at must still be there.
    property Item overlay: null

    function cleanup() {
        if (overlay) {
            overlay.destroy();
            wait(0);
        }
        change("");
    }

    function change(query) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", "http://127.0.0.1:18283/v4/api/change?" + query, false);
        xhr.send();
    }

    // A widget with a slideshow over these photos.
    function start(ids) {
        const feed = createTemporaryObject(fakeFeeds, test);
        const settings = createTemporaryObject(configs, test);
        feed.hidden = Qt.binding(function() { return settings.hiddenPhotos; });
        const all = ids.map(function(id) { return { id: id }; });
        feed.photos = Qt.binding(function() {
            return all.filter(function(p) { return !settings.hiddenPhotos.includes(p.id); });
        });
        const view = createTemporaryObject(slideshows, test, { feed: feed });
        return { feed: feed, view: view, settings: settings };
    }

    // The same with the real feed against the fake server.
    function connectTo(version, extra, viewType, hidden) {
        const settings = createTemporaryObject(configs, test, { hiddenPhotos: hidden || [] });
        const feed = createTemporaryObject(feeds, test, Object.assign({
            serverUrl: "http://127.0.0.1:18283/" + version, apiKey: "key"
        }, extra || {}));
        feed.hidden = Qt.binding(function() { return settings.hiddenPhotos; });
        const view = createTemporaryObject(viewType || slideshows, test, viewType === dailies
            ? { feed: feed, widgetId: run + version + Math.random(), sourceId: feed.chosenSource }
            : { feed: feed });
        const actions = createTemporaryObject(actionSets, test,
                                              { feed: feed, settings: settings, view: view });
        const notices = createTemporaryObject(spies, test, { target: actions, signalName: "noticed" });
        return { feed: feed, view: view, settings: settings, actions: actions, notices: notices };
    }

    function ids(feed) {
        return feed.photos.map(function(p) { return p.id; });
    }

    // What the server says about a photo.
    function serverMark(version, id) {
        let answer;
        API.readFavorite("http://127.0.0.1:18283/" + version, "key", id, function(err, mark) {
            answer = mark;
        });
        tryVerify(function() { return answer !== undefined; });
        return answer;
    }

    function test_pauseHolds() {
        const s = start(["one", "two", "three"]);
        s.view.intervalSeconds = 1;
        tryCompare(s.view, "shownId", "one");
        s.view.togglePause();
        wait(1300);
        compare(s.view.shownId, "one");

        // Next and back work, and the photo stays.
        s.view.advance();
        tryCompare(s.view, "shownId", "two");
        wait(1300);
        compare(s.view.shownId, "two");
        s.view.goBack();
        tryCompare(s.view, "shownId", "one");

        s.view.togglePause();
        tryCompare(s.view, "shownId", "two", 2500);
    }

    function test_favorite_data() {
        return [{ tag: "v2" }, { tag: "v3" }, { tag: "v4" }];
    }

    function test_favorite(data) {
        const s = connectTo(data.tag);
        tryCompare(s.view, "shownId", "own");
        compare(s.actions.isFavorite, false);

        s.actions.toggleFavorite();
        compare(s.actions.isFavorite, true);
        tryVerify(function() { return Object.keys(s.feed._records._changing).length === 0; });
        compare(s.actions.isFavorite, true);
        compare(serverMark(data.tag, "own"), true);

        s.actions.toggleFavorite();
        compare(s.actions.isFavorite, false);
        tryVerify(function() { return Object.keys(s.feed._records._changing).length === 0; });
        compare(serverMark(data.tag, "own"), false);
        compare(s.notices.count, 0);
    }

    function test_favoriteFromList() {
        const s = connectTo("v4", { kind: "favorites" });
        tryVerify(function() { return s.view.shownId !== ""; });
        compare(s.actions.isFavorite, true);
    }

    function test_withoutRight_data() {
        return test_favorite_data();
    }

    function test_withoutRight(data) {
        const s = connectTo(data.tag, { apiKey: "key-read-only" });
        tryCompare(s.view, "shownId", "own");

        s.actions.toggleFavorite();
        compare(s.actions.isFavorite, true);
        tryCompare(s.notices, "count", 1);
        compare(s.notices.signalArguments[0][0], PhotoActions.Notice.NOT_ALLOWED);
        compare(s.actions.isFavorite, false);
        // The photos stay.
        compare(s.feed.error, Errors.ErrorKind.NONE);
    }

    function test_othersPhoto_data() {
        return test_favorite_data();
    }

    // In a shared album: "try again later" would never help.
    function test_othersPhoto(data) {
        const s = connectTo(data.tag, { kind: "album", ids: ["shared"] });
        overlay = overlays.createObject(test, { actions: s.actions });
        tryCompare(s.view, "shownId", "own");
        s.view.advance();
        tryCompare(s.view, "shownId", "daughters");

        s.actions.toggleFavorite();
        tryCompare(s.notices, "count", 1);
        compare(findChild(overlay, "noticeText").text, "Only your own photos can be favorites.");
        compare(s.actions.isFavorite, false);
    }

    // A photo that is gone is not somebody else's.
    function test_goneFavorite() {
        const s = connectTo("v4");
        tryCompare(s.view, "shownId", "own");
        let failed;
        s.feed.toggleFavorite("missing-one", function(err) { failed = err; });
        tryVerify(function() { return failed !== undefined; });
        compare(failed.kind, Errors.ErrorKind.GONE);
    }

    // A deleted photo must not be taken for a server without PATCH, and then changed.
    function test_deletedPhotoFavorite() {
        let failed;
        API.setFavorite("http://127.0.0.1:18283/v4", "key", "missing-one", API.Favorite.YES,
                        function(err) { failed = err; });
        tryVerify(function() { return failed !== undefined; });
        compare(failed.status, 400);
    }

    function test_hideShowsNext() {
        const s = start(["one", "two", "three"]);
        const actions = createTemporaryObject(actionSets, test,
                                              { feed: s.feed, settings: s.settings, view: s.view });
        tryCompare(s.view, "shownId", "one");
        s.view.advance();
        tryCompare(s.view, "shownId", "two");

        actions.hide();
        // Gone at once.
        compare(s.view.shownId, "");
        tryCompare(s.view, "shownId", "three");
        compare(s.settings.hiddenPhotos, ["two"]);
        s.view.advance();
        tryCompare(s.view, "shownId", "one");
        s.view.advance();
        tryCompare(s.view, "shownId", "three");

        actions.undo();
        tryCompare(s.view, "shownId", "two");
        compare(s.settings.hiddenPhotos.length, 0);
        s.view.advance();
        tryCompare(s.view, "shownId", "three");
    }

    function test_hiddenStaysAway() {
        const s = connectTo("v4", {}, slideshows, ["own"]);
        tryCompare(s.view, "shownId", "other-album");
        compare(ids(s.feed), ["other-album"]);
        s.feed.reload();
        tryCompare(s.view, "shownId", "other-album");
        compare(ids(s.feed), ["other-album"]);
    }

    // The text on the photo is the one of the photo on screen, and stays above the bar.
    function test_caption() {
        const s = connectTo("v4");
        s.settings.showDateAndPlace = true;
        overlay = createTemporaryObject(overlays, test, { actions: s.actions });
        tryCompare(s.view, "shownId", "own");
        const label = findChild(overlay, "caption");
        tryVerify(function() { return label.text !== ""; });
        const favorite = findChild(overlay, "favorite");

        mouseMove(overlay, overlay.width / 2, 5);
        tryVerify(function() {
            return label.mapToItem(overlay, 0, label.height).y <= favorite.mapToItem(overlay, 0, 0).y;
        });
    }

    function test_allHidden() {
        const s = connectTo("v4");
        tryCompare(s.view, "shownId", "own");
        s.actions.hide();
        tryCompare(s.view, "shownId", "other-album");
        s.actions.hide();
        tryCompare(s.feed, "allHidden", true);
        compare(s.view.shownId, "");
        compare(s.actions.hasPhoto, false);

        s.actions.undo();
        tryCompare(s.view, "shownId", "other-album");
        s.actions.showHidden();
        compare(ids(s.feed).length, 2);
    }

    // Further pages are read while everything read so far is hidden.
    function test_hiddenFirstPage() {
        const first = [];
        for (let i = 0; i < 250; i++) {
            first.push("favorite-" + String(i).padStart(4, "0"));
        }
        const s = connectTo("v4", { kind: "favorites", useAll: true }, slideshows, first);
        tryCompare(s.view, "shownId", "favorite-0250");
    }

    function test_hideDailyPhoto() {
        const s = connectTo("v4", {}, dailies);
        tryVerify(function() { return s.view.shownId !== ""; });
        const first = s.view.shownId;
        compare(s.actions.canBrowse, false);

        s.actions.hide();
        tryVerify(function() { return s.view.shownId !== "" && s.view.shownId !== first; });
        s.view.update();
        verify(s.view.shownId !== first);

        s.actions.undo();
        tryCompare(s.view, "shownId", first);
        s.view.update();
        compare(s.view.shownId, first);
    }

    // The stored photo of the day was hidden elsewhere, e.g. in the slideshow.
    function test_storedPhotoHidden() {
        Store.save(run + "stored", "recent", Store.dayOf(new Date(), 0), "a1");
        const feed = createTemporaryObject(fakeFeeds, test);
        feed.hidden = ["a1"];
        feed.list(["a2"]);
        const view = createTemporaryObject(dailies, test,
                                           { feed: feed, widgetId: run + "stored", sourceId: "recent" });
        tryCompare(view, "shownId", "a2");
        compare(feed.asked, ["a2"]);
    }

    function entries(menu) {
        const out = [];
        for (let i = 0; i < menu.entries.length; i++) {
            const entry = menu.entries[i];
            if (entry.visible && !entry.isSeparator) {
                out.push(entry.text);
            }
        }
        return out;
    }

    function test_menu() {
        const s = connectTo("v4");
        const menu = createTemporaryObject(menus, test, { actions: s.actions });
        tryCompare(s.view, "shownId", "own");
        compare(entries(menu), ["View large", "Next photo", "Pause", "Add to favorites", "Don't show this photo again",
                                "Choose photos…"]);
        s.actions.togglePause();
        compare(entries(menu)[2], "Resume");
        s.actions.hide();
        tryCompare(s.view, "shownId", "other-album");
        compare(entries(menu), ["View large", "Add to favorites", "Don't show this photo again",
                                "Show hidden photos again",
                                "Choose photos…"]);
        s.actions.hide();
        tryCompare(s.view, "shownId", "");
        compare(entries(menu), ["Show hidden photos again", "Choose photos…"]);
    }

    function trigger(menu, text) {
        Array.from(menu.entries).find(function(a) { return a.text === text; }).trigger();
    }

    // The slideshow went on under the open menu (QA round 1, Q1-01).
    function test_menuMeansItsPhoto() {
        const s = connectTo("v4", { photoCount: 5 });
        const menu = createTemporaryObject(menus, test, { actions: s.actions });
        tryCompare(s.view, "shownId", "own");
        menu.aim.open();
        s.view.advance();
        tryCompare(s.view, "shownId", "other-album");

        trigger(menu, "Add to favorites");
        tryVerify(function() { return s.feed.isFavorite("own"); });
        verify(!s.feed.isFavorite("other-album"));
        tryVerify(function() { return serverMark("v4", "own"); });
    }

    function test_menuHidesItsPhoto() {
        const s = connectTo("v4");
        const menu = createTemporaryObject(menus, test, { actions: s.actions });
        tryCompare(s.view, "shownId", "own");
        menu.aim.open();
        s.view.advance();
        tryCompare(s.view, "shownId", "other-album");

        trigger(menu, "Don't show this photo again");
        compare(s.settings.hiddenPhotos, ["own"]);
        compare(s.view.shownId, "other-album");
    }

    // A turn came due under the menu: what was chosen is seen on its photo first.
    function test_menuKeepsItsPhoto_data() {
        return [{ tag: "large", text: "View large" }, { tag: "favorite", text: "Add to favorites" }];
    }

    function test_menuKeepsItsPhoto(data) {
        const s = connectTo("v4");
        const menu = createTemporaryObject(menus, test, { actions: s.actions });
        s.view.isResting = Qt.binding(function() { return menu.aim.isHolding; });
        tryCompare(s.view, "shownId", "own");
        menu.aim.open();
        s.view.intervalSeconds = 1;
        tryVerify(function() { return s.view._isDue; });

        trigger(menu, data.text);
        wait(500);
        compare(s.view.shownId, "own");
        tryCompare(s.view, "shownId", "other-album");
    }

    // Opened before the first photo came: the entries are about the one that comes.
    function test_menuBeforeThePhoto() {
        const s = connectTo("v4", { kind: "favorites" });
        const menu = createTemporaryObject(menus, test, { actions: s.actions });
        compare(s.actions.photoId, "");
        menu.aim.open();
        tryVerify(function() { return s.actions.isFavorite; });
        verify(menu.aim.isFavorite);
    }

    // The photo stays while the menu is read, but not for good: Plasma does not tell when a menu closes.
    function test_menuHoldsThePhoto() {
        const s = connectTo("v4");
        const menu = createTemporaryObject(menus, test, { actions: s.actions });
        tryCompare(s.view, "shownId", "own");
        verify(!menu.aim.isHolding);

        menu.aim.open();
        verify(menu.aim.isHolding);
        trigger(menu, "Pause");
        verify(!menu.aim.isHolding);

        menu.aim.holdTime = 50;
        menu.aim.open();
        tryCompare(menu.aim, "isHolding", false);
    }

    function test_menuFavorite() {
        const s = connectTo("v4", { kind: "favorites" });
        const menu = createTemporaryObject(menus, test, { actions: s.actions });
        tryVerify(function() { return s.view.shownId !== ""; });
        compare(entries(menu)[3], "Remove from favorites");
    }

    function test_menuDaily() {
        const s = connectTo("v4", {}, dailies);
        const menu = createTemporaryObject(menus, test, { actions: s.actions });
        tryVerify(function() { return s.view.shownId !== ""; });
        compare(entries(menu), ["View large", "Add to favorites", "Don't show this photo again",
                                "Choose photos…"]);
    }

    function shownButtons(overlay) {
        return ["back", "pause", "next", "favorite"].filter(function(name) {
            const button = findChild(overlay, name);
            return button.visible;
        });
    }

    function test_bar() {
        const s = connectTo("v4");
        overlay = overlays.createObject(test, { actions: s.actions });
        tryCompare(s.view, "shownId", "own");
        compare(shownButtons(overlay), ["back", "pause", "next", "favorite"]);
        const bar = findChild(overlay, "back").parent.parent;
        mouseMove(test, 1, 1);
        mouseMove(overlay, overlay.width / 2, overlay.height / 2);
        tryCompare(bar, "opacity", 1);

        const pause = findChild(overlay, "pause");
        mouseClick(pause);
        compare(s.view.paused, true);
        verify(!pause.activeFocus);

        // Keyboard: the bar stays without the mouse, and Return presses.
        const favorite = findChild(overlay, "favorite");
        favorite.forceActiveFocus(Qt.TabFocusReason);
        verify(bar.isShown);
        keyClick(Qt.Key_Return);
        compare(s.actions.isFavorite, true);
        compare(favorite.text, "Remove from favorites");
        compare(favorite.Accessible.name, favorite.text);
        compare(favorite.icon.name, "love");
        tryVerify(function() { return Object.keys(s.feed._records._changing).length === 0; });
        keyClick(Qt.Key_Space);
        compare(favorite.text, "Add to favorites");
        compare(favorite.icon.name, "love-symbolic");

        overlay.anchors.fill = undefined;
        overlay.width = 3 * bar.buttonSize + 30;
        compare(shownButtons(overlay), ["back", "pause", "next"]);
        overlay.width = 2 * bar.buttonSize + 30;
        compare(shownButtons(overlay), ["back", "next"]);
    }

    function test_barDaily() {
        const s = connectTo("v4", {}, dailies);
        overlay = overlays.createObject(test, { actions: s.actions });
        tryVerify(function() { return s.view.shownId !== ""; });
        compare(shownButtons(overlay), ["favorite"]);
    }

    function test_noticeAndUndo() {
        const s = connectTo("v4");
        overlay = overlays.createObject(test, { actions: s.actions });
        tryCompare(s.view, "shownId", "own");
        const undo = findChild(overlay, "noticeButton");
        const text = findChild(overlay, "noticeText");
        compare(findChild(overlay, "notice").visible, false);

        s.actions.hide();
        compare(text.text, "This photo is no longer shown.");
        verify(undo.visible);
        tryCompare(s.view, "shownId", "other-album");
        mouseClick(undo);
        tryCompare(s.view, "shownId", "own");
        compare(findChild(overlay, "notice").visible, false);

        const note = findChild(overlay, "notice");
        note.duration = 100;
        s.actions.noticed(PhotoActions.Notice.FAILED);
        compare(text.text, "That did not work. Please try again later.");
        verify(!undo.visible);
        mouseMove(test, 1, test.height - 1);
        tryCompare(note, "visible", false);
    }

    function test_noticeFits_data() {
        const out = [];
        for (const size of [[80, 80], [150, 110], [240, 180], [480, 320]]) {
            for (const notice of [PhotoActions.Notice.HIDDEN, PhotoActions.Notice.NOT_OWN]) {
                const tag = size.join("x") + (notice === PhotoActions.Notice.HIDDEN ? " undo" : " text");
                out.push({ tag: tag, width: size[0], height: size[1], notice: notice });
            }
        }
        return out;
    }

    // Whether all of item lies on the area.
    function liesIn(item, area) {
        const at = item.mapToItem(area, 0, 0);
        return at.x >= 0 && at.y >= 0 && at.x + item.width <= area.width + 0.5
            && at.y + item.height <= area.height + 0.5;
    }

    function test_noticeFits(data) {
        const s = connectTo("v4");
        overlay = overlays.createObject(test, { actions: s.actions });
        overlay.anchors.fill = undefined;
        overlay.width = data.width;
        overlay.height = data.height;
        tryCompare(s.view, "shownId", "own");

        s.actions.noticed(data.notice);
        const undo = findChild(overlay, "noticeButton");
        const words = findChild(overlay, "noticeText").text;
        const note = findChild(overlay, "notice");
        const bar = findChild(overlay, "back").parent.parent;
        wait(50);
        // In Kante's callout or the tight form; null where only the button is left.
        const text = labelIn(note, words);
        verify(liesIn(note, overlay), "note " + [note.x, note.y, note.width, note.height]);
        for (const item of [text, undo]) {
            verify(!item || !item.visible || liesIn(item, note), "outside the note");
        }
        verify(!bar.visible || note.y + note.height <= bar.y, "covers the bar");

        const isUndo = data.notice === PhotoActions.Notice.HIDDEN;
        compare(undo.visible, isUndo);
        if (isUndo) {
            compare(undo.Accessible.name, "Undo");
        }
        verify(isUndo || text !== null);
        if (isUndo && text) {
            const button = undo.mapToItem(text, 0, 0);
            const apart = button.x >= text.width || button.y >= text.height;
            verify(apart, "button on the text");
        }
        // Room for everything: nothing is left out or cut, and the bar stays.
        if (data.width >= 480) {
            verify(text !== null && !text.truncated && bar.visible);
        }
    }

    function test_pauseCatchesUp_data() {
        return [{ tag: "hide" }, { tag: "next" }];
    }

    // A pause holds the change of photos, not the fetching of a missing one.
    function test_pauseCatchesUp(data) {
        // Enough photos, so that the view gives up instead of coming round to the one shown.
        const s = connectTo("v4", { kind: "favorites" });
        s.view.intervalSeconds = 1;
        tryCompare(s.view, "shownId", "favorite-0000");
        s.view.togglePause();
        change("fail=503");
        if (data.tag === "hide") {
            s.actions.hide();
        } else {
            s.view.advance();
        }
        tryCompare(s.feed, "photoError", Errors.ErrorKind.SERVER);

        change("");
        tryCompare(s.feed, "photoError", Errors.ErrorKind.NONE, 3000);
        verify(s.view.shownId !== "");
        compare(s.view.paused, true);
        const shown = s.view.shownId;
        wait(1300);
        compare(s.view.shownId, shown);
    }

    // The answer to the question asked first is older than the change made since.
    function test_lookUpKeepsChange() {
        change("slow_record=1");
        const s = connectTo("v4");
        tryCompare(s.view, "shownId", "own");
        let done;
        s.feed.lookUp("unlisted");
        s.feed.toggleFavorite("unlisted", function(err) { done = err; });
        tryVerify(function() { return done !== undefined; });
        wait(500);
        compare(s.feed.isFavorite("unlisted"), true);
    }

    // The widget as main.qml lays it: bar and notes below the message.
    function layered(size) {
        const s = connectTo("v4");
        overlay = layers.createObject(test, { actions: s.actions, width: size[0], height: size[1] });
        overlay.problem = Qt.binding(function() {
            return s.feed.allHidden ? Errors.ErrorKind.ALL_HIDDEN : Errors.ErrorKind.NONE;
        });
        overlay.hasPhoto = Qt.binding(function() { return s.view.shownId !== ""; });
        tryCompare(s.view, "shownId", "own");
        return s;
    }

    function textIn(item, text) {
        if (item.text === text && item.visible) {
            return item;
        }
        for (const child of item.children) {
            const found = textIn(child, text);
            if (found) {
                return found;
            }
        }
        return null;
    }

    // The visible Text with these words; a callout carries them, too.
    function labelIn(item, text) {
        if (item.text === text && item.visible && item.truncated !== undefined) {
            return item;
        }
        for (const child of item.children) {
            const found = labelIn(child, text);
            if (found) {
                return found;
            }
        }
        return null;
    }

    function test_allHiddenMessage_data() {
        return [{ tag: "150x110", size: [150, 110] }, { tag: "480x320", size: [480, 320] }];
    }

    function test_allHiddenMessage(data) {
        const s = layered(data.size);
        s.actions.hide();
        tryCompare(s.view, "shownId", "other-album");
        s.actions.hide();
        tryCompare(s.feed, "allHidden", true);

        // "Undo" first: the message waits.
        const note = findChild(overlay, "noticeButton");
        verify(note.visible);
        const button = findChild(overlay, "button");
        compare(button.visible, false);
        findChild(overlay, "notice").duration = 100;
        s.actions.noticed(PhotoActions.Notice.HIDDEN);

        // Which of heading and sentence has room depends on the font: one of them does.
        tryCompare(button, "visible", true);
        compare(button.text, "Show hidden photos again");
        tryVerify(function() { return liesIn(button, overlay); });
        compare(button.parent.Accessible.name,
                "All photos hidden. You hid every photo here. The button shows them again.");
        verify(findChild(overlay, "heading").visible || findChild(overlay, "sentence").visible);
        mouseClick(button);
        tryVerify(function() { return s.view.shownId !== ""; });
        compare(s.settings.hiddenPhotos.length, 0);
    }

    function test_permissionNotice_data() {
        return [{ tag: "80x80", size: [80, 80], takesThere: false },
                { tag: "150x110", size: [150, 110], takesThere: false },
                { tag: "480x320", size: [480, 320], takesThere: true }];
    }

    // It says where to look, and takes there where both fit; else the sentence is worth more.
    function test_permissionNotice(data) {
        const s = layered(data.size);
        const asked = createTemporaryObject(spies, test, { target: s.actions, signalName: "settingsRequested" });
        s.actions.noticed(PhotoActions.Notice.NOT_ALLOWED);
        const button = findChild(overlay, "noticeButton");
        const text = findChild(overlay, "noticeText");
        compare(text.Accessible.name,
                "Your key may not change photos. The settings show which permission is missing.");
        wait(50);
        const seen = labelIn(findChild(overlay, "notice"), text.text);
        verify(seen !== null);
        verify(liesIn(findChild(overlay, "notice"), overlay));
        compare(button.visible, data.takesThere);
        if (!data.takesThere) {
            return;
        }
        verify(!seen.truncated);
        compare(button.Accessible.name, "Open settings");

        mouseClick(button);
        compare(asked.count, 1);
        compare(findChild(overlay, "notice").visible, false);
        compare(s.settings.hiddenPhotos.length, 0);
    }

    function tap(item) {
        const touch = touchEvent(overlay);
        touch.press(0, item).commit();
        touch.release(0, item).commit();
    }

    // A finger does not point: it must not press what nobody sees.
    function test_touchOnHiddenBar() {
        const s = connectTo("v4");
        overlay = overlays.createObject(test, { actions: s.actions });
        tryCompare(s.view, "shownId", "own");
        const pause = findChild(overlay, "pause");
        const bar = pause.parent.parent;
        mouseMove(test, -10, -10);
        tryCompare(bar, "opacity", 0);
        // A touch finds only what has been drawn.
        verify(waitForRendering(overlay));

        tap(pause);
        compare(s.view.paused, false);
        verify(bar.isShown);
        tryCompare(bar, "opacity", 1);
        tap(pause);
        compare(s.view.paused, true);

        // It leaves by itself; a tap beside it brings it back.
        bar.revealTime = 100;
        tap(pause);
        tryCompare(bar, "opacity", 0);
        tap(overlay);
        verify(bar.isShown);
    }

    // A tap on a button is use of the bar: it stays for another while. Seen on the timer of the
    // bar, so that no load on the computer changes the outcome.
    function test_touchKeepsBar() {
        const s = connectTo("v4");
        overlay = overlays.createObject(test, { actions: s.actions });
        tryCompare(s.view, "shownId", "own");
        const pause = findChild(overlay, "pause");
        const bar = pause.parent.parent;
        mouseMove(test, -10, -10);
        tryCompare(bar, "opacity", 0);
        verify(waitForRendering(overlay));

        // Never runs out while the test runs.
        bar.revealTime = 3600000;
        const timer = Array.from(bar.data).find(function(o) { return o.interval === bar.revealTime; });
        tap(pause);
        verify(timer.running);
        tryCompare(bar, "opacity", 1);

        const turns = createTemporaryObject(spies, test, { target: timer, signalName: "runningChanged" });
        tap(pause);
        compare(s.view.paused, true);
        // Stopped and started again.
        compare(turns.count, 2);
        verify(timer.running);
    }

    // Without asset.read the photo of the day stays: the refusal says nothing about it.
    function test_dailyNoRightToRead() {
        const s = connectTo("v4", { refreshSeconds: 1 }, dailies);
        tryVerify(function() { return s.view.shownId !== "" && s.feed.photos.length > 1; });
        const shown = s.view.shownId;
        change("forbidden=" + shown);

        for (let turn = 0; turn < 2; turn++) {
            // The next check is due after the refresh time.
            wait(1100);
            s.view.update();
            wait(200);
            compare(s.view.shownId, shown);
        }
    }

    function test_cornerNoteAboveBar_data() {
        return [{ tag: "80x80", size: [80, 80], room: false }, { tag: "300x200", size: [300, 200], room: true }];
    }

    function test_cornerNoteAboveBar(data) {
        const s = layered(data.size);
        overlay.problem = Errors.ErrorKind.UNREACHABLE;
        const bar = findChild(overlay, "back").parent.parent;
        // By name: a small widget shows its icon only.
        const note = findChild(overlay, "cornerNote");
        // The row of buttons takes its height only with a frame; before, the bar is flat (8 px)
        // and the note finds room above it.
        tryVerify(function() { return bar.height > bar.buttonSize; });
        mouseMove(test, -10, -10);
        tryCompare(bar, "isShown", false);
        const below = note.mapToItem(overlay, 0, 0).y;

        mouseMove(overlay, data.size[0] / 2, data.size[1] / 2);
        tryCompare(bar, "isShown", true);
        // Without room above the bar the note waits.
        compare(note.opacity, data.room ? 1 : 0);
        if (data.room) {
            verify(note.mapToItem(overlay, 0, 0).y + note.height <= bar.mapToItem(overlay, 0, 0).y,
                   "covers the bar");
            verify(liesIn(note, overlay));
        }

        // Back in the corner once the bar is gone.
        mouseMove(test, -10, -10);
        tryVerify(function() { return note.mapToItem(overlay, 0, 0).y === below; });
    }
}
