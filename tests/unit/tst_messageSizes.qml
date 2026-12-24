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
    // Set for a test: every text is this one, or the one of this table.
    property string onlyText: ""
    property var table: null

    function i18n(text) {
        const args = Array.from(arguments).slice(1);
        return (table ? table[text] || text
                : onlyText || (text.startsWith("%") ? text : text + " " + text)).replace(/%(\d)/g, function(all, n) { return args[n - 1]; });
    }

    function cleanup() {
        onlyText = "";
        table = null;
    }

    // The real texts: German, and for each English one the longest of all languages.
    property var shipped: ({})

    function initTestCase() {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", "http://127.0.0.1:18283/v4/api/source?file=translations.json", false);
        xhr.send();
        const languages = JSON.parse(xhr.responseText);
        const longest = {};
        for (const language in languages) {
            for (const key in languages[language]) {
                const found = languages[language][key];
                if (typeof found === "string" && found.length > (longest[key] || key).length) {
                    longest[key] = found;
                }
            }
        }
        shipped = { german: languages.de, longest: longest };
    }

    // Says where a word would be broken: the same text, wrapped between words only.
    Component {
        id: probes
        Text {
            visible: false
            wrapMode: Text.WordWrap
        }
    }

    // Whether the words of this label fit its width, and how high they are then.
    function measure(label) {
        const probe = createTemporaryObject(probes, test, {
            text: label.text, font: label.font, width: label.width
        });
        const found = { whole: probe.contentWidth <= Math.ceil(label.width), height: label.implicitHeight };
        probe.destroy();
        return found;
    }

    // The sentence says what to do and comes first; the heading takes what is left.
    function checkWords(view) {
        checkInside(view);
        const heading = findChild(view, "heading");
        const sentence = findChild(view, "sentence");
        const button = findChild(view, "button");
        const where = view.width + "x" + view.height + " " + view.problem;
        if (!heading.parent.visible) {
            return;
        }
        const title = measure(heading);
        const what = measure(sentence);
        const room = view.height - 8 - button.height - 4;

        const says = what.whole && what.height <= room;
        compare(sentence.visible, says, "sentence " + where);
        const left = room - (says ? what.height + 4 : 0);
        compare(heading.visible, title.whole && title.height <= left, "heading " + where);
        verify(!sentence.visible || what.whole, "word broken " + where);
        compare(heading.parent.Accessible.name, heading.text + ". " + sentence.text);
    }

    function test_realTexts_data() {
        const rows = [];
        for (const language of ["german", "longest"]) {
            for (const frame of [false, true]) {
                for (const name in Errors.ErrorKind) {
                    const kind = Errors.ErrorKind[name];
                    if (kind !== Errors.ErrorKind.NONE) {
                        rows.push({ tag: language + " " + kind + (frame ? " passepartout" : ""),
                                    language: language, kind: kind, frame: frame });
                    }
                    // The longer sentence of an outage; the picture search keeps its own.
                    if (Errors.isOutage(kind) && kind !== Errors.ErrorKind.SEARCH_AWAY) {
                        rows.push({ tag: language + " " + kind + " new key" + (frame ? " passepartout" : ""),
                                    language: language, kind: kind, frame: frame, lost: true });
                    }
                }
            }
        }
        return rows;
    }

    function test_realTexts(data) {
        table = shipped[data.language];
        const item = createTemporaryObject(data.frame ? framed : views, test, { width: 80, height: 60 });
        const view = data.frame ? findChild(item, "message") : item;
        view.problem = data.kind;
        view.lostToNewKey = data.lost === true;
        if (data.lost) {
            verify(findChild(view, "sentence").text.includes("API"));
        }
        const sizes = [[130, 250], [130, 160], [174, 250], [100, 100], [210, 300]];
        for (let w = 80; w <= 330; w += 25) {
            for (let h = 60; h <= 400; h += 34) {
                sizes.push([w, h]);
            }
        }
        for (const size of sizes) {
            item.width = size[0];
            item.height = size[1];
            checkWords(view);
        }
    }

    // Where neither fits, the button still tells: by hovering and to screen readers.
    function test_buttonTells() {
        const view = createTemporaryObject(views, test, {
            problem: Errors.ErrorKind.LOCKED, width: 80, height: 80
        });
        settle(view);
        const button = findChild(view, "button");
        const sentence = findChild(view, "sentence");
        verify(!sentence.visible);
        verify(button.Accessible.description.includes(sentence.text));
        // The stub follows the offscreen platform, which has no hover.
        button.hoverEnabled = true;
        mouseMove(button);
        const tip = findChild(view, "buttonTip");
        tryCompare(tip, "visible", true);
        compare(tip.text, findChild(view, "heading").text + ". " + sentence.text + "\n" + button.text);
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
            // Kante's button carries a Translate of zero, whose float maths puts a button that
            // fills the width 0.0000003 px outside.
            const slack = 0.001;
            verify(at.x >= -slack && at.y >= -slack && at.x + item.width <= view.width + slack
                   && at.y + item.height <= view.height + slack,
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

    // Words go only where they really have no room: first the icon, then the heading, the
    // sentence last.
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

        verify(button.visible);
        compare(button.Accessible.name, button.text);
        verify(button.text !== "");
        checkWords(view);
        verify(!icon.visible || heading.visible === sentence.visible);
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
        checkWords(view);
        verify(findChild(view, "heading").visible || findChild(view, "sentence").visible);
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
