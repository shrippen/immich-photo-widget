import QtQuick
import QtQuick.Controls as QQC2
import QtTest
import "../../contents/ui/FrameStyles.js" as Frames

// Longer words than the English ones must not be cut off, in any shipped language.
PhotosCase {
    id: test
    name: "LongWords"

    property var languages: ({})
    property var table: ({})

    function i18n(text) {
        const args = Array.from(arguments).slice(1);
        return (table[text] || text).replace(/%(\d)/g, function(all, n) { return args[n - 1]; });
    }

    function initTestCase() {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", "http://127.0.0.1:18283/v4/api/source?file=translations.json", false);
        xhr.send();
        languages = JSON.parse(xhr.responseText);
    }

    function test_frameNames_data() {
        const all = ["en", "de", "es", "fi", "fr", "it", "ja", "nb", "nl", "pl", "pt_BR", "ru", "sv",
                     "uk", "zh_CN"];
        return all.map(function(language) { return { tag: language }; });
    }

    // The names on the frame tiles, at the widths a settings window has.
    function test_frameNames(data) {
        table = languages[data.tag] || ({});
        const xhr = new XMLHttpRequest();
        xhr.open("GET", "http://127.0.0.1:18283/v4/api/source?file=configLook.qml", false);
        xhr.send();
        const code = xhr.responseText.replace(/Kirigami\.FormData\.\w+:[^\n}]*/g, "");
        const page = createTemporaryQmlObject(code, test,
                                              String(Qt.resolvedUrl("../../contents/ui/page.qml")));
        for (let width = 300; width <= 700; width += 10) {
            page.width = width;
            waitForPolish(test.Window.window);
            for (const style of Object.values(Frames.Frame)) {
                const tile = findAll(page, function(i) {
                    return i instanceof QQC2.AbstractButton && i.objectName === style;
                })[0];
                const name = findAll(tile, function(i) { return i instanceof Text && i.text === tile.text; })[0];
                tryVerify(function() { return !name.truncated; }, 500, style + " at " + width + ": " + tile.text);
            }
        }
    }
}
