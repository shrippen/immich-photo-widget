import QtQuick
import QtQuick.Controls as QQC2
import QtTest
import "../unit"
import "../../contents/ui"
import "../../contents/ui/PhotoSource.js" as Source

// Right to left, as with an Arabic system: tests/run.sh starts these with -reverse, and each view
// stands in a mirrored item, as in Plasma. As KDE's image viewers: the arrows that point back and
// forth swap, and so do the arrow keys.
PhotosCase {
    id: test
    name: "Mirrored"

    function i18np(one, many, count) {
        return i18n(count === 1 ? one : many, count);
    }

    Component {
        id: holders
        Item {
            width: 400
            height: 600
            LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
            LayoutMirroring.childrenInherit: true
        }
    }
    Component {
        id: actionSets
        QtObject {
            property bool canBrowse: true
            property bool hasPhoto: true
            property bool paused: false
            property bool isFavorite: false
            property bool isSettingUp: false
            property var view: null
            property string photoId: ""
            property var info: null
            property var settings: ({ showDateAndPlace: true, showPeople: true, hiddenPhotos: [] })
            property var done: []
            signal settingsRequested()
            signal noticed(int notice)

            function back() {
                done.push("back");
            }
            function next() {
                done.push("next");
            }
        }
    }
    Component { id: feeds; FakeFeed { function info(id) { return null; } } }
    Component {
        id: states
        QtObject {
            property string error: ""
            property int status: 2
        }
    }
    Component { id: configs; QtObject { property string serverUrl: ""; property int keyRevision: 0 } }
    Component { id: bars; PhotoBar { room: 400 } }
    Component { id: larges; LargePhoto { anchors.fill: parent; focus: true } }
    Component { id: largeWindows; LargeWindow {} }
    Component { id: cardSets; SourceCards { width: parent.width } }
    Component { id: disclosures; Disclosure { title: "More" } }
    Component { id: drawings; KeyDrawing { width: parent.width; host: "photos.example.org" } }
    Component { id: setups; SetupView { anchors.fill: parent } }
    Component { id: entries; SetupEntry { width: 100; height: 100 } }

    function initTestCase() {
        compare(Qt.application.layoutDirection, Qt.RightToLeft, "run with -reverse");
    }

    function made(component, properties) {
        const holder = createTemporaryObject(holders, test);
        const item = createTemporaryObject(component, holder, properties || {});
        waitForRendering(holder);
        return item;
    }

    function largeParts() {
        return {
            actions: createTemporaryObject(actionSets, test),
            feed: createTemporaryObject(feeds, test),
            widgetState: createTemporaryObject(states, test)
        };
    }

    function test_bar() {
        const bar = made(bars, { actions: createTemporaryObject(actionSets, test), pointed: true });
        const back = findChild(bar, "back");
        const next = findChild(bar, "next");
        verify(back.x > next.x, "back stands on the right");
        compare(back.icon.name, "go-next");
        compare(next.icon.name, "go-previous");
    }

    function test_largeKeys() {
        const parts = largeParts();
        const large = made(larges, parts);
        large.forceActiveFocus();
        keyClick(Qt.Key_Left);
        keyClick(Qt.Key_Right);
        compare(parts.actions.done, ["next", "back"]);
    }

    function test_largeWindow() {
        const window = createTemporaryObject(largeWindows, test, largeParts());
        window.open(test);
        const content = findChild(window, "content");
        tryVerify(function() { return content.item !== null && content.item.width > 0; });
        const closer = findChild(content.item, "closer");
        verify(closer.x < content.item.width / 2, "close stands on the left");
        window.close();
    }

    function test_setupWindow() {
        const entry = made(entries, { settings: createTemporaryObject(configs, test) });
        const popup = findChild(entry, "setupWindow");
        popup.show();
        const content = findChild(popup, "setupContent");
        verify(content.LayoutMirroring.enabled);
        verify(content.LayoutMirroring.childrenInherit);
        popup.close();
    }

    function test_setupButtons() {
        const setup = made(setups, { settings: createTemporaryObject(configs, test) });
        compare(findChild(setup, "back").icon.name, "go-next");
        compare(findChild(setup, "next").icon.name, "go-previous");
    }

    function test_cardKeys() {
        const cards = made(cardSets, { kind: Source.Kind.FAVORITES });
        const chosen = createTemporaryObject(spies, test, { target: cards, signalName: "chosen" });
        cards.focusChosen();
        keyClick(Qt.Key_Left);
        compare(chosen.signalArguments[0][0], Source.Kind.RANDOM);
        cards.focusChosen();
        keyClick(Qt.Key_Right);
        compare(chosen.signalArguments[1][0], Source.Kind.RECENT);
    }
    Component { id: spies; SignalSpy {} }

    function test_frameKeys() {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", "http://127.0.0.1:18283/v4/api/source?file=configLook.qml", false);
        xhr.send();
        const code = xhr.responseText.replace(/Kirigami\.FormData\.\w+:[^\n}]*/g, "");
        const holder = createTemporaryObject(holders, test);
        const page = createTemporaryQmlObject(code, holder,
                                              String(Qt.resolvedUrl("../../contents/ui/page.qml")));
        page.width = holder.width;
        const rounded = findAll(page, function(i) {
            return i instanceof QQC2.AbstractButton && i.objectName === "rounded";
        })[0];
        rounded.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Left);
        compare(page.cfg_frameStyle, "plasma");
    }

    function test_disclosureArrow() {
        const disclosure = made(disclosures);
        const button = findAll(disclosure, function(i) { return i.text === "More" && i.icon; })[0];
        compare(button.icon.name, "arrow-left");
    }

    // The sketch of Immich's page keeps all its words on one side.
    function test_keyDrawing() {
        const drawing = made(drawings);
        const lines = findAll(drawing, function(i) { return i.isMarked !== undefined; });
        compare(lines.length, 5);
        for (const line of lines) {
            compare(line.effectiveHorizontalAlignment, Text.AlignRight, line.text);
        }
    }
}
