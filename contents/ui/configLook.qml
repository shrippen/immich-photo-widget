import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

SettingsPage {
    id: lookPage

    ColumnLayout {
        anchors { left: parent.left; right: parent.right; top: parent.top }
        spacing: Kirigami.Units.largeSpacing

        LookPreview {
            Layout.fillWidth: true
            isFramed: !lookPage.cfg_noBorder
            photoOpacity: lookPage.cfg_widgetOpacity
        }

        Kirigami.FormLayout {
            Layout.fillWidth: true

            QQC2.CheckBox {
                Kirigami.FormData.label: i18n("Border:")
                text: i18n("Show border")
                checked: !cfg_noBorder
                onToggled: cfg_noBorder = !checked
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
