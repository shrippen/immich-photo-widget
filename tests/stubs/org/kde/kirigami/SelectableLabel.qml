import QtQuick
import QtQuick.Controls

// Stands in for Kirigami's text which can be marked and copied: a control with a text field inside,
// which a screen reader meets on its own.
Control {
    id: label

    property alias text: edit.text
    property alias wrapMode: edit.wrapMode

    contentItem: TextEdit {
        id: edit
        readOnly: true
        selectByMouse: true
        font: label.font
    }
}
