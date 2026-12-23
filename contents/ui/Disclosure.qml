import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

/** A title that shows or hides what stands below it. Children go below the title. */
ColumnLayout {
    id: disclosure

    property string title
    property bool open: false
    default property alias content: body.data

    spacing: Kirigami.Units.smallSpacing

    QQC2.Button {
        flat: true
        text: disclosure.title
        icon.name: disclosure.open ? "arrow-down" : "arrow-right"
        onClicked: disclosure.open = !disclosure.open
        Keys.onReturnPressed: clicked()
        Keys.onEnterPressed: clicked()
    }

    ColumnLayout {
        id: body
        Layout.fillWidth: true
        visible: disclosure.open
    }
}
