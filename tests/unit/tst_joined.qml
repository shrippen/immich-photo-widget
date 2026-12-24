import QtQuick
import QtTest
import "../../contents/ui"
import "../../contents/ui/ErrorKinds.js" as Errors

// What the widget puts together from parts is joined as the language joins it, e.g. "、" in Japanese.
TestCase {
    id: test
    name: "Joined"
    when: windowShown
    width: 480
    height: 320
    visible: true

    // As a translation with other marks than the English ones
    readonly property var japanese: ({ "%1, %2": "%1、%2", "%1. %2": "%1。%2" })

    function i18n(text) {
        const args = Array.from(arguments).slice(1);
        return (japanese[text] || text).replace(/%(\d)/g, function(all, n) { return args[n - 1]; });
    }

    function i18np(one, many, count) {
        const args = Array.from(arguments).slice(2);
        return i18n.apply(null, [count === 1 ? one : many].concat(args));
    }

    Component { id: views; MessageView { width: test.width; height: test.height } }
    Component { id: captions; PhotoCaption { width: test.width } }
    Component { id: compacts; CompactPhoto { width: 40; height: 40 } }
    Component { id: rights; RightTexts {} }

    function test_names() {
        const info = { taken: "", place: "", people: ["A", "B", "C", "D"] };
        const caption = createTemporaryObject(captions, test, { info: info });
        compare(caption.text, "A、B、C and 1 other");
    }

    function test_rights() {
        const texts = createTemporaryObject(rights, test);
        compare(texts.named(["asset.read", "asset.view"]),
                "asset.read (find photos)、asset.view (show photos)");
        compare(texts.named([]), "");
    }

    function test_panel() {
        const compact = createTemporaryObject(compacts, test,
                                              { info: { taken: "", place: "Here", people: [] } });
        compare(compact.Accessible.name, "Show photo、Here");
    }

    function test_message() {
        const view = createTemporaryObject(views, test, { problem: Errors.ErrorKind.UNREACHABLE });
        const heading = findChild(view, "heading");
        const sentence = findChild(view, "sentence");
        compare(heading.parent.Accessible.name, heading.text + "。" + sentence.text);
    }
}
