import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

import "Kante"

import "PhotoSource.js" as Source
import "SourceMix.js" as Mix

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

    // How the lists of albums and people scroll
    property int extent: TilePicker.Extent.SCROLLED

    readonly property var _kinds: Source.kinds(values.contentSource)

    // The settings that change with a click
    signal picked(var changes)
    // A tile of a list got the focus; the page has to show it.
    signal focused(Item tile)

    // The keys start at the chosen card.
    function focusChosen() {
        cards.focusChosen();
    }

    // What to ask for while nothing of a source is chosen, "" where there is nothing to choose
    function askFor(kind) {
        return ({
            [Source.Kind.ALBUM]: i18n("Choose at least one album."),
            [Source.Kind.PEOPLE]: i18n("Choose at least one person."),
            [Source.Kind.THEMES]: i18n("Choose at least one theme or type a word.")
        })[kind] || "";
    }

    // The chosen source whose list is shown for this kind of choice, "" for none
    function _listed(pick) {
        const found = _kinds.find(function(kind) { return Source.row(kind).pick === pick; });
        const isHidden = found && unallowed === SourceChoice.Unallowed.HIDDEN
                         && lacking.includes(Source.row(found).right);
        return found && !isHidden ? found : "";
    }

    // Above each list where several sources are chosen, to tell them apart
    component ListHeading: KanteSectionLabel {
        property string kind
        objectName: "listHeading"
        Layout.fillWidth: true
        visible: kind !== "" && picking._kinds.length > 1
        text: cards.nameOf(kind)
        wrapMode: Text.Wrap
    }

    Layout.fillWidth: true
    spacing: Kirigami.Units.largeSpacing

    // Whether the page has the setting "Number of photos": the wallpaper's has not.
    enum Limit { NAMED, UNNAMED }
    property int limit: SourceChoice.Limit.NAMED
    readonly property string _howShared: limit === SourceChoice.Limit.NAMED
        ? i18n("Each comes equally often. Per turn as many as the smallest one has: at least %1, at most the “Number of photos”.", Mix.MIN_SHARE)
        : i18n("Each comes equally often. Per turn as many as the smallest one has, at least %1.", Mix.MIN_SHARE)

    QQC2.Label {
        Layout.fillWidth: true
        // How a mix is shared out, once there is one
        text: picking._kinds.length > 1 ? picking._howShared : i18n("You can choose more than one.")
        wrapMode: Text.Wrap
    }

    SourceCards {
        id: cards
        Layout.fillWidth: true
        kind: picking.values.contentSource || ""
        lacking: picking.lacking
        onChosen: function(kind) {
            picking.picked({ contentSource: kind });
        }
    }

    ListHeading {
        kind: picking._listed(Source.Pick.ALBUM)
    }

    AlbumPicker {
        link: picking.link
        wanted: picking._listed(Source.Pick.ALBUM) !== ""
        extent: picking.extent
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

    ListHeading {
        kind: picking._listed(Source.Pick.PERSON)
    }

    PeoplePicker {
        link: picking.link
        wanted: picking._listed(Source.Pick.PERSON) !== ""
        extent: picking.extent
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

    ListHeading {
        kind: picking._listed(Source.Pick.THEMES)
    }

    ThemePicker {
        objectName: "themePicker"
        wanted: picking._listed(Source.Pick.THEMES) !== ""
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
