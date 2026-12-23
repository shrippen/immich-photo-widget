import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

import "FrameStyles.js" as Frames

SettingsPage {
    id: lookPage

    ColumnLayout {
        anchors { left: parent.left; right: parent.right; top: parent.top }
        spacing: Kirigami.Units.largeSpacing

        LookPreview {
            Layout.fillWidth: true
            frameStyle: lookPage.cfg_frameStyle
            showDateAndPlace: lookPage.cfg_showDateAndPlace
            showPeople: lookPage.cfg_showPeople
            photoOpacity: lookPage.cfg_widgetOpacity
        }

        Kirigami.FormLayout {
            Layout.fillWidth: true

            ColumnLayout {
                id: frames

                Kirigami.FormData.label: i18n("Frame:")
                Kirigami.FormData.buddyFor: frameButtons.itemAt(0)
                spacing: Kirigami.Units.smallSpacing

                Repeater {
                    id: frameButtons
                    model: [
                        { style: Frames.Frame.ROUNDED, name: i18n("Rounded corners, no frame") },
                        { style: Frames.Frame.PLASMA, name: i18n("Plasma frame") },
                        { style: Frames.Frame.PASSEPARTOUT, name: i18n("Passepartout") }
                    ]

                    QQC2.RadioButton {
                        required property var modelData

                        objectName: modelData.style
                        text: modelData.name
                        checked: cfg_frameStyle === modelData.style
                        onToggled: cfg_frameStyle = modelData.style
                        // Choosing again must not unchoose, as toggle() would.
                        Keys.onReturnPressed: cfg_frameStyle = modelData.style
                        Keys.onEnterPressed: cfg_frameStyle = modelData.style
                    }
                }
            }

            QQC2.CheckBox {
                Kirigami.FormData.label: i18n("On the photo:")
                objectName: "dateAndPlace"
                text: i18n("Date and place")
                checked: cfg_showDateAndPlace
                onToggled: cfg_showDateAndPlace = checked
                Keys.onReturnPressed: { toggle(); toggled(); }
                Keys.onEnterPressed: { toggle(); toggled(); }
            }

            QQC2.CheckBox {
                objectName: "people"
                text: i18n("People")
                checked: cfg_showPeople
                onToggled: cfg_showPeople = checked
                Keys.onReturnPressed: { toggle(); toggled(); }
                Keys.onEnterPressed: { toggle(); toggled(); }
            }

            RowLayout {
                Kirigami.FormData.label: i18n("Opacity:")
                spacing: Kirigami.Units.smallSpacing

                QQC2.Slider {
                    id: opacitySlider
                    from: 0.1; to: 1.0; stepSize: 0.05
                    value: cfg_widgetOpacity
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 10
                    onMoved: cfg_widgetOpacity = value
                    Accessible.name: i18n("Opacity:")
                }

                QQC2.Label {
                    text: Math.round(opacitySlider.value * 100) + "%"
                    Layout.minimumWidth: Kirigami.Units.gridUnit * 2
                }
            }
        }
    }
}
