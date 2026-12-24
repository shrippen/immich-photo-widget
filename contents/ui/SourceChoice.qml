import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

import "PhotoSource.js" as Source

/**
 * Where the photos come from, as the page "Photos" and the setup show it: the cards, and below
 * them what the chosen source lets choose.
 *
 *   values ──► SourceCards ─────────────────► picked({ contentSource })
 *        └───► picker of the source's Pick ─► picked({ albumId, albumName })
 */
ColumnLayout {
    id: picking

    // The ServerLink that lists albums and people
    required property var link
    property string serverUrl
    property int revision: 0
    // The settings of Source.valuesOf()
    property var values: ({})
    // The rights the key lacks: the card of a source that needs one says so.
    property var lacking: []

    // The list of a source whose right the key lacks
    enum Unallowed { SHOWN, HIDDEN }
    property int unallowed: SourceChoice.Unallowed.SHOWN

    // What to ask for while nothing is chosen; "" where there is nothing to choose
    readonly property string ask: ({
        [Source.Kind.ALBUM]: i18n("Choose at least one album."),
        [Source.Kind.PEOPLE]: i18n("Choose at least one person."),
        [Source.Kind.THEMES]: i18n("Choose at least one theme or type a word.")
    })[_source.kind] || ""

    readonly property var _source: Source.row(values.contentSource)

    // The settings that change with a click
    signal picked(var changes)
    // A tile of a list got the focus; the page has to show it.
    signal focused(Item tile)

    // The keys start at the chosen card.
    function focusChosen() {
        cards.focusChosen();
    }

    function _isListed(pick) {
        const isHidden = unallowed === SourceChoice.Unallowed.HIDDEN && lacking.includes(_source.right);
        return _source.pick === pick && !isHidden;
    }

    Layout.fillWidth: true
    spacing: Kirigami.Units.largeSpacing

    SourceCards {
        id: cards
        Layout.fillWidth: true
        kind: picking.values.contentSource || ""
        lacking: picking.lacking
        onChosen: function(kind) {
            picking.picked({ contentSource: kind });
        }
    }

    AlbumPicker {
        link: picking.link
        wanted: picking._isListed(Source.Pick.ALBUM)
        serverUrl: picking.serverUrl
        revision: picking.revision
        idText: picking.values.albumId || ""
        names: picking.values.albumName || []
        onFocused: function(tile) {
            picking.focused(tile);
        }
        onChosen: function(idText, names) {
            picking.picked({ albumId: idText, albumName: names });
        }
    }

    PeoplePicker {
        link: picking.link
        wanted: picking._isListed(Source.Pick.PERSON)
        serverUrl: picking.serverUrl
        revision: picking.revision
        idText: picking.values.personId || ""
        names: picking.values.personName || []
        onFocused: function(tile) {
            picking.focused(tile);
        }
        onChosen: function(idText, names) {
            picking.picked({ personId: idText, personName: names });
        }
    }

    ThemePicker {
        objectName: "themePicker"
        wanted: picking._isListed(Source.Pick.THEMES)
        themes: picking.values.themes || ""
        word: picking.values.themeWord || ""
        onChosen: function(themes) {
            picking.picked({ themes: themes });
        }
        onTyped: function(word) {
            picking.picked({ themeWord: word });
        }
    }
}
