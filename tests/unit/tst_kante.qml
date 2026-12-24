import QtQuick
import QtTest
import "../../contents/ui/Kante"

// The widget wears Kante in its System kind: colours and fonts are the theme's.
TestCase {
    name: "Kante"

    function test_kindIsSystem() {
        compare(KanteStyle.kind, KanteStyle.Kind.System);
    }

    function test_rolesForwardTheTheme() {
        compare(KanteStyle.backgroundColor, "#ffffff");
        compare(KanteStyle.highlightColor, "#0000ff");
    }
}
