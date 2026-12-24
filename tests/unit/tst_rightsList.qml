import QtQuick
import QtTest
import org.kde.kirigami as Kirigami
import "../../contents/ui"

// The rights to tick: the names in one column as wide as the longest, the purpose beside or below.
TestCase {
    id: test
    name: "RightsList"
    when: windowShown
    width: 800
    height: 700
    visible: true

    Component { id: lists; RightsList {} }

    function i18n(text) {
        const args = Array.from(arguments).slice(1);
        return text.replace(/%(\d)/g, function(all, n) { return args[n - 1]; });
    }

    function texts(item) {
        const own = item.contentWidth !== undefined && item.selectByMouse !== undefined ? [item] : [];
        return Array.from(item.children).reduce(function(all, child) { return all.concat(texts(child)); }, own);
    }

    // [name, purpose] of each right, in a large font and with this much room beside the longest
    // name. The width follows the fonts: the CI has none, and its text is narrower.
    function rows(room) {
        const list = createTemporaryObject(lists, test, { width: 800 });
        texts(list).forEach(function(label) { label.font.pixelSize = 24; });
        const names = texts(list).filter(function(label) { return !label.visible; })[0];
        list.width = Math.ceil(names.implicitWidth) + Kirigami.Units.largeSpacing + room;
        waitForRendering(list);
        const shown = texts(list).filter(function(label) { return label.visible; });
        compare(shown.length, 14);
        return [0, 2, 4, 6, 8, 10, 12].map(function(at) {
            return { name: shown[at], purpose: shown[at + 1], list: list };
        });
    }

    function at(label) {
        return label.mapToItem(test, 0, 0);
    }

    function test_beside() {
        rows(Kirigami.Units.gridUnit * 20).forEach(function(row) {
            verify(at(row.purpose).x >= at(row.name).x + row.name.contentWidth, row.name.text);
            compare(at(row.purpose).y, at(row.name).y);
        });
    }

    // Where there is no room beside the longest name.
    function test_below() {
        rows(Kirigami.Units.gridUnit * 4).forEach(function(row) {
            verify(at(row.purpose).y >= at(row.name).y + row.name.height, row.name.text);
            verify(row.purpose.width <= row.list.width);
        });
    }
}
