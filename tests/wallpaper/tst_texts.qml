import QtQuick
import QtTest
import "../../build/wallpaper/contents/ui/Texts.js" as Texts
import "../../build/wallpaper/contents/ui/TextTables.js" as Tables
import "../../build/expected.js" as Expected

// The wallpaper's own translations say what gettext says, in every language.
TestCase {
    name: "Texts"

    function test_asGettext_data() {
        return Object.keys(Expected.LANGUAGES).map(function(code) { return { tag: code }; });
    }

    function test_asGettext(data) {
        const texts = Expected.LANGUAGES[data.tag];
        compare(Object.keys(Tables.TEXTS[data.tag]).length, texts.length);
        for (const [source, many, answers] of texts) {
            if (many === null) {
                compare(Texts.lookup(data.tag, source), answers[0]);
                continue;
            }
            Expected.NUMBERS.forEach(function(n, i) {
                compare(Texts.lookup(data.tag, source, many, n), answers[i], source + " " + n);
            });
        }
    }

    function test_english() {
        compare(Texts.lookup("", "Next photo"), "Next photo");
        compare(Texts.lookup("", "1 photo", "%1 photos", 1), "1 photo");
        compare(Texts.lookup("", "1 photo", "%1 photos", 0), "%1 photos");
    }

    function test_pick_data() {
        return [
            { tag: "Austrian German", list: ["de-Latn-AT", "de-AT", "de-Latn", "de"], code: "de" },
            { tag: "Chinese", list: ["zh-Hans-CN", "zh-CN", "zh-Hans", "zh"], code: "zh_CN" },
            { tag: "Brazil", list: ["pt-Latn-BR", "pt-BR"], code: "pt_BR" },
            { tag: "Portugal, then French", list: ["pt-Latn-PT", "pt", "fr-FR"], code: "fr" },
            { tag: "traditional Chinese", list: ["zh-Hant-TW", "zh"], code: "" },
            { tag: "English first", list: ["en-Latn-US", "en", "de-DE"], code: "" },
            { tag: "unknown, then German", list: ["xx", "de_DE"], code: "de" },
            { tag: "none", list: ["C"], code: "" }
        ];
    }

    function test_pick(data) {
        compare(Texts.pick(data.list), data.code);
    }

    // A value may look like a placeholder itself; a missing one stays.
    function test_fill() {
        compare(Texts.fill("%2 of %1, %3", ["%2", "one"]), "one of %2, %3");
    }
}
