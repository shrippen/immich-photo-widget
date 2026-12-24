import QtQuick
import QtTest
import "../unit"
import "../../contents/ui"

// Months and times as the system writes them. tests/run.sh runs this once for each locale, with
// the texts shipped for its language.
PhotosCase {
    id: test
    name: "Formats"

    readonly property var expected: ({
        en_US: { month: "June 2019", time: /^3:00\sPM$/ },
        de_DE: { month: "Juni 2019", time: /^15:00$/ },
        pl_PL: { month: "czerwiec 2019", time: /^15:00$/ },
        ru_RU: { month: "июнь 2019", time: /^15:00$/ },
        ja_JP: { month: "2019年6月", time: /^15:00$/ }
    })

    property var table: ({})

    Component { id: captions; PhotoCaption { width: test.width } }

    function i18n(text) {
        const args = Array.from(arguments).slice(1);
        return (table[text] || text).replace(/%(\d)/g, function(all, n) { return args[n - 1]; });
    }

    function initTestCase() {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", "http://127.0.0.1:18283/v4/api/source?file=translations.json", false);
        xhr.send();
        const all = JSON.parse(xhr.responseText);
        table = all[Qt.locale().name.split("_")[0]] || ({});
        verify(expected[Qt.locale().name], "no expectation for " + Qt.locale().name);
    }

    function test_month() {
        const info = { taken: "2019-06-15T12:00:00", place: "", people: [] };
        const caption = createTemporaryObject(captions, test, { info: info });
        compare(caption.text, expected[Qt.locale().name].month);
    }

    function test_hourOfNewPhoto() {
        const page = openPage({ cfg_viewMode: "daily", cfg_dailyResetHour: 15 });
        const spins = findAll(page, function(i) { return i.textFromValue !== undefined; });
        const hour = spins.find(function(spin) { return spin.to === 23; });
        const shown = hour.textFromValue(15, hour.locale);
        verify(expected[Qt.locale().name].time.test(shown), shown);
    }
}
