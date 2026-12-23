import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

import "Kante"
import "FrameStyles.js" as Frames

SettingsPage {
    id: lookPage

    // A tap anywhere on a switch's line switches it: a large target. No second control, so
    // Tab and the screen reader meet the switch alone.
    component RowTap: TapHandler {
        required property Item row
        required property QQC2.Switch box

        parent: row
        onTapped: function(point) {
            // The switch handles its own taps.
            if (box.contains(box.mapFromItem(row, point.position))) {
                return;
            }
            box.toggle();
            box.toggled();
        }
    }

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

        KanteSectionLabel {
            Layout.fillWidth: true
            text: i18n("Frame")
        }

        // Each tile shows its frame small; the preview above shows the chosen one in full.
        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing

            Repeater {
                model: [
                    { style: Frames.Frame.ROUNDED, name: i18n("Rounded corners, no frame") },
                    { style: Frames.Frame.PLASMA, name: i18n("Plasma frame") },
                    { style: Frames.Frame.PASSEPARTOUT, name: i18n("Passepartout") }
                ]

                KanteOptionTile {
                    required property var modelData

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    // Equal widths, whatever the names' lengths.
                    Layout.preferredWidth: 1
                    objectName: modelData.style
                    text: modelData.name
                    checked: cfg_frameStyle === modelData.style
                    onClicked: cfg_frameStyle = modelData.style

                    media: LookPreview {
                        Layout.fillWidth: true
                        Layout.preferredHeight: Kirigami.Units.gridUnit * 5
                        frameStyle: modelData.style
                        showDateAndPlace: false
                        showPeople: false
                        // The tile has the name already.
                        Accessible.ignored: true
                    }
                }
            }
        }

        KanteSettingGroup {
            Layout.fillWidth: true
            title: i18n("On the photo")

            KanteSettingRow {
                id: dateRow
                Layout.fillWidth: true
                title: i18n("Date and place")

                RowTap {
                    row: dateRow
                    box: dateSwitch
                }

                KanteSwitch {
                    id: dateSwitch
                    objectName: "dateAndPlace"
                    checked: cfg_showDateAndPlace
                    Accessible.name: i18n("Date and place")
                    onToggled: cfg_showDateAndPlace = checked
                    Keys.onReturnPressed: { toggle(); toggled(); }
                    Keys.onEnterPressed: { toggle(); toggled(); }
                }
            }

            KanteSettingRow {
                id: peopleRow
                Layout.fillWidth: true
                title: i18n("People")

                RowTap {
                    row: peopleRow
                    box: peopleSwitch
                }

                KanteSwitch {
                    id: peopleSwitch
                    objectName: "people"
                    checked: cfg_showPeople
                    Accessible.name: i18n("People")
                    onToggled: cfg_showPeople = checked
                    Keys.onReturnPressed: { toggle(); toggled(); }
                    Keys.onEnterPressed: { toggle(); toggled(); }
                }
            }
        }

        KanteSettingRow {
            Layout.fillWidth: true
            title: i18n("Opacity")

            RowLayout {
                spacing: Kirigami.Units.smallSpacing

                QQC2.Slider {
                    id: opacitySlider
                    from: 0.1; to: 1.0; stepSize: 0.05
                    value: cfg_widgetOpacity
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 10
                    onMoved: cfg_widgetOpacity = value
                    Accessible.name: i18n("Opacity")
                }

                QQC2.Label {
                    text: Math.round(opacitySlider.value * 100) + "%"
                    Layout.minimumWidth: Kirigami.Units.gridUnit * 2
                }
            }
        }
    }
}
