import QtQuick
import QtTest
import "../../contents/ui"
import "../../contents/ui/ErrorKinds.js" as Errors

// In a small widget nothing of a message sticks out: icon and button say it.
TestCase {
    id: test
    name: "MessageSizes"
    when: windowShown
    width: 480
    height: 320
    visible: true

    // Longer than the English texts, as the stubs have a smaller font than Breeze and German is
    // longer: "Alle Fotos versteckt" takes three lines in 80 pixels.
    function i18n(text) {
        return text + " " + text;
    }

    Component { id: views; MessageView {} }

    // Every visible part that draws something, at any depth.
    function parts(item) {
        let found = [];
        for (const child of item.children) {
            if (!child.visible || child.opacity === 0) {
                continue;
            }
            if (child.text !== undefined || child.source !== undefined || child.objectName === "cornerNote") {
                found.push(child);
            }
            if (child.objectName !== "button") {
                found = found.concat(parts(child));
            }
        }
        return found;
    }

    function test_nothingSticksOut_data() {
        const rows = [];
        for (const name in Errors.ErrorKind) {
            const kind = Errors.ErrorKind[name];
            if (kind === Errors.ErrorKind.NONE) {
                continue;
            }
            for (const size of [[80, 80], [150, 110]]) {
                for (const hasPhoto of [false, true]) {
                    rows.push({ tag: kind + " " + size.join("x") + (hasPhoto ? " photo" : ""),
                                kind: kind, w: size[0], h: size[1], hasPhoto: hasPhoto });
                }
            }
        }
        return rows;
    }

    function test_nothingSticksOut(data) {
        const view = createTemporaryObject(views, test, {
            problem: data.kind, width: data.w, height: data.h, hasPhoto: data.hasPhoto
        });
        wait(0);
        for (const item of parts(view)) {
            const at = item.mapToItem(view, 0, 0);
            verify(at.x >= 0 && at.y >= 0 && at.x + item.width <= data.w && at.y + item.height <= data.h,
                   item + " " + at.x + "," + at.y + " " + item.width + "x" + item.height);
        }
    }

    // Small: no words but on the button, which names itself also as an icon.
    function test_smallIsIconAndButton_data() {
        return test_nothingSticksOut_data().filter(function(r) { return !r.hasPhoto; });
    }

    function test_smallIsIconAndButton(data) {
        const view = createTemporaryObject(views, test, { problem: data.kind, width: data.w, height: data.h });
        const button = findChild(view, "button");
        verify(button.visible);
        compare(button.Accessible.name, button.text);
        verify(button.text !== "");
        verify(!findChild(view, "heading").visible);
        verify(!findChild(view, "sentence").visible);
    }
}
