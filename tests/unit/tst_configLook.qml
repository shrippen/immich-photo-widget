import QtQuick
import QtQuick.Controls as QQC2
import QtTest

TestCase {
    id: test
    name: "ConfigLook"
    when: windowShown
    width: 600
    height: 800
    visible: true

    SignalSpy { id: frameChanges; signalName: "cfg_frameStyleChanged" }
    SignalSpy { id: opacityChanges; signalName: "cfg_widgetOpacityChanged" }

    // Other words for some texts, as by a longer language or a large font.
    property var words: ({})

    function i18n(source) {
        const text = words[source] || source;
        const args = Array.from(arguments).slice(1);
        return text.replace(/%(\d)/g, function(all, n) { return args[n - 1]; });
    }

    // The page as shipped, without the row labels: only Kirigami itself can attach those.
    function openPage() {
        const request = new XMLHttpRequest();
        request.open("GET", "http://127.0.0.1:18283/v4/api/source?file=configLook.qml");
        request.send();
        tryCompare(request, "readyState", XMLHttpRequest.DONE);

        const code = request.responseText.replace(/Kirigami\.FormData\.\w+:[^\n}]*/g, "");
        const page = createTemporaryQmlObject(code, test,
                                              String(Qt.resolvedUrl("../../contents/ui/page.qml")));
        page.width = width;
        page.height = height;
        frameChanges.target = page;
        frameChanges.clear();
        opacityChanges.target = page;
        opacityChanges.clear();
        return page;
    }

    // The first item below item that accepts() takes.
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

    function button(page, style) {
        return find(page, function(i) { return i instanceof QQC2.AbstractButton && i.objectName === style; });
    }

    // The cut photo of the preview, the first one; a tile has the name "rounded", too.
    function photoLayer(page) {
        return find(page, function(i) { return i.objectName === "photo"; }).parent;
    }

    function slider(page) {
        return find(page, function(i) { return i instanceof QQC2.Slider; });
    }

    function part(page, name) {
        return find(page, function(i) { return i.objectName === name; });
    }

    function cleanup() {
        words = ({});
    }

    // A long word in a frame's name is not broken: the tiles then stand below each other.
    function test_longFrameName() {
        const word = "Passepartoutrahmeneinfassung";
        words = { "Passepartout": word };
        const page = openPage();
        waitForRendering(page, 100);

        const tile = button(page, "passepartout");
        const name = find(tile, function(i) { return i instanceof Text && i.text === word; });
        compare(name.lineCount, 1);
    }

    // What Plasma writes shows, and showing it writes nothing back.
    function test_stored() {
        const page = openPage();
        page.cfg_widgetOpacity = 0.5;
        page.cfg_frameStyle = "plasma";

        compare(button(page, "plasma").checked, true);
        compare(button(page, "rounded").checked, false);
        compare(slider(page).value, 0.5);
        compare(part(page, "frame").visible, true);
        compare(photoLayer(page).opacity, 0.5);
        compare(part(page, "photo").opacity, 1);
        compare(frameChanges.count, 1);
        compare(opacityChanges.count, 1);
    }

    function test_frames_data() {
        return [
            { tag: "rounded", plasma: false, mat: false },
            { tag: "plasma", plasma: true, mat: false },
            { tag: "passepartout", plasma: false, mat: true }
        ];
    }

    // Each tile chooses its frame, and the preview shows it.
    function test_frames(data) {
        const page = openPage();
        page.cfg_frameStyle = data.tag === "rounded" ? "plasma" : "rounded";

        mouseClick(button(page, data.tag));
        compare(page.cfg_frameStyle, data.tag);
        compare(part(page, "frame").visible, data.plasma);
        compare(part(page, "mat").visible, data.mat);
    }

    function test_framesByKey() {
        const page = openPage();
        compare(button(page, "rounded").checked, true);

        button(page, "passepartout").forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Space);
        compare(page.cfg_frameStyle, "passepartout");

        button(page, "plasma").forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        compare(page.cfg_frameStyle, "plasma");
    }

    // Enter or Space on the chosen frame must not take the choice away.
    function test_chosenFrameStays_data() {
        return [{ tag: "return", key: Qt.Key_Return }, { tag: "enter", key: Qt.Key_Enter },
                { tag: "space", key: Qt.Key_Space }];
    }

    function test_chosenFrameStays(data) {
        const page = openPage();
        button(page, "rounded").forceActiveFocus(Qt.TabFocusReason);
        keyClick(data.key);
        compare(button(page, "rounded").checked, true);
        compare(page.cfg_frameStyle, "rounded");
    }

    // The preview shows what the two switches switch on.
    function test_caption() {
        const page = openPage();
        const text = part(page, "caption");
        verify(text.text.includes("Hamburg") && text.text.includes("Ruth"));

        mouseClick(part(page, "dateAndPlace"));
        compare(page.cfg_showDateAndPlace, false);
        verify(!text.text.includes("Hamburg"));

        part(page, "people").forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        compare(page.cfg_showPeople, false);
        compare(text.text, "");
    }

    // The whole line switches, once, also where the switch itself is hit.
    function test_wholeRow_data() {
        return [{ tag: "dateAndPlace", cfg: "cfg_showDateAndPlace" }, { tag: "people", cfg: "cfg_showPeople" }];
    }

    function test_wholeRow(data) {
        const page = openPage();
        const box = part(page, data.tag);
        // The row, seen from the switch in it
        let row = box.parent;
        while (row.isSetting !== true) {
            row = row.parent;
        }

        mouseClick(row, 10, row.height / 2);
        compare(page[data.cfg], false);
        compare(box.checked, false);

        mouseClick(row, row.width / 2, row.height / 2);
        compare(page[data.cfg], true);

        mouseClick(box);
        compare(page[data.cfg], false);
        compare(box.checked, false);

        const touch = touchEvent(row);
        touch.press(0, row, 10, row.height / 2).commit();
        touch.release(0, row, 10, row.height / 2).commit();
        compare(page[data.cfg], true);
    }

    function test_opacity() {
        const page = openPage();
        slider(page).forceActiveFocus();
        keyClick(Qt.Key_Left);

        fuzzyCompare(page.cfg_widgetOpacity, 0.95, 0.001);
        fuzzyCompare(photoLayer(page).opacity, 0.95, 0.001);
        compare(part(page, "photo").opacity, 1);
    }
}
