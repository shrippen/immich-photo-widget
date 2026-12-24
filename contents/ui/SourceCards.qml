import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

import "PhotoSource.js" as Source

/**
 * Chooses where the photos come from: one card per source, at least one chosen. Used like check
 * boxes: a click, Space or Enter adds or takes out a card, the arrow keys move the focus.
 */
GridLayout {
    id: cards

    // The setting, e.g. "recent album"
    property string kind
    // The rights the key lacks: the card of a source that needs one says so.
    property var lacking: []
    // The new setting after a click
    signal chosen(string kind)

    function nameOf(kind) {
        return kind ? _looks[kind].name : "";
    }

    // The keys start at the first chosen card.
    function focusChosen() {
        const at = Source.SOURCES.findIndex(function(source) { return source.kind === cards._kinds[0]; });
        repeater.itemAt(at).forceActiveFocus(Qt.TabFocusReason);
    }

    // Cards beside each other, as many as fit
    readonly property int _cardWidth: Kirigami.Units.gridUnit * 11
    // Unknown ones, e.g. a typo in the config file, are passed over.
    readonly property var _kinds: Source.kinds(kind)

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
            readonly property bool isChosen: cards._kinds.includes(modelData.kind)
            readonly property string note: cards.lacking.includes(modelData.right)
                                           ? texts.missing([modelData.right]) : ""

            objectName: modelData.kind
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: cards._cardWidth
            icon.name: look.icon
            text: look.name
            hint: look.text
            // Several may be chosen.
            checkable: true
            autoExclusive: false
            checked: isChosen
            footRoom: note === "" ? 0 : noteText.implicitHeight + Kirigami.Units.smallSpacing

            Accessible.description: note === "" ? look.text : look.text + " " + note
            Accessible.role: Accessible.CheckBox
            Accessible.checkable: true
            Accessible.checked: isChosen
            Accessible.onPressAction: clicked()
            Accessible.onToggleAction: clicked()

            onClicked: {
                cards.chosen(Source.toggle(cards.kind, modelData.kind));
                // The click itself toggled the mark, also where the last card has to stay.
                checked = Qt.binding(function() { return card.isChosen; });
            }
            Keys.onLeftPressed: cards._move(index, -cards._rightward)
            Keys.onUpPressed: cards._move(index, -1)
            Keys.onRightPressed: cards._move(index, cards._rightward)
            Keys.onDownPressed: cards._move(index, 1)

            // Only shows the state, as on the tiles; a click on it is a click on the card.
            QQC2.CheckBox {
                anchors { top: parent.top; right: parent.right; margins: Kirigami.Units.smallSpacing * 2 }
                focusPolicy: Qt.NoFocus
                checkable: false
                checked: card.isChosen
                onClicked: card.clicked()
                Accessible.ignored: true
            }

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
