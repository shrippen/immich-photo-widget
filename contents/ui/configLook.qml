import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

import "Kante"
import "FrameStyles.js" as Frames

SettingsPage {
    id: lookPage

    // offset: -1 the frame before, 1 the frame after, around the ends
    function _move(from, offset) {
        const tile = frames.itemAt((from + offset + frames.count) % frames.count);
        tile.forceActiveFocus(Qt.TabFocusReason);
        tile.clicked();
    }

    FocusReveal {
        flickable: lookPage.flickable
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
                id: frames
                model: [
                    { style: Frames.Frame.ROUNDED, name: i18n("Rounded corners, no frame") },
                    { style: Frames.Frame.PLASMA, name: i18n("Plasma frame") },
                    { style: Frames.Frame.PASSEPARTOUT, name: i18n("Passepartout") }
                ]

                TopTile {
                    required property var modelData
                    required property int index

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    // Equal widths, whatever the names' lengths.
                    Layout.preferredWidth: 1
                    objectName: modelData.style
                    text: modelData.name
                    checked: cfg_frameStyle === modelData.style
                    onClicked: cfg_frameStyle = modelData.style
                    // As on the source cards: the arrow keys move the choice.
                    Keys.onLeftPressed: lookPage._move(index, -1)
                    Keys.onUpPressed: lookPage._move(index, -1)
                    Keys.onRightPressed: lookPage._move(index, 1)
                    Keys.onDownPressed: lookPage._move(index, 1)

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

            SwitchRow {
                title: i18n("Date and place")
                switchName: "dateAndPlace"
                checked: cfg_showDateAndPlace
                onToggled: cfg_showDateAndPlace = checked
            }

            SwitchRow {
                title: i18n("People")
                switchName: "people"
                checked: cfg_showPeople
                onToggled: cfg_showPeople = checked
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
