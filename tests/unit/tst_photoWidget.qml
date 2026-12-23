import QtQuick
import QtQuick.Layouts
import QtTest
import org.kde.kirigami as Kirigami
import "../../contents/ui"
import "../../contents/ui/Sizes.js" as Sizes
import "../../contents/ui/ErrorKinds.js" as Errors

// The frames, what each size shows, and the small photo in the panel.
TestCase {
    id: test
    name: "PhotoWidget"
    when: windowShown
    width: 600
    height: 500
    visible: true

    // Units.gridUnit of the stubs
    readonly property int unit: 18

    Component {
        id: configs
        QtObject {
            property string frameStyle: "rounded"
            property string viewMode: "slideshow"
            property int slideshowInterval: 3600
            property int dailyResetHour: 0
            property double widgetOpacity: 1.0
            property var hiddenPhotos: []
            property bool showDateAndPlace: true
            property bool showPeople: true
            property string serverUrl: ""
            property int keyRevision: 0
            property bool setupOpen: false
            property string contentSource: "recent"
            property string albumId: ""
            property var albumName: []
            property string personId: ""
            property var personName: []
        }
    }
    // As FakeFeed, with something to tell about each photo.
    Component {
        id: feeds
        FakeFeed {
            property string chosenSource: "recent"

            function info(id) {
                return id === "" ? null : { taken: "2019-06-15T1", place: "Garden", people: ["Lina"] };
            }
        }
    }
    Component {
        id: states
        QtObject {
            property var settings
            property var feed
            property string error: ""
            property int status: 2
            property bool settingUp: false
        }
    }
    Component { id: actionSets; PhotoActions {} }
    Component { id: homes; Item { visible: false } }
    Component { id: stages; PhotoStage {} }
    Component { id: widgets; PhotoWidget {} }
    Component { id: compacts; CompactPhoto { width: 40; height: 40 } }
    Component { id: spies; SignalSpy {} }

    // Views go first: what they look at must still be there.
    property var views: []

    function cleanup() {
        views.forEach(function(v) {
            if (v) {
                v.destroy();
            }
        });
        views = [];
        wait(0);
    }

    function i18n(text) {
        const args = Array.from(arguments).slice(1);
        return text.replace(/%(\d)/g, function(all, n) { return args[n - 1]; });
    }

    function i18np(one, many, count) {
        return (count === 1 ? one : many).replace("%1", count);
    }

    // What main.qml sets up: the stage waits at home until the full view takes it.
    function setUpWidget(changes) {
        const settings = createTemporaryObject(configs, test, changes || {});
        const feed = createTemporaryObject(feeds, test);
        feed.list(["one", "two", "three"]);
        const home = createTemporaryObject(homes, test);
        const stage = createTemporaryObject(stages, home,
                                            { feed: feed, settings: settings, widgetId: "test" });
        views.push(home);
        const actions = createTemporaryObject(actionSets, test, { feed: feed, settings: settings });
        actions.view = Qt.binding(function() { return stage.view; });
        const state = createTemporaryObject(states, test, { settings: settings, feed: feed });
        return { settings: settings, feed: feed, stage: stage, actions: actions, state: state };
    }

    function open(s, width, height) {
        const widget = createTemporaryObject(widgets, test, {
            widgetState: s.state, actions: s.actions, stage: s.stage, width: width, height: height
        });
        views.unshift(widget);
        tryVerify(function() { return s.stage.shownSource !== ""; });
        return widget;
    }

    function test_thresholds_data() {
        return [
            { tag: "tiny", width: 5, height: 5, detail: Sizes.Detail.PHOTO },
            { tag: "narrow", width: 11.9, height: 30, detail: Sizes.Detail.PHOTO },
            { tag: "flat", width: 30, height: 8.9, detail: Sizes.Detail.PHOTO },
            { tag: "medium", width: 12, height: 9, detail: Sizes.Detail.DATE },
            { tag: "almost large", width: 17.9, height: 30, detail: Sizes.Detail.DATE },
            { tag: "large", width: 18, height: 12, detail: Sizes.Detail.FULL },
            { tag: "as added", width: 20, height: 15, detail: Sizes.Detail.FULL }
        ];
    }

    function test_thresholds(data) {
        compare(Sizes.detailFor(data.width * unit, data.height * unit, unit), data.detail);
    }

    function test_sizes_data() {
        const month = Qt.locale().standaloneMonthName(5) + " 2019";
        return [
            { tag: "small", width: 150, height: 120, text: "", bar: false },
            { tag: "medium", width: 250, height: 180, text: month, bar: true },
            { tag: "large", width: 360, height: 270, text: "Garden, " + month + " · Lina", bar: true }
        ];
    }

    function test_sizes(data) {
        const widget = open(setUpWidget(), data.width, data.height);
        const caption = findChild(widget, "caption");
        compare(caption.text, data.text);
        compare(caption.parent.visible, data.text !== "");
        compare(findChild(widget, "favorite").parent.parent.visible, data.bar);
    }

    // True when the two share no spot.
    function apart(one, other) {
        const a = one.mapToItem(test, 0, 0);
        const b = other.mapToItem(test, 0, 0);
        return a.y + one.height <= b.y || b.y + other.height <= a.y
            || a.x + one.width <= b.x || b.x + other.width <= a.x;
    }

    function test_bottom_data() {
        const rows = [];
        for (const frame of ["rounded", "passepartout"]) {
            rows.push({ tag: frame + " narrowest medium", frame: frame, width: 216, height: 162 });
            rows.push({ tag: frame + " large", frame: frame, width: 360, height: 270 });
        }
        return rows;
    }

    // Caption, bar and corner note never cover each other; "Next" is always there.
    function test_bottom(data) {
        const s = setUpWidget({ frameStyle: data.frame });
        const widget = open(s, data.width, data.height);
        const caption = findChild(widget, "caption");
        const next = findChild(widget, "next");
        const bar = next.parent.parent;
        const note = findChild(widget, "cornerNote");
        verify(next.visible);
        next.forceActiveFocus(Qt.TabFocusReason);
        tryVerify(function() { return bar.opacity === 1 && apart(caption, bar); });
        compare(caption.parent.opacity, 1);

        // With the note there is not room for all three everywhere: then the caption goes.
        s.state.error = "unreachable";
        verify(note.visible);
        const gone = function() { return caption.parent.opacity === 0; };
        tryVerify(function() { return note.opacity === 0 || apart(note, bar); });
        tryVerify(function() { return gone() || apart(caption, bar); });
        tryVerify(function() { return gone() || note.opacity === 0 || apart(note, caption); });
    }

    // The setup takes the place of the photo; a connected widget never sees it.
    function test_setup() {
        const s = setUpWidget();
        const widget = open(s, 360, 270);
        const photo = findChild(widget, "photoArea");
        verify(photo.visible);
        compare(findChild(widget, "steps"), null);

        s.state.settingUp = true;
        tryVerify(function() { return findChild(widget, "steps") !== null; });
        verify(!photo.visible);

        s.state.settingUp = false;
        tryVerify(function() { return findChild(widget, "steps") === null; });
        verify(photo.visible);
    }

    // Plasma takes the start size from the layout: large enough for the setup, and free to shrink.
    function test_startSize() {
        const widget = open(setUpWidget(), 360, 270);
        compare(widget.Layout.preferredWidth, 22 * unit);
        compare(widget.Layout.preferredHeight, 18 * unit);
        verify(Sizes.fitsSetup(widget.Layout.preferredWidth, widget.Layout.preferredHeight, unit));
        verify(widget.Layout.minimumWidth <= 6 * unit);
        verify(widget.Layout.minimumHeight <= 6 * unit);
    }

    function test_frames_data() {
        return [
            // side, top and bottom of the photo inside a widget of 360 x 270
            { tag: "rounded", mat: false, side: 0, bottom: 0 },
            { tag: "plasma", mat: false, side: 0, bottom: 0 },
            { tag: "passepartout", mat: true, side: 22, bottom: 31 }
        ];
    }

    function test_frames(data) {
        const widget = open(setUpWidget({ frameStyle: data.tag }), 360, 270);
        const photo = findChild(widget, "photoArea");
        compare(findChild(widget, "mat").visible, data.mat);
        compare(findChild(widget, "line").visible, data.mat);
        compare(photo.x, data.side);
        compare(photo.y, data.side);
        compare(photo.height, 270 - data.side - data.bottom);
        // The photo moved in.
        compare(findChild(photo, "caption").text !== "", true);
    }

    // The widget before any photo is there.
    function openBare(s, problem, status, width, height) {
        s.state.error = problem;
        s.state.status = status;
        const widget = createTemporaryObject(widgets, test, {
            widgetState: s.state, actions: s.actions, stage: s.stage, width: width, height: height
        });
        views.unshift(widget);
        return widget;
    }

    function test_ground_data() {
        const rows = [];
        const states = Object.values(Errors.ErrorKind).filter(function(k) { return k !== ""; });
        // "" is the loading widget.
        for (const problem of states.concat([""])) {
            for (const frame of ["rounded", "plasma", "passepartout"]) {
                rows.push({ tag: (problem || "loading") + " " + frame, problem: problem, frame: frame });
            }
        }
        return rows;
    }

    // Without a photo nothing lies bare on the wallpaper: an opaque surface in the theme's
    // colour carries the text, whatever the opacity says. Plasma's frame and the mat bring one.
    function test_ground(data) {
        const s = setUpWidget({ frameStyle: data.frame, widgetOpacity: 0.3 });
        s.feed.list([]);
        const widget = openBare(s, data.problem, data.problem ? 1 : 0, 300, 220);
        const ground = findChild(widget, "ground");
        const mat = findChild(widget, "mat");
        compare(ground.visible, data.frame === "rounded");
        compare(mat.visible, data.frame === "passepartout");

        // Plasma draws its own around the widget, see main.qml.
        if (data.frame !== "plasma") {
            const surface = data.frame === "rounded" ? ground : mat;
            compare(surface.color, Kirigami.Theme.backgroundColor);
            compare(surface.color.a, 1);
            for (let item = surface; item !== widget; item = item.parent) {
                compare(item.opacity, 1);
            }
        }
        if (data.frame === "rounded") {
            compare(ground.width, widget.width);
            compare(ground.height, widget.height);
            compare(ground.radius, ground.parent.photoRadius);
        }

        if (data.problem === "") {
            compare(findChild(widget, "busy").visible, true);
            return;
        }
        for (const name of ["heading", "sentence"]) {
            const text = findChild(widget, name);
            compare(text.visible, true);
            compare(text.color, Kirigami.Theme.textColor);
        }
    }

    // The surface stays until the first photo covers it, so nothing shines through in between.
    function test_groundUntilCovered() {
        const s = setUpWidget();
        const widget = openBare(s, "", 0, 300, 220);
        const ground = findChild(widget, "ground");
        const busy = findChild(widget, "busy");
        compare(ground.visible, true);
        // The list is there, the picture not yet.
        s.state.status = 2;
        compare(busy.visible, true);

        tryVerify(function() { return s.stage.shownSource !== ""; });
        compare(ground.visible, true);
        compare(ground.opacity, 1);
        compare(busy.visible, false);
        tryCompare(ground, "visible", false, 3000);

        s.feed.list([]);
        compare(ground.visible, true);
        compare(ground.opacity, 1);
    }

    // A message over the whole photo takes the bar along; it would peek out from under it.
    function test_barUnderMessage() {
        const s = setUpWidget();
        const widget = open(s, 300, 220);
        const next = findChild(widget, "next");
        const bar = next.parent.parent;
        compare(bar.visible, true);
        s.state.error = Errors.ErrorKind.KEY;
        compare(bar.visible, false);
        s.state.error = Errors.ErrorKind.NONE;
        compare(bar.visible, true);
    }

    // Items below item that let what is behind them through.
    function seeThrough(item) {
        let found = [];
        for (const child of item.children) {
            if (child.opacity < 1 && (child.source === undefined || String(child.source) !== "")) {
                found.push(String(child));
            }
            found = found.concat(seeThrough(child));
        }
        return found;
    }

    // The opacity is applied once, to the cut photo as a whole: the shader of the round corners
    // would apply it a second time to anything see-through inside.
    function test_opacity_data() {
        return [{ tag: "rounded" }, { tag: "plasma" }, { tag: "passepartout" }];
    }

    function test_opacity(data) {
        const widget = open(setUpWidget({ frameStyle: data.tag, widgetOpacity: 0.5 }), 360, 270);
        const layer = findChild(widget, "rounded");
        compare(layer.opacity, 0.5);
        tryVerify(function() { return seeThrough(layer).length === 0; });
    }

    // Closing and opening keeps the photo and the pause, and loads nothing anew.
    function test_stageStays() {
        const s = setUpWidget();
        const first = open(s, 360, 270);
        s.actions.next();
        tryCompare(s.actions, "photoId", "two");
        s.actions.togglePause();
        const view = s.stage.view;
        const source = s.stage.shownSource;
        const loads = s.feed.asked.length;

        first.destroy();
        views.shift();
        wait(0);
        compare(s.stage.view, view);
        compare(s.stage.shownSource, source);

        const again = open(s, 360, 270);
        wait(100);
        compare(s.stage.view, view);
        compare(s.actions.photoId, "two");
        compare(s.actions.paused, true);
        compare(s.feed.asked.length, loads);
    }

    // The closed panel widget shows the photo that is on.
    function test_compactFollows() {
        const s = setUpWidget();
        const compact = createTemporaryObject(compacts, test);
        compact.photo = Qt.binding(function() { return s.stage.shownSource; });
        const thumbnail = findChild(compact, "thumbnail");
        tryCompare(thumbnail, "visible", true);
        const first = compact.photo;

        s.actions.next();
        tryCompare(s.actions, "photoId", "two");
        verify(compact.photo !== first);

        s.feed.list([]);
        tryCompare(thumbnail, "visible", false);
    }

    // Plasma closes the popup as the press takes its focus, before the click arrives: that click
    // must not open it again. The handler is the one of main.qml.
    function test_compactCloses_data() {
        return [{ tag: "open", open: true }, { tag: "closed", open: false }];
    }

    function test_compactCloses(data) {
        const compact = createTemporaryObject(compacts, test);
        let expanded = data.open;
        compact.expanded = Qt.binding(function() { return data.open; });
        compact.clicked.connect(function() { expanded = !compact.wasExpanded; });

        mousePress(compact);
        expanded = false;
        compact.expanded = false;
        mouseRelease(compact);
        compare(expanded, !data.open);
    }

    function test_compactOpens() {
        const compact = createTemporaryObject(compacts, test);
        const clicks = createTemporaryObject(spies, test, { target: compact, signalName: "clicked" });
        mouseClick(compact);
        compact.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        keyClick(Qt.Key_Enter);
        keyClick(Qt.Key_Space);
        compare(clicks.count, 4);
    }
}
