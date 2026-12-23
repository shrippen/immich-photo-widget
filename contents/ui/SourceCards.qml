import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

import "PhotoSource.js" as Source

/**
 * Chooses where the photos come from: one card per source, exactly one chosen. Used like radio
 * buttons: a click, Space or Enter chooses, the arrow keys move the choice.
 */
GridLayout {
    id: cards

    property string kind
    // What is wrong with a source, below its text, e.g. { album: "The key is missing: …" }
    property var notes: ({})
    signal chosen(string kind)

    // The keys start at the chosen card.
    function focusChosen() {
        const at = Source.SOURCES.findIndex(function(source) { return source.kind === cards._kind; });
        repeater.itemAt(at).forceActiveFocus(Qt.TabFocusReason);
    }

    // Cards beside each other, as many as fit
    readonly property int _cardWidth: Kirigami.Units.gridUnit * 13
    // An unknown kind, e.g. a typo in the config file, counts as recent.
    readonly property string _kind: Source.row(kind).kind

    readonly property var _looks: ({
        [Source.Kind.RECENT]: {
            icon: "view-calendar", name: i18n("Recent"), text: i18n("What you took most recently.")
        },
        [Source.Kind.FAVORITES]: {
            icon: "love", name: i18n("Favorites"), text: i18n("Everything with a heart.")
        },
        [Source.Kind.RANDOM]: {
            icon: "media-playlist-shuffle", name: i18n("Random"), text: i18n("A mix from all years.")
        },
        [Source.Kind.ALBUM]: {
            icon: "viewimage", name: i18n("Albums"), text: i18n("Only photos from your albums.")
        },
        [Source.Kind.PEOPLE]: {
            icon: "system-users", name: i18n("People"), text: i18n("Photos with certain people.")
        }
    })

    // offset: -1 the card before, 1 the card after, around the ends
    function _move(from, offset) {
        const count = Source.SOURCES.length;
        const card = repeater.itemAt((from + offset + count) % count);
        card.forceActiveFocus(Qt.TabFocusReason);
        card.clicked();
    }

    columns: Math.max(1, Math.floor((width + columnSpacing) / (_cardWidth + columnSpacing)))
    columnSpacing: Kirigami.Units.smallSpacing
    rowSpacing: Kirigami.Units.smallSpacing
    uniformCellWidths: true

    Repeater {
        id: repeater
        model: Source.SOURCES

        QQC2.AbstractButton {
            id: card

            required property var modelData
            required property int index

            readonly property var look: cards._looks[modelData.kind]
            readonly property bool isChosen: cards._kind === modelData.kind
            readonly property string note: cards.notes[modelData.kind] || ""

            objectName: modelData.kind
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: cards._cardWidth
            padding: Kirigami.Units.largeSpacing
            focusPolicy: Qt.StrongFocus

            Accessible.role: Accessible.RadioButton
            Accessible.name: look.name
            Accessible.description: note === "" ? look.text : look.text + " " + note
            Accessible.checkable: true
            Accessible.checked: isChosen
            Accessible.onPressAction: clicked()

            onClicked: cards.chosen(modelData.kind)
            Keys.onReturnPressed: clicked()
            Keys.onEnterPressed: clicked()
            Keys.onLeftPressed: cards._move(index, -1)
            Keys.onUpPressed: cards._move(index, -1)
            Keys.onRightPressed: cards._move(index, 1)
            Keys.onDownPressed: cards._move(index, 1)

            background: Rectangle {
                radius: Kirigami.Units.cornerRadius
                color: card.isChosen ? Qt.alpha(Kirigami.Theme.highlightColor, 0.3)
                                     : Kirigami.Theme.backgroundColor
                border.width: card.visualFocus ? 2 : 1
                border.color: card.visualFocus ? Kirigami.Theme.focusColor
                            : card.isChosen || card.hovered ? Kirigami.Theme.highlightColor
                            : Qt.alpha(Kirigami.Theme.textColor, 0.2)
            }

            contentItem: RowLayout {
                spacing: Kirigami.Units.largeSpacing

                Kirigami.Icon {
                    source: card.look.icon
                    Layout.preferredWidth: Kirigami.Units.iconSizes.medium
                    Layout.preferredHeight: Kirigami.Units.iconSizes.medium
                }

                ColumnLayout {
                    spacing: 0

                    QQC2.Label {
                        Layout.fillWidth: true
                        text: card.look.name
                        font.bold: true
                        wrapMode: Text.Wrap
                    }

                    QQC2.Label {
                        Layout.fillWidth: true
                        text: card.look.text
                        wrapMode: Text.Wrap
                    }

                    QQC2.Label {
                        Layout.fillWidth: true
                        visible: card.note !== ""
                        text: card.note
                        wrapMode: Text.Wrap
                        color: Kirigami.Theme.neutralTextColor
                    }
                }
            }
        }
    }
}
