import QtQuick
import QtTest
import "../../contents/ui"
import "../../contents/ui/ErrorKinds.js" as Errors

// A new kind of error needs a whole row in ErrorTexts, else something general would be said.
TestCase {
    id: test
    name: "ErrorRows"

    readonly property var texts: ["title", "icon", "text", "sentence", "settings", "list", "setup"]
    // Never empty; an empty one of the others stands for the text or the refusal.
    readonly property var always: ["title", "icon", "text"]

    Component { id: tables; ErrorTexts {} }

    function i18n(text) {
        return text;
    }

    function test_every_kind_has_a_row() {
        const rows = createTemporaryObject(tables, test)._rows;
        const kinds = Object.values(Errors.ErrorKind);
        compare(Object.keys(rows).sort(), kinds.slice().sort());

        for (const kind of kinds) {
            const row = rows[kind];
            compare(Object.keys(row).sort(), texts.concat(["needsSettings"]).sort(), "fields of " + kind);
            compare(typeof row.needsSettings, "boolean", "needsSettings of " + kind);
            for (const field of texts) {
                compare(typeof row[field], "string", field + " of " + kind);
            }
            for (const field of always) {
                verify(row[field] !== "", field + " of " + kind);
            }
        }
    }
}
