import QtQuick
import QtTest
import org.kde.kirigami as Kirigami
import org.kde.plasma.workspace.dbus as DBus
import "../../contents/ui"

// The setup on a new widget: its three steps, forth and back, and what they keep.
SetupCase {
    id: test
    name: "SetupSteps"

    Component {
        id: goingViews
        Loader {
            property QtObject settings
            property QtObject feed
            width: 360
            height: 300
            sourceComponent: SetupView {
                settings: parent.settings
                feed: parent.feed
            }
        }
    }

    // “Done” takes the setup away while it still has something to do later.
    function test_goneWithWorkLeft() {
        failOnWarning(/TypeError/);
        const settings = createTemporaryObject(configs, test);
        const feed = createTemporaryObject(quietFeeds, test);
        const holder = createTemporaryObject(goingViews, test, { settings: settings, feed: feed });
        wait(50);

        feed.loading = true;
        findChild(holder.item, "address").focus = false;
        holder.active = false;
        wait(100);
    }

    // The screen reader hears each step with its number.
    function test_stepNames() {
        const s = open();
        compare(findChild(item(s, "steps"), "step0").Accessible.name, "Step 1 of 3: Address, current");
        compare(findChild(item(s, "steps"), "step2").Accessible.name, "Step 3 of 3: Photos, upcoming");
    }

    function test_walk_data() {
        return [{ tag: "v2" }, { tag: "v3" }, { tag: "v4" }];
    }

    function test_walk(data) {
        const address = "http://127.0.0.1:18283/" + data.tag;
        const s = open();
        compare(s.view.step, SetupView.Step.ADDRESS);
        verify(!item(s, "back").visible);
        verify(!item(s, "next").enabled);
        verify(item(s, "address").activeFocus);
        // The example stands once, below the field.
        compare(item(s, "address").placeholderText, "");
        compare(item(s, "steps").Accessible.name, "Step 1 of 3");

        item(s, "address").text = address;
        keyClick(Qt.Key_Return);
        reach(s, SetupView.Step.KEY);
        compare(s.settings.serverUrl, "");
        tryVerify(function() { return item(s, "key") && item(s, "key").activeFocus; });
        compare(item(s, "key").echoMode, TextInput.Password);
        compare(item(s, "key").Accessible.description, "Step 2 of 3");

        item(s, "key").text = " key ";
        keyClick(Qt.Key_Return);
        reach(s, SetupView.Step.PHOTOS);
        compare(s.settings.serverUrl, address);
        compare(s.settings.keyRevision, 1);
        compare(s.settings.setupOpen, true);
        compare(stored(address), "key");
        tryVerify(function() { return item(s, "key") === null; });
        tryVerify(function() { return card(s, "recent").activeFocus; });

        card(s, "favorites").clicked();
        compare(s.settings.contentSource, "recent");
        next(s);
        compare(s.settings.contentSource, "favorites");
        compare(s.settings.setupOpen, false);
    }

    // The default source is ready at once.
    function test_doneAtOnce() {
        const s = open();
        toPhotos(s);
        next(s);
        compare(s.settings.setupOpen, false);
        compare(s.settings.contentSource, "recent");
    }

    function test_backAndForth() {
        const s = open();
        toKey(s);
        item(s, "key").text = "half typed";
        back(s);
        reach(s, SetupView.Step.ADDRESS);
        compare(item(s, "address").text, server);

        toKey(s);
        compare(item(s, "key").text, "");
        item(s, "key").text = "key";
        next(s);
        reach(s, SetupView.Step.PHOTOS);
        card(s, "random").clicked();

        // The saved key stays; an empty field is enough.
        back(s);
        reach(s, SetupView.Step.KEY);
        compare(item(s, "key").placeholderText, "Saved in the wallet");
        next(s);
        reach(s, SetupView.Step.PHOTOS);
        compare(s.settings.keyRevision, 1);
        next(s);
        compare(s.settings.contentSource, "random");
    }

    // What was chosen in the settings while the step was open stays with "Done".
    function test_chosenInSettings_data() {
        return [{ tag: "untouched", pick: "" }, { tag: "picked before", pick: "favorites" }];
    }

    function test_chosenInSettings(data) {
        const s = open();
        toPhotos(s);
        if (data.pick) {
            card(s, data.pick).clicked();
        }

        s.settings.contentSource = "album";
        s.settings.albumId = "shared";
        next(s);
        compare(s.settings.contentSource, "album");
        compare(s.settings.albumId, "shared");
        compare(s.settings.setupOpen, false);
    }

    // What is picked afterwards counts again.
    function test_pickedAfterSettings() {
        const s = open();
        toPhotos(s);
        s.settings.contentSource = "random";
        card(s, "favorites").clicked();
        next(s);
        compare(s.settings.contentSource, "favorites");
    }

    // A saved key counts for its own address only.
    function test_otherAddress() {
        const s = open();
        toPhotos(s);
        back(s);
        back(s);
        toKey(s, "http://127.0.0.1:18283/v3");
        verify(!item(s, "next").enabled);
    }

    function test_albumsNeedAChoice() {
        const s = open();
        toPhotos(s);
        card(s, "album").clicked();
        verify(!item(s, "next").enabled);
        verify(item(s, "chooseNote").visible);

        tryVerify(function() { return findChild(s.view, "shared") === null; });
        s.view._choice = Object.assign({}, s.view._choice, { albumId: "shared", albumName: ["shared"] });
        next(s);
        compare(s.settings.albumId, "shared");
        compare(s.settings.contentSource, "album");
    }

    // Started again in the middle: step 3 is the first open one.
    function test_resume() {
        store("key");
        change("rights=asset.read,asset.view");
        const s = open({ serverUrl: server, keyRevision: 1, setupOpen: true });
        compare(s.view.step, SetupView.Step.PHOTOS);
        tryVerify(function() { return item(s, "heartNote").visible; });
        back(s);
        reach(s, SetupView.Step.KEY);
        verify(item(s, "next").enabled);
    }

    // The answer to a question left with "Back" changes nothing.
    function test_lateAfterBack() {
        const s = open();
        toKey(s);
        change("fail=late");
        item(s, "key").text = "key";
        next(s);
        verify(!item(s, "next").enabled);
        back(s);
        wait(700);
        compare(s.view.step, SetupView.Step.ADDRESS);
        compare(s.settings.serverUrl, "");
        compare(s.settings.keyRevision, 0);
        compare(s.settings.setupOpen, false);
        verify(item(s, "next").enabled);
    }

    // Left while the server is asked, or while the wallet asks for its password: nothing is kept.
    function test_backStoresNoKey_data() {
        return [{ tag: "server slow", held: false }, { tag: "wallet open", held: true }];
    }

    function test_backStoresNoKey(data) {
        const s = open();
        toKey(s);
        if (data.held) {
            DBus.SessionBus.isHeld = true;
        } else {
            change("fail=late");
        }
        item(s, "key").text = "key";
        next(s);
        if (data.held) {
            tryVerify(function() { return DBus.SessionBus.held.length === 1; });
        }
        back(s);
        DBus.SessionBus.release();
        wait(700);
        change("");
        compare(stored(), "");
    }

    // Not in a setting, not in the log, gone with the field.
    function test_keyNowhere() {
        const s = open();
        toKey(s);
        item(s, "key").text = "secret-typo";
        next(s);
        tryVerify(function() { return problem(s) !== ""; });
        item(s, "key").text = "key";
        next(s);
        reach(s, SetupView.Step.PHOTOS);
        for (const name of ["serverUrl", "contentSource", "albumId", "personId"]) {
            verify(!["key", "secret-typo"].includes(s.settings[name]), name);
        }
        const logged = Object.keys(s.view._link._log._written).join();
        verify(logged.includes("HTTP 401"));
        verify(!logged.includes("secret-typo"));
        compare(item(s, "key"), null);
    }

    // The marked rows of the drawing are filled, to show in dark themes too.
    function test_marked() {
        const s = open();
        toKey(s);
        const line = findChild(s.view, "keysLine");
        compare(line.color, Kirigami.Theme.highlightedTextColor);
        compare(findChild(line, "mark").color, Kirigami.Theme.highlightColor);
    }

    function test_keyPage() {
        const s = open();
        toKey(s);
        const step = item(s, "key").parent.parent;
        compare(step.keyPage, server + "/user-settings?isOpen=api-keys");
    }
}
