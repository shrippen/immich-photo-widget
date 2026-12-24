import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

import "Kante"

/** A title that shows or hides what stands below it. Children go below the title. */
ColumnLayout {
    id: disclosure

    property string title
    // What the page asks for; a click differs from it until this changes again.
    property bool open: false
    // A click writes here, so the page's binding to `open` stays.
    property bool _isOpen: open
    onOpenChanged: _isOpen = open
    on_IsOpenChanged: button._tell()
    default property alias content: body.data

    spacing: Kirigami.Units.smallSpacing

    KanteButton {
        id: button
        flat: true
        text: disclosure.title
        icon.name: disclosure._isOpen ? "arrow-down" : mirrored ? "arrow-left" : "arrow-right"
        // Open or closed, for who does not see the arrow. Not as checked: Qt puts the button's
        // own state over that when a screen reader starts.
        function _tell() {
            // An older Qt does not know these.
            if ("expandable" in Accessible) {
                Accessible.expandable = true;
                Accessible.expanded = disclosure._isOpen;
            }
        }
        Component.onCompleted: _tell()
        onClicked: disclosure._isOpen = !disclosure._isOpen
    }

    ColumnLayout {
        id: body
        Layout.fillWidth: true
        visible: disclosure._isOpen
    }
}
