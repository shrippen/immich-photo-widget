import QtQuick
import QtTest
import "../../contents/ui"
import "../../contents/ui/ChoiceStore.js" as Choices
import "../../contents/ui/Database.js" as Database

// What the widgets show, noted for the setup of the wallpaper.
TestCase {
    id: test
    name: "ChoiceStore"

    Component { id: sharers; ChoiceSharer { delay: 20 } }
    Component {
        id: configs
        QtObject {
            property string serverUrl: "https://nas"
            property string contentSource: "album"
            property string albumId: "a1"
            property var albumName: ["Family"]
            property string personId: ""
            property var personName: []
            property string themes: ""
            property string themeWord: ""
            property string period: "all"
            property bool inSeason: false
            property bool showPeople: true
        }
    }

    function init() {
        Database.run(function(tx) { tx.executeSql("DROP TABLE IF EXISTS widget_choice"); });
    }

    function test_none() {
        compare(Choices.latest(), null);
    }

    // Started later, but nothing changed: the other one counts.
    function test_changedLast() {
        Choices.save("1", { serverUrl: "https://a" }, 1000);
        Choices.save("2", { serverUrl: "https://b" }, 2000);
        compare(Choices.latest().serverUrl, "https://b");
        Choices.save("1", { serverUrl: "https://a" }, 3000);
        compare(Choices.latest().serverUrl, "https://b");
        Choices.save("1", { serverUrl: "https://c" }, 4000);
        compare(Choices.latest().serverUrl, "https://c");
    }

    // A widget taken off the desktop no longer counts; Plasma can bring it back for a while.
    function test_removed() {
        Choices.save("1", { serverUrl: "https://a" }, 1000);
        const settings = createTemporaryObject(configs, test);
        const sharer = createTemporaryObject(sharers, test, { settings: settings, widgetId: "2" });
        tryVerify(function() { return Choices.latest().serverUrl === "https://nas"; });

        sharer.isRemoved = true;
        tryVerify(function() { return Choices.latest().serverUrl === "https://a"; });
        settings.period = "year";
        wait(60);
        compare(Choices.latest().serverUrl, "https://a");
        sharer.isRemoved = false;
        tryVerify(function() { return Choices.latest().serverUrl === "https://nas"; });
    }

    // Brought back, it is as old as it was.
    function test_undoKeepsAge() {
        const settings = createTemporaryObject(configs, test);
        const sharer = createTemporaryObject(sharers, test, { settings: settings, widgetId: "1" });
        tryVerify(function() { return Choices.latest() !== null; });
        Choices.save("2", { serverUrl: "https://b" }, Date.now() + 1);
        wait(20);
        sharer.isRemoved = true;
        sharer.isRemoved = false;
        wait(60);
        compare(Choices.latest().serverUrl, "https://b");
        Choices.forget("2");
        compare(Choices.latest().serverUrl, "https://nas");
    }

    // Removed in the middle of another setup: the note comes back, not what is half set up.
    function test_undoInSetup() {
        const settings = createTemporaryObject(configs, test);
        const sharer = createTemporaryObject(sharers, test, { settings: settings, widgetId: "1" });
        tryVerify(function() { return Choices.latest() !== null; });
        sharer.isSettingUp = true;
        settings.serverUrl = "https://new";
        sharer.isRemoved = true;
        compare(Choices.latest(), null);
        sharer.isRemoved = false;
        compare(Choices.latest().serverUrl, "https://nas");
    }

    function test_sharer() {
        const settings = createTemporaryObject(configs, test);
        const sharer = createTemporaryObject(sharers, test, { settings: settings, widgetId: "1", isSettingUp: true });
        wait(60);
        compare(Choices.latest(), null);

        sharer.isSettingUp = false;
        tryVerify(function() { return Choices.latest() !== null; });
        const found = Choices.latest();
        compare(found.serverUrl, "https://nas");
        compare(found.albumName, ["Family"]);
        // What the wallpaper decides for itself is not in it.
        compare(found.showPeople, undefined);

        settings.contentSource = "recent";
        settings.period = "year";
        tryVerify(function() { return Choices.latest().period === "year"; });
        compare(Choices.latest().contentSource, "recent");
    }
}
