import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

/** A title that shows or hides what stands below it. Children go below the title. */
ColumnLayout {
    id: disclosure

    property string title
    // What the page asks for; a click differs from it until this changes again.
    property bool open: false
    // A click writes here, so the page's binding to `open` stays.
    property bool _isOpen: open
    onOpenChanged: _isOpen = open
    default property alias content: body.data

    spacing: Kirigami.Units.smallSpacing

    QQC2.Button {
        flat: true
        text: disclosure.title
        icon.name: disclosure._isOpen ? "arrow-down" : "arrow-right"
        onClicked: disclosure._isOpen = !disclosure._isOpen
        Keys.onReturnPressed: clicked()
        Keys.onEnterPressed: clicked()
    }

    ColumnLayout {
        id: body
        Layout.fillWidth: true
        visible: disclosure._isOpen
    }
}
