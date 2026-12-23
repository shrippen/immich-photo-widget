import QtQuick
import QtTest
import "../../contents/ui"
import "../../contents/ui/ErrorKinds.js" as Errors

// Nothing of a message sticks out of the widget, and no more of it goes than needed.
TestCase {
    id: test
    name: "MessageSizes"
    when: windowShown
    width: 480
    height: 320
    visible: true

    // Longer than the English texts, as the stubs have a smaller font than Breeze and German is
    // longer: "Alle Fotos versteckt" takes three lines in 80 pixels.
    // Set for a test: every text is this one.
    property string onlyText: ""

    function i18n(text) {
        return onlyText || text + " " + text;
    }

    function cleanup() {
        onlyText = "";
    }

    Component { id: views; MessageView {} }
    Component {
        id: framed
        PhotoFrame {
            style: "passepartout"
            overlay: MessageView {
                objectName: "message"
                anchors.fill: parent
            }
        }
    }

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

    // A Column places its children just before the next frame. Until then it has no height, and
    // what is in it seems to lie in the middle of the view.
    function settle(view) {
        for (const item of [findChild(view, "heading").parent, findChild(view, "noteText").parent]) {
            if (isPolishScheduled(item)) {
                verify(waitForItemPolished(item));
            }
        }
    }

    function checkInside(view) {
        settle(view);
        for (const item of parts(view)) {
            const at = item.mapToItem(view, 0, 0);
            verify(at.x >= 0 && at.y >= 0 && at.x + item.width <= view.width
                   && at.y + item.height <= view.height,
                   item + " " + at.x + "," + at.y + " in " + view.width + "x" + view.height);
        }
    }

    // Every problem in many shapes, also narrow and tall ones.
    function test_anySize_data() {
        return test_nothingSticksOut_data().filter(function(r) { return r.w === 80; });
    }

    function test_anySize(data) {
        const view = createTemporaryObject(views, test, {
            problem: data.kind, hasPhoto: data.hasPhoto, width: 80, height: 80
        });
        for (const w of [40, 60, 80, 100, 130, 170, 240, 320]) {
            for (const h of [40, 60, 90, 130, 180, 250, 320]) {
                view.width = w;
                view.height = h;
                checkInside(view);
            }
        }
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
        checkInside(view);
    }

    // Words go only where they really have no room, and in this order: icon, sentence, heading.
    function test_wordsStay_data() {
        return test_nothingSticksOut_data().filter(function(r) { return !r.hasPhoto; });
    }

    function test_wordsStay(data) {
        const view = createTemporaryObject(views, test, { problem: data.kind, width: data.w, height: data.h });
        settle(view);
        const icon = findChild(view, "icon");
        const heading = findChild(view, "heading");
        const sentence = findChild(view, "sentence");
        const button = findChild(view, "button");
        const room = data.h - 8;
        const bare = heading.implicitHeight + button.height + 4;

        verify(button.visible);
        compare(button.Accessible.name, button.text);
        verify(button.text !== "");
        compare(heading.visible, heading.contentWidth <= heading.width && bare <= room);
        compare(sentence.visible, heading.visible && bare + sentence.implicitHeight + 4 <= room);
        verify(!icon.visible || !heading.visible || sentence.visible);
    }

    // The photo area of a passepartout is smaller than its widget, but has room for words.
    function test_passepartout_data() {
        const rows = [];
        for (const size of [[210, 300], [210, 160], [240, 180]]) {
            for (const name in Errors.ErrorKind) {
                const kind = Errors.ErrorKind[name];
                if (kind !== Errors.ErrorKind.NONE) {
                    rows.push({ tag: kind + " " + size.join("x"), kind: kind, w: size[0], h: size[1] });
                }
            }
        }
        return rows;
    }

    function test_passepartout(data) {
        const frame = createTemporaryObject(framed, test, { width: data.w, height: data.h });
        const view = findChild(frame, "message");
        view.problem = data.kind;
        checkInside(view);
        verify(findChild(view, "heading").visible);
    }

    // A heading breaks between words only: where one is too long, icon and button say it.
    function test_wholeWords_data() {
        return [{ tag: "too narrow", w: 100, h: 100, heading: false },
                { tag: "wide", w: 470, h: 300, heading: true }];
    }

    function test_wholeWords(data) {
        onlyText = "Passwortspeicherverwaltung gesperrt";
        const view = createTemporaryObject(views, test, {
            problem: Errors.ErrorKind.LOCKED, width: data.w, height: data.h
        });
        settle(view);
        compare(findChild(view, "heading").visible, data.heading);
        checkInside(view);
    }

    // The corner note has its words where they fit, else its icon, which names itself.
    function test_cornerNote_data() {
        return [{ tag: "80x80", w: 80, h: 80, words: false }, { tag: "210x160", w: 210, h: 160, words: true }];
    }

    function test_cornerNote(data) {
        const view = createTemporaryObject(views, test, {
            problem: Errors.ErrorKind.UNREACHABLE, hasPhoto: true, width: data.w, height: data.h
        });
        settle(view);
        const text = findChild(view, "noteText");
        compare(text.visible, data.words);
        compare(findChild(view, "cornerNote").Accessible.name, text.text);
        mouseMove(view, data.w - 10, data.h - 10);
        tryCompare(findChild(view, "noteTip"), "visible", !data.words);
    }
}
