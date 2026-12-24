import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components 3.0 as PlasmaComponents3

import "Kante"

import "Themes.js" as Themes

/**
 * Chooses themes by fixed tiles, several at once, and a word of one's own. Nothing is asked of
 * the server.
 */
ColumnLayout {
    id: picker

    // Whether the tiles are on the page at all
    property bool wanted: true
    // The stored choice, e.g. "beach snow" and "Oldtimer"
    property string themes
    property string word
    // Decides about the hint on English words, e.g. "de_DE"
    property string locale: Qt.locale().name

    // Tiles beside each other, as many as fit
    readonly property int _tileWidth: Kirigami.Units.gridUnit * 6

    readonly property var _looks: ({
        beach: { icon: "weather-clear", name: i18n("Beach") },
        snow: { icon: "weather-snow", name: i18n("Snow") },
        mountains: { icon: "viewimage", name: i18n("Mountains") },
        flowers: { icon: "flower-shape", name: i18n("Flowers") },
        animals: { icon: "animal", name: i18n("Animals") },
        food: { icon: "food", name: i18n("Food") },
        party: { icon: "food-cake", name: i18n("Celebrations") }
    })

    // Immich's usual model knows little but English; an English surface needs no hint.
    readonly property string _hint: /^(en|C$)/.test(locale)
                                    ? "" : i18n("Not the right photos? Try the English word.")

    // The new choice, to be stored
    signal chosen(string themes)
    signal typed(string word)

    visible: wanted
    spacing: Kirigami.Units.smallSpacing
    Layout.fillWidth: true

    GridLayout {
        Layout.fillWidth: true
        columns: Math.max(1, Math.floor((width + columnSpacing) / (picker._tileWidth + columnSpacing)))
        columnSpacing: Kirigami.Units.smallSpacing
        rowSpacing: Kirigami.Units.smallSpacing
        uniformCellWidths: true

        Repeater {
            // None where they are not wanted: only the lists of the chosen source have tiles.
            model: picker.wanted ? Themes.LIST : []

            ChoiceTile {
                required property var modelData

                objectName: modelData.name
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: picker._tileWidth
                name: picker._looks[modelData.name].name
                iconName: picker._looks[modelData.name].icon
                isChosen: Themes.names(picker.themes).includes(modelData.name)
                onClicked: picker.chosen(Themes.toggle(picker.themes, modelData.name))
            }
        }
    }

    PlasmaComponents3.Label {
        id: wordLabel
        Layout.fillWidth: true
        text: i18n("Or type a word of your own:")
        wrapMode: Text.Wrap
    }

    PlasmaComponents3.TextField {
        objectName: "themeWord"
        Layout.fillWidth: true
        text: picker.word
        placeholderText: i18n("e.g. bicycle")
        onTextEdited: picker.typed(text)
        Accessible.name: wordLabel.text
        Accessible.description: picker._hint
    }

    PlasmaComponents3.Label {
        objectName: "englishHint"
        Layout.fillWidth: true
        visible: picker._hint !== ""
        text: picker._hint
        font: KanteStyle.smallFont
        color: Kirigami.Theme.disabledTextColor
        wrapMode: Text.Wrap
        // The field says it.
        Accessible.ignored: true
    }
}
