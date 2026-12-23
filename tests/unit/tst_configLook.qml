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

    SignalSpy { id: borderChanges; signalName: "cfg_noBorderChanged" }
    SignalSpy { id: opacityChanges; signalName: "cfg_widgetOpacityChanged" }

    function i18n(text, value) {
        return text.replace("%1", value);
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
        borderChanges.target = page;
        borderChanges.clear();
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

    function box(page) {
        return find(page, function(i) { return i instanceof QQC2.CheckBox; });
    }

    function slider(page) {
        return find(page, function(i) { return i instanceof QQC2.Slider; });
    }

    function part(page, name) {
        return find(page, function(i) { return i.objectName === name; });
    }

    // What Plasma writes shows, and showing it writes nothing back.
    function test_stored() {
        const page = openPage();
        page.cfg_widgetOpacity = 0.5;
        page.cfg_noBorder = true;

        compare(box(page).checked, false);
        compare(slider(page).value, 0.5);
        compare(part(page, "frame").visible, false);
        compare(part(page, "photo").opacity, 0.5);
        compare(borderChanges.count, 1);
        compare(opacityChanges.count, 1);
    }

    function test_border() {
        const page = openPage();
        compare(box(page).checked, true);
        verify(part(page, "frame").visible);

        mouseClick(box(page));
        compare(page.cfg_noBorder, true);
        compare(part(page, "frame").visible, false);

        mouseClick(box(page));
        compare(page.cfg_noBorder, false);
    }

    function test_opacity() {
        const page = openPage();
        slider(page).forceActiveFocus();
        keyClick(Qt.Key_Left);

        fuzzyCompare(page.cfg_widgetOpacity, 0.95, 0.001);
        fuzzyCompare(part(page, "photo").opacity, 0.95, 0.001);
    }
}
