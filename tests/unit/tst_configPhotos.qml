import QtQuick
import QtQuick.Controls as QQC2
import QtTest
import org.kde.plasma.workspace.dbus as DBus
import "../../contents/ui/PhotoSource.js" as Source

PhotosCase {
    id: test
    name: "ConfigPhotos"

    function card(page, kind) {
        return findAll(page, function(i) { return i.objectName === kind; })[0];
    }

    // The kinds of the cards that show as chosen.
    function chosenCards(page) {
        return Source.SOURCES.map(function(s) { return s.kind; }).filter(function(kind) {
            return card(page, kind).isChosen;
        }).join();
    }

    // The empty-choice text of each picker on screen.
    function pickers(page) {
        return findAll(page, function(i) { return i.noneText !== undefined; }).filter(function(p) {
            return p.visible;
        }).map(function(p) { return p.noneText; }).join();
    }

    // Plasma's list of pages, as in AppletConfiguration.qml
    Component {
        id: pageLists
        Item {
            property string opened: ""
            function openCategory(item) {
                opened = item.source;
            }
            Item { property var item: ({ source: "file:///widget/configPhotos.qml" }) }
            Item { property var item: ({ source: "file:///widget/configConnection.qml" }) }
        }
    }

    function test_refusedKey_data() {
        const refused = "no longer accepts the saved key";
        return [{ tag: "button", key: "typo", hasList: true, says: refused },
                { tag: "words alone", key: "typo", hasList: false, says: refused },
                { tag: "no key, button", key: "", hasList: true, says: "No key is stored" },
                { tag: "no key, words alone", key: "", hasList: false, says: "Connect to your photo server first" }];
    }

    // The way to the field for the new key (QA round 2, Q2-05).
    function test_refusedKey(data) {
        const list = data.hasList ? createTemporaryObject(pageLists, test) : null;
        if (data.key !== "") {
            store(data.key);
        }
        const page = openPage({ cfg_contentSource: "recent", cfg_serverUrl: server, cfg_keyRevision: 1 });
        const note = card(page, "refused");
        const open = card(page, "newKey");
        verify(!note.visible);
        tryVerify(function() { return note.visible; });
        verify(note.text.includes(data.says), note.text);
        compare(open.visible, data.hasList);
        compare(note.text.includes("on the left"), !data.hasList);
        if (list) {
            open.clicked();
            compare(list.opened, "file:///widget/configConnection.qml");
        }
    }

    function test_source_data() {
        return [
            { tag: "recent", pickers: "" },
            { tag: "favorites", pickers: "" },
            { tag: "random", pickers: "" },
            { tag: "album", pickers: "No albums selected" },
            { tag: "people", pickers: "No people selected" },
            // Its tiles are fixed: tst_themePicker.qml
            { tag: "themes", pickers: "" }
        ];
    }

    function test_source(data) {
        const page = openPage({ cfg_contentSource: "none yet" });
        mouseClick(card(page, data.tag));
        // Cards add up: "recent" is taken out again.
        if (data.tag !== "recent") {
            card(page, "recent").clicked();
        }
        compare(page.cfg_contentSource, data.tag);
        compare(pickers(page), data.pickers);

        // The stored value comes back as the same card.
        const again = openPage({ cfg_contentSource: data.tag });
        compare(chosenCards(again), data.tag);
    }

    // A new row in the table needs a card here, and a new id a row.
    function test_everySource() {
        compare(Source.SOURCES.map(function(s) { return s.kind; }).sort(),
                Object.values(Source.Kind).sort());

        const page = openPage({ cfg_contentSource: "none yet" });
        compare(chosenCards(page), Source.Kind.RECENT);

        const names = new Set();
        const icons = new Set();
        Source.SOURCES.forEach(function(source) {
            const look = card(page, source.kind).look;
            verify(look.name !== "" && look.text !== "", source.kind);
            names.add(look.name);
            icons.add(look.icon);
        });
        compare(names.size, Source.SOURCES.length);
        compare(icons.size, Source.SOURCES.length);
    }

    function test_cardKeys_data() {
        // Space and Enter add or take out; the arrows only move the focus.
        return [
            { tag: "space", from: "favorites", key: Qt.Key_Space, chosen: "favorites album", to: "favorites" },
            { tag: "return", from: "favorites", key: Qt.Key_Return, chosen: "favorites album", to: "favorites" },
            { tag: "enter", from: "favorites", key: Qt.Key_Enter, chosen: "favorites album", to: "favorites" },
            { tag: "the last one stays", from: "album", key: Qt.Key_Space, chosen: "album", to: "album" },
            { tag: "right", from: "favorites", key: Qt.Key_Right, chosen: "album", to: "random" },
            { tag: "down", from: "favorites", key: Qt.Key_Down, chosen: "album", to: "random" },
            { tag: "left", from: "favorites", key: Qt.Key_Left, chosen: "album", to: "recent" },
            { tag: "up over the start", from: "recent", key: Qt.Key_Up, chosen: "album", to: "themes" },
            { tag: "right over the end", from: "themes", key: Qt.Key_Right, chosen: "album", to: "recent" }
        ];
    }

    function test_cardKeys(data) {
        const page = openPage({ cfg_contentSource: "album" });
        card(page, data.from).forceActiveFocus(Qt.TabFocusReason);
        keyClick(data.key);

        // Kante presses an own button with a short animation.
        tryCompare(page, "cfg_contentSource", data.chosen);
        compare(chosenCards(page), data.chosen.replace(" ", ","));
        verify(card(page, data.to).activeFocus);
    }

    function test_cardTab() {
        const page = openPage({ cfg_contentSource: "album" });
        card(page, "recent").forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Tab);

        verify(card(page, "favorites").activeFocus);
        compare(page.cfg_contentSource, "album");
    }

    SignalSpy { id: writes }

    // Opening writes nothing: Plasma would offer "Apply" without a change.
    function test_opensQuiet_data() {
        return Object.values(Source.Kind).concat("a typo").map(function(kind) { return { tag: kind }; });
    }

    function test_opensQuiet(data) {
        const page = openPage({});
        writes.target = page;
        writes.signalName = "cfg_contentSourceChanged";
        writes.clear();

        // As Plasma writes it
        page.cfg_contentSource = data.tag;
        wait(50);
        compare(page.cfg_contentSource, data.tag);
        compare(writes.count, data.tag === "recent" ? 0 : 1);
    }

    // Long texts wrap instead of widening the page.
    function test_narrow() {
        const page = openPage({});
        page.width = 300;
        const grid = card(page, "recent").parent;
        tryCompare(grid, "columns", 1);
        page.width = 600;
        tryCompare(grid, "columns", 2);
        for (const source of Source.SOURCES) {
            const item = card(page, source.kind);
            verify(item.mapToItem(page, item.width, 0).x <= 600, source.kind);
        }
    }

    function slider(page) {
        return findAll(page, function(i) { return i instanceof QQC2.Slider; })[0];
    }

    function test_step_data() {
        return [
            { tag: "5 s", step: 0, mode: "slideshow", seconds: 5, says: "every 5 seconds" },
            { tag: "10 s", step: 1, mode: "slideshow", seconds: 10, says: "every 10 seconds" },
            { tag: "30 s", step: 2, mode: "slideshow", seconds: 30, says: "every 30 seconds" },
            { tag: "1 min", step: 3, mode: "slideshow", seconds: 60, says: "every minute" },
            { tag: "10 min", step: 4, mode: "slideshow", seconds: 600, says: "every 10 minutes" },
            { tag: "1 h", step: 5, mode: "slideshow", seconds: 3600, says: "every hour" },
            // The interval stays for the way back to the slideshow.
            { tag: "day", step: 6, mode: "daily", seconds: 17, says: "every day" }
        ];
    }

    function test_step(data) {
        const page = openPage({ cfg_slideshowInterval: 17, cfg_viewMode: "none yet" });
        const pace = slider(page);
        pace.forceActiveFocus();
        keyClick(Qt.Key_Home);
        keyClick(Qt.Key_Left);
        if (data.step === 0) {
            keyClick(Qt.Key_Right);
            keyClick(Qt.Key_Left);
        }
        for (let i = 0; i < data.step; i++) {
            keyClick(Qt.Key_Right);
        }

        compare(page.cfg_viewMode, data.mode);
        compare(page.cfg_slideshowInterval, data.step === 6 ? 3600 : data.seconds);
        compare(pace.value, data.step);
        verify(says(page, "New photo: " + data.says));
    }

    function test_storedPace_data() {
        return [
            { tag: "between, down", mode: "slideshow", seconds: 17, step: 1, says: "every 10 seconds" },
            { tag: "between, up", mode: "slideshow", seconds: 25, step: 2, says: "every 30 seconds" },
            { tag: "beyond the steps", mode: "slideshow", seconds: 9999, step: 5, says: "every hour" },
            { tag: "below the steps", mode: "slideshow", seconds: 1, step: 0, says: "every 5 seconds" },
            { tag: "daily", mode: "daily", seconds: 17, step: 6, says: "every day" }
        ];
    }

    // What is stored shows as the nearest step and stays as it is.
    function test_storedPace(data) {
        const page = openPage({});
        writes.target = page;
        writes.signalName = "cfg_slideshowIntervalChanged";
        writes.clear();
        page.cfg_viewMode = data.mode;
        page.cfg_slideshowInterval = data.seconds;
        wait(50);

        compare(slider(page).value, data.step);
        verify(says(page, "New photo: " + data.says));
        compare(page.cfg_slideshowInterval, data.seconds);
        compare(page.cfg_viewMode, data.mode);
        compare(writes.count, data.seconds === 10 ? 0 : 1);
    }

    // Every setting the page shows, at values it cannot show exactly: none is written.
    function test_allStored() {
        const stored = {
            cfg_contentSource: "album", cfg_viewMode: "daily", cfg_slideshowInterval: 17,
            cfg_refreshInterval: 1234, cfg_photoCount: 999, cfg_useAllPhotos: true,
            cfg_shufflePhotos: true, cfg_dailyResetHour: 7, cfg_albumId: "a,b",
            cfg_albumName: ["A", "B"]
        };
        const page = openPage(stored);
        more(page).clicked();
        wait(50);
        for (const key in stored) {
            compare(page[key], stored[key], key);
        }
    }

    function more(page) {
        return findAll(page, function(i) { return i instanceof QQC2.Button && i.text === "More"; })[0];
    }

    function box(page, text) {
        return findAll(page, function(i) {
            return i instanceof QQC2.Switch && i.Accessible.name === text;
        })[0];
    }

    // The number of photos, then the hour.
    function spins(page) {
        return findAll(page, function(i) { return i instanceof QQC2.SpinBox; });
    }

    function refresh(page) {
        return findAll(page, function(i) { return i instanceof QQC2.ComboBox; })[0];
    }

    function test_more() {
        const page = openPage({});
        verify(!box(page, "Shuffle").visible);

        more(page).forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        // Kante presses an own button with a short animation.
        tryVerify(function() { return box(page, "Shuffle").visible; });
        verify(!spins(page)[1].visible);
        // Shown is not yet placed: until then the switches lie on each other.
        const top = function(text) { return box(page, text).mapToItem(page, 0, 0).y; };
        tryVerify(function() {
            return top("All photos") > top("Shuffle") && top("Pause on battery") > top("All photos");
        });

        mouseClick(box(page, "Shuffle"));
        compare(page.cfg_shufflePhotos, true);

        mouseClick(box(page, "All photos"));
        compare(page.cfg_useAllPhotos, true);
        verify(!spins(page)[0].enabled);

        more(page).forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Space);
        verify(!box(page, "Shuffle").visible);
    }

    function test_count() {
        const page = openPage({});
        more(page).clicked();
        const count = spins(page)[0];
        count.forceActiveFocus();
        keyClick(Qt.Key_Up);
        compare(page.cfg_photoCount, 31);
    }

    function test_dailyHour() {
        const page = openPage({ cfg_viewMode: "daily", cfg_dailyResetHour: 5 });
        more(page).clicked();
        const hour = spins(page)[1];
        verify(hour.visible);
        compare(hour.displayText, new Date(2000, 0, 1, 5).toLocaleTimeString(Qt.locale(), Locale.ShortFormat));

        hour.forceActiveFocus();
        keyClick(Qt.Key_Up);
        compare(page.cfg_dailyResetHour, 6);
    }

    function test_refresh_data() {
        return [
            { tag: "1 min", row: 0, seconds: 60 },
            { tag: "5 min", row: 1, seconds: 300 },
            { tag: "1 h", row: 2, seconds: 3600 },
            { tag: "1 day", row: 3, seconds: 86400 }
        ];
    }

    function test_refresh(data) {
        const page = openPage({});
        compare(refresh(page).currentIndex, 1);

        refresh(page).currentIndex = data.row;
        refresh(page).activated(data.row);
        compare(page.cfg_refreshInterval, data.seconds);

        const again = openPage({});
        again.cfg_refreshInterval = data.seconds + 7;
        compare(refresh(again).currentIndex, data.row);
        compare(again.cfg_refreshInterval, data.seconds + 7);
    }

    // A key from before “On this day”: its card says so here too, as in the setup.
    function test_cardSaysRight() {
        change("rights=asset.read,asset.view,asset.update,album.read,person.read");
        store("key");
        const page = openPage({ cfg_contentSource: "memories", cfg_serverUrl: server, cfg_keyRevision: 1 });
        const card = findChild(page, "memories");
        tryVerify(function() { return card.note.includes("memory.read"); });
        compare(findChild(page, "album").note, "");
    }

    // The headings above the lists, only where there are several sources to tell apart.
    function headings(page) {
        return findAll(page, function(i) { return i.objectName === "listHeading" && i.visible; })
            .map(function(i) { return i.text; }).join();
    }

    function test_mixNote() {
        const note = "Each comes equally often. Per turn as many as the smallest one has: at least 5, at most the “Number of photos”.";
        verify(says(openPage({ cfg_contentSource: "recent" }), "You can choose more than one."));
        verify(says(openPage({ cfg_contentSource: "recent favorites" }), note));
    }

    function test_headings() {
        const page = openPage({ cfg_contentSource: "people" });
        compare(headings(page), "");
        page.cfg_contentSource = "recent album people";
        tryCompare(pickers(page), "length", "No albums selected,No people selected".length);
        compare(headings(page), "Albums,People");
    }

    function period(page) {
        return findAll(page, function(i) { return i.objectName === "period"; })[0];
    }

    function test_period() {
        const page = openPage({ cfg_period: "none yet" });
        more(page).clicked();
        compare(period(page).currentIndex, 0);
        compare(period(page).model, ["All years", "Last twelve months", "Last five years"]);
        period(page).currentIndex = 2;
        period(page).activated(2);
        compare(page.cfg_period, "fiveYears");
        mouseClick(box(page, "In season"));
        compare(page.cfg_inSeason, true);
    }

    // Alone "On this day" has no use for them.
    function test_timeless_data() {
        return [{ tag: "memories", kind: "memories", enabled: false },
                { tag: "mixed", kind: "recent memories", enabled: true }];
    }

    function test_timeless(data) {
        const page = openPage({ cfg_contentSource: data.kind });
        more(page).clicked();
        compare(period(page).enabled, data.enabled);
        compare(box(page, "In season").enabled, data.enabled);
        compare(says(page, "“On this day” always looks at all years."), !data.enabled);
    }

    function test_themesLimit_data() {
        return [{ tag: "themes", kind: "themes", says: true },
                { tag: "mixed", kind: "recent themes", says: true },
                { tag: "recent", kind: "recent", says: false }];
    }

    // "All photos" and a high number do not count for themes: said where they are set.
    function test_themesLimit(data) {
        const page = openPage({ cfg_contentSource: data.kind });
        more(page).clicked();
        compare(says(page, "Themes show at most the 100 best photos per theme."), data.says);
    }

    // Unlike the setup the page keeps the list without its right: the list says what is wrong.
    function test_listWithoutRight() {
        change("rights=asset.read,asset.view");
        store("key");
        const page = openPage({ cfg_contentSource: "album", cfg_serverUrl: server, cfg_keyRevision: 1 });
        tryVerify(function() { return findChild(page, "album").note.includes("album.read"); });
        compare(pickers(page), "No albums selected");
    }

    // Only for the slideshow, and only where there is a battery.
    function test_pauseOnBattery_data() {
        return [
            { tag: "laptop", mode: "slideshow", battery: true, shown: true },
            { tag: "daily", mode: "daily", battery: true, shown: false },
            { tag: "desktop", mode: "slideshow", battery: false, shown: false }
        ];
    }

    function test_pauseOnBattery(data) {
        DBus.UPower.set({ isThere: true, hasBattery: data.battery });
        const page = openPage({ cfg_viewMode: data.mode });
        mouseClick(findAll(page, function(i) { return i instanceof QQC2.Button && i.text === "More"; })[0]);
        const box = function() {
            return findAll(page, function(i) { return i.objectName === "pauseOnBattery"; })[0];
        };
        wait(50);
        compare(box().visible, data.shown);
        if (data.shown) {
            mouseClick(box());
            verify(page.cfg_pauseOnBattery);
        }
        DBus.UPower.reset();
    }
}
