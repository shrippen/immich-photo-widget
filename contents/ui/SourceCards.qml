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
    // The rights the key lacks: the card of a source that needs one says so.
    property var lacking: []
    signal chosen(string kind)

    // The keys start at the chosen card.
    function focusChosen() {
        const at = Source.SOURCES.findIndex(function(source) { return source.kind === cards._kind; });
        repeater.itemAt(at).forceActiveFocus(Qt.TabFocusReason);
    }

    // Cards beside each other, as many as fit
    readonly property int _cardWidth: Kirigami.Units.gridUnit * 11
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
        [Source.Kind.MEMORIES]: {
            icon: "view-calendar-day", name: i18n("On this day"), text: i18n("Photos from this day in earlier years.")
        },
        [Source.Kind.ALBUM]: {
            icon: "viewimage", name: i18n("Albums"), text: i18n("Only photos from your albums.")
        },
        [Source.Kind.PEOPLE]: {
            icon: "system-users", name: i18n("People"), text: i18n("Photos with certain people.")
        },
        [Source.Kind.THEMES]: {
            icon: "edit-find", name: i18n("Themes"), text: i18n("Photos that show what you pick.")
        }
    })

    // The arrow that leads on: to the left where the cards stand right to left.
    readonly property int _rightward: cards.LayoutMirroring.enabled ? -1 : 1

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

    RightTexts {
        id: texts
    }

    Repeater {
        id: repeater
        model: Source.SOURCES

        TopTile {
            id: card

            required property var modelData
            required property int index

            readonly property var look: cards._looks[modelData.kind]
            readonly property bool isChosen: cards._kind === modelData.kind
            readonly property string note: cards.lacking.includes(modelData.right)
                                           ? texts.missing([modelData.right]) : ""

            objectName: modelData.kind
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: cards._cardWidth
            icon.name: look.icon
            text: look.name
            hint: look.text
            checked: isChosen
            footRoom: note === "" ? 0 : noteText.implicitHeight + Kirigami.Units.smallSpacing

            Accessible.description: note === "" ? look.text : look.text + " " + note
            Accessible.checkable: true
            Accessible.checked: isChosen
            Accessible.onPressAction: clicked()

            onClicked: cards.chosen(modelData.kind)
            Keys.onLeftPressed: cards._move(index, -cards._rightward)
            Keys.onUpPressed: cards._move(index, -1)
            Keys.onRightPressed: cards._move(index, cards._rightward)
            Keys.onDownPressed: cards._move(index, 1)

            // Below the hint, which Kante cuts after two lines.
            QQC2.Label {
                id: noteText
                x: card.leftPadding
                y: card.topPadding + card.implicitContentHeight + Kirigami.Units.smallSpacing
                width: card.availableWidth
                visible: card.note !== ""
                text: card.note
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                color: Kirigami.Theme.neutralTextColor
            }
        }
    }
}
