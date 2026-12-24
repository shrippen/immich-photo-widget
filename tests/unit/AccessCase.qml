import QtQuick
import QtQuick.Templates as T
import QtTest
import org.kde.kirigami as Kirigami
import org.kde.plasma.workspace.dbus as DBus
import "../../contents/ui"
import "../../contents/ui/ErrorKinds.js" as Errors
import "../../contents/ui/ImmichApi.js" as API

// Base of the tests of keyboard and screen reader use: builds every view and finds its controls.
// Platform controls are stubs here: what Plasma draws and announces itself is not checked.
TestCase {
    id: test
    when: windowShown
    width: 600
    height: 700
    visible: true

    readonly property string server: "http://127.0.0.1:18283/v4"

    Component {
        id: configs
        QtObject {
            property string serverUrl: ""
            property int keyRevision: 0
            property bool setupOpen: false
            property string contentSource: "recent"
            property string albumId: ""
            property var albumName: []
            property string personId: ""
            property var personName: []
            property string themes: ""
            property string themeWord: ""
            property int photoCount: 5
            property bool useAllPhotos: false
            property bool shufflePhotos: false
            property string viewMode: "slideshow"
            property int refreshInterval: 300
            property var hiddenPhotos: []
            property bool showDateAndPlace: true
            property bool showPeople: true
        }
    }
    Component {
        id: feeds
        FakeFeed {
            function toggleFavorite(id, callback) {
                callback(null);
            }
            property bool loading: false
            function info(id) {
                return { taken: "2019-06-15T12:00:00.000Z", place: "Hamburg", people: [] };
            }
        }
    }
    Component {
        id: states
        QtObject {
            property var feed
            property string error: ""
            property int status: WidgetState.Status.READY
            function retry() {
            }
        }
    }
    Component { id: stores; KeyStore {} }
    Component { id: slideshows; SlideshowView { width: 200; height: 150; intervalSeconds: 3600 } }
    Component { id: actionSets; PhotoActions {} }
    Component { id: overlays; PhotoOverlay { width: 480; height: 320 } }
    Component { id: compacts; CompactPhoto { width: 48; height: 48 } }
    Component { id: larges; LargePhoto { width: 600; height: 500; focus: true } }
    Component { id: entries; SetupEntry { width: 160; height: 100 } }
    Component { id: setups; SetupView { width: 480; height: 400 } }
    Component { id: spies; SignalSpy {} }

    function spyOn(target, signalName) {
        return make(spies, { target: target, signalName: signalName });
    }

    function i18n(text) {
        const args = Array.from(arguments).slice(1);
        return text.replace(/%(\d)/g, function(all, n) { return args[n - 1]; });
    }

    function i18np(one, many, count) {
        return (count === 1 ? one : many).replace("%1", count);
    }

    // Views go first: what they look at must still be there.
    property var made: []

    function keep(object) {
        made.unshift(object);
        return object;
    }

    function make(component, properties) {
        return keep(component.createObject(test, properties || {}));
    }

    function drop() {
        made.forEach(function(object) { object.destroy(); });
        made = [];
        wait(0);
    }

    function cleanup() {
        drop();
        change("");
    }

    function change(query) {
        const got = { done: false };
        API._json(server, "", "change?" + query, null, function() { got.done = true; });
        tryVerify(function() { return got.done; });
    }

    function storeKey(key = "key") {
        const got = { ok: null };
        make(stores).save(server, key, function(ok) { got.ok = ok; });
        tryVerify(function() { return got.ok; });
    }

    // ── The views ────────────────────────────────────────────────────

    function feed() {
        return make(feeds);
    }

    function panelPhoto(properties) {
        return make(compacts, properties);
    }

    function photoActions(settings) {
        const feed = make(feeds);
        feed.list(["a", "b", "c"]);
        const view = make(slideshows, { feed: feed });
        view.visible = false;
        tryVerify(function() { return view.shownId !== ""; });
        return make(actionSets, { feed: feed, settings: settings || make(configs), view: view });
    }

    function widgetBar() {
        return make(overlays, { actions: photoActions(), hasPhoto: true, detail: 2 });
    }

    function widgetUndo() {
        const view = widgetBar();
        view.actions.hide();
        return view;
    }

    function message(kind) {
        return make(overlays, { actions: photoActions(), problem: kind, hasPhoto: false });
    }

    function large() {
        const actions = photoActions();
        const view = make(larges, { actions: actions, feed: actions.feed,
                                    widgetState: make(states, { feed: actions.feed }) });
        view.forceActiveFocus();
        return view;
    }

    function setup(step, source) {
        DBus.SessionBus.reset();
        if (step === SetupView.Step.PHOTOS) {
            storeKey();
        }
        const settings = make(configs, step === SetupView.Step.PHOTOS
            ? { serverUrl: server, keyRevision: 1, contentSource: source || "recent" } : {});
        const view = make(setups, { settings: settings });
        if (step === SetupView.Step.KEY) {
            findChild(view, "address").text = server;
            const next = findChild(view, "next");
            tryVerify(function() { return next.enabled; });
            next.clicked();
        }
        tryCompare(view, "step", step);
        if (source === "album" || source === "people" || source === "themes") {
            tryVerify(function() { return find(view, isTile); });
        }
        return view;
    }

    // The page as shipped, without the row labels: only Kirigami itself can attach those.
    function page(file, properties, parent) {
        const request = new XMLHttpRequest();
        request.open("GET", "http://127.0.0.1:18283/v4/api/source?file=" + file);
        request.send();
        tryCompare(request, "readyState", XMLHttpRequest.DONE);

        const code = request.responseText.replace(/Kirigami\.FormData\.\w+:[^\n}]*/g, "");
        const made = keep(Qt.createQmlObject(code, parent || test,
                                             String(Qt.resolvedUrl("../../contents/ui/page.qml"))));
        for (const key in properties) {
            made[key] = properties[key];
        }
        made.width = 600;
        made.height = 500;
        return made;
    }

    function connection() {
        DBus.SessionBus.reset();
        return page("configConnection.qml");
    }

    function connected() {
        DBus.SessionBus.reset();
        storeKey();
        const view = page("configConnection.qml", { cfg_serverUrl: server, cfg_keyRevision: 1 });
        tryVerify(function() {
            return findChild(view, "card").text.startsWith("Connected");
        });
        return view;
    }

    function refused() {
        const view = connection();
        const fields = controls(view).filter(function(c) { return c instanceof T.TextField; });
        fields[0].text = server;
        fields[1].text = "typo";
        controls(view).find(function(c) { return c.text === "Connect"; }).clicked();
        // Refused, not only asked: "Connecting…" is a callout, too.
        tryVerify(function() {
            return find(view, function(i) { return isCallout(i) && i.text.includes("API key"); });
        });
        return view;
    }

    function photos(source, properties) {
        DBus.SessionBus.reset();
        storeKey();
        const view = page("configPhotos.qml", Object.assign(
            { cfg_serverUrl: server, cfg_keyRevision: 1, cfg_contentSource: source }, properties));
        controls(view).find(function(c) { return c.text === "More"; }).clicked();
        if (source === "album" || source === "people" || source === "themes") {
            tryVerify(function() { return find(view, isTile); });
        }
        return view;
    }

    // Each row: a view and how it is built.
    function views() {
        return [
            { tag: "widget bar", build: widgetBar },
            { tag: "widget undo", build: widgetUndo },
            { tag: "message key", build: function() { return message(Errors.ErrorKind.KEY); } },
            { tag: "message away", build: function() { return message(Errors.ErrorKind.UNREACHABLE); } },
            { tag: "message hidden", build: function() { return message(Errors.ErrorKind.ALL_HIDDEN); } },
            { tag: "panel", build: function() { return make(compacts); } },
            { tag: "large", build: large },
            { tag: "setup entry", build: function() {
                return make(entries, { settings: make(configs), feed: make(feeds) });
            } },
            { tag: "setup address", build: function() { return setup(SetupView.Step.ADDRESS); } },
            { tag: "setup key", build: function() { return setup(SetupView.Step.KEY); } },
            { tag: "setup albums", build: function() { return setup(SetupView.Step.PHOTOS, "album"); } },
            { tag: "setup people", build: function() { return setup(SetupView.Step.PHOTOS, "people"); } },
            { tag: "setup themes", build: function() { return setup(SetupView.Step.PHOTOS, "themes"); } },
            { tag: "connection new", build: connection },
            { tag: "connection stored", build: connected },
            { tag: "connection refused", build: refused },
            { tag: "photos albums", build: function() { return photos("album"); } },
            { tag: "photos people", build: function() { return photos("people"); } },
            { tag: "photos themes", build: function() { return photos("themes"); } },
            { tag: "look", build: function() { return page("configLook.qml"); } }
        ];
    }

    // ── What is in a view ────────────────────────────────────────────

    function isTile(item) {
        return item instanceof ChoiceTile;
    }

    function isCallout(item) {
        return item.dismissible !== undefined && item.tone !== undefined && item.visible
               && item.text !== "";
    }

    function find(item, accepts) {
        if (accepts(item)) {
            return item;
        }
        for (const child of item.children) {
            const found = find(child, accepts);
            if (found) {
                return found;
            }
        }
        return null;
    }

    function isControl(item) {
        return item instanceof T.AbstractButton || item instanceof T.TextField
               || item instanceof T.Slider || item instanceof T.SpinBox
               || item instanceof T.ComboBox || item.activeFocusOnTab === true;
    }

    // What Tab should reach: everything seen and usable, and of a grid its current tile.
    function controls(item, found = []) {
        if (!item.visible || !item.enabled || item.width <= 0) {
            return found;
        }
        if (item instanceof GridView) {
            const cell = item.itemAtIndex(item.currentIndex);
            if (cell) {
                found.push(cell.tile);
            }
            return found;
        }
        if (isControl(item)) {
            found.push(item);
            return found;
        }
        for (const child of item.children) {
            controls(child, found);
        }
        return found;
    }

    // What a control is told as. Without a screen reader Qt's own controls set nothing: theirs
    // is their text, as Qt would take it.
    function said(control) {
        const own = control.Accessible.name;
        const isButton = control instanceof T.AbstractButton;
        return own !== "" ? own : isButton ? control.text : "";
    }

    function label(control) {
        const kind = String(control).split(/[(_]/)[0];
        return kind + " \"" + (said(control) || control.objectName) + "\"";
    }

    function labels(list) {
        return list.map(label).join(", ");
    }

    function owner(list, item) {
        while (item && !list.includes(item)) {
            item = item.parent;
        }
        return item;
    }

    // The controls in the order the key reaches them, from the first until it comes again.
    function walk(view, list, key, modifiers) {
        list[0].forceActiveFocus(Qt.TabFocusReason);
        const order = [list[0]];
        for (let i = 0; i < list.length + 3; i++) {
            keyClick(key, modifiers);
            const focused = view.Window.activeFocusItem;
            const control = owner(list, focused);
            if (control === list[0]) {
                return order;
            }
            order.push(control || focused);
        }
        return order;
    }

    // Seen: not faded out, and inside the window and every area that clips or scrolls.
    function hiddenBy(control) {
        let opacity = 1;
        for (let p = control; p; p = p.parent) {
            opacity *= p.opacity;
        }
        if (opacity < 0.5) {
            return "faded out";
        }
        for (let p = control.parent; p; p = p.parent) {
            if (!p.clip && p !== test && !(p instanceof Flickable)) {
                continue;
            }
            const top = control.mapToItem(p, 0, 0).y;
            const visibleHeight = Math.min(control.height, p.height);
            if (top < -1 || top + visibleHeight > p.height + 1) {
                return "outside the part that shows";
            }
        }
        return "";
    }

    // Laid out; a view at rest renders nothing new.
    function shown(view) {
        waitForRendering(view, 100);
    }
}
