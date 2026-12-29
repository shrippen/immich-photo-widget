import QtQuick
import org.kde.kirigami as Kirigami
import org.kde.plasma.components 3.0 as PlasmaComponents3

import "Kante"
import "Sizes.js" as Sizes

/**
 * Says at the bottom of the photo when and where it was taken and who is on it, e.g.
 * Hamburg, June 2019 · Lina and Ruth. What is unknown is left out.
 */
Item {
    id: caption

    // { taken, place, people } of ImmichApi, or null while unknown
    property var info: null
    property bool showDateAndPlace: true
    property bool showPeople: true
    // Also names the album the photo was chosen from
    property bool showAlbum: false
    // ONE: a narrow place, one line, the date alone where date and place do not fit.
    enum Lines { WRAPPED, ONE }
    property int lines: PhotoCaption.Lines.WRAPPED
    readonly property bool _isShort: lines === PhotoCaption.Lines.ONE && full.advanceWidth > label.width
    // A medium widget has the date only, a small one nothing.
    property string detail: Sizes.Detail.FULL
    property real cornerRadius: 0
    // Kept free below the text, e.g. for the bar.
    property real bottomRoom: 0

    readonly property string text: {
        if (!info || detail === Sizes.Detail.PHOTO) {
            return "";
        }
        return [_when(_isShort ? Sizes.Detail.DATE : detail), _who(), _from()].filter(Boolean).join(" · ");
    }
    // The sticker goes with date and place.
    readonly property bool _isNew: !!info && info.isNew === true && showDateAndPlace
                                   && detail !== Sizes.Detail.PHOTO
    // What a screen reader hears, e.g. "New in album Family · June 2019"
    readonly property string spoken: {
        if (!_isNew) {
            return text;
        }
        const news = info.album && _from() === "" ? i18n("New in album %1", info.album) : i18n("New");
        return [news, text].filter(Boolean).join(" · ");
    }
    // Where the text begins; above it the shade fades in.
    readonly property real textTop: _isNew ? sticker.y : label.y
    readonly property int namesShown: 3
    // Stage shade and stage text read on every photo, whatever the theme. With this much of the
    // shade the text keeps 4.5:1 even on pure white; 0.74 would be the least.
    readonly property real shadeOpacity: 0.8
    readonly property color shade: Qt.alpha(KanteStyle.stageColor, shadeOpacity)

    function _when(length) {
        if (!showDateAndPlace) {
            return "";
        }
        const ago = _yearsAgo();
        const date = _month(info.taken);
        // There is room for one of them.
        if (length === Sizes.Detail.DATE) {
            return ago || date;
        }
        const where = info.place && date ? i18n("%1, %2", info.place, date) : info.place || date;
        return [ago, where].filter(Boolean).join(" · ");
    }

    // e.g. "6 years ago" for a photo remembered today, else ""
    function _yearsAgo() {
        if (!info.isMemory) {
            return "";
        }
        const years = new Date().getFullYear() - Number(info.taken.slice(0, 4));
        return info.taken && years > 0 ? i18np("%1 year ago", "%1 years ago", years) : "";
    }

    // "2019-06-15T…" -> "June 2019". Read from the text: a Date would shift it into the time zone
    // of this computer, and New Year's Eve into January.
    function _month(taken) {
        const match = /^(\d{4})-(\d{2})/.exec(taken);
        if (!match) {
            return "";
        }
        const month = Number(match[2]) - 1;
        const locale = Qt.locale();
        // The month as it stands alone, e.g. Finnish "kesäkuu", not "kesäkuuta".
        const format = i18n("MMMM yyyy").replace("MMMM", "'" + locale.standaloneMonthName(month) + "'");
        return new Date(Number(match[1]), month, 1).toLocaleDateString(locale, format);
    }

    // The album the photo came from, with date and place
    function _from() {
        return showAlbum && showDateAndPlace && info.album ? i18n("from the album %1", info.album) : "";
    }

    function _who() {
        if (!showPeople || detail !== Sizes.Detail.FULL) {
            return "";
        }
        const names = info.people;
        const rest = names.length - namesShown;
        if (rest > 0) {
            const shown = names.slice(0, namesShown)
                .reduce(function(list, name) { return i18n("%1, %2", list, name); });
            return i18np("%2 and %1 other", "%2 and %1 others", rest, shown);
        }
        switch (names.length) {
        case 3:
            return i18n("%1, %2 and %3", names[0], names[1], names[2]);
        case 2:
            return i18n("%1 and %2", names[0], names[1]);
        default:
            return names.join("");
        }
    }

    visible: spoken !== ""
    implicitHeight: label.implicitHeight + bottomRoom + Kirigami.Units.largeSpacing * 3
                    + (_isNew ? sticker.height + Kirigami.Units.smallSpacing : 0)

    Behavior on bottomRoom {
        NumberAnimation {
            duration: Kirigami.Units.longDuration
        }
    }

    TextMetrics {
        id: full
        font: label.font
        text: caption.lines === PhotoCaption.Lines.ONE && caption.info ? caption._when(caption.detail) : ""
    }

    Rectangle {
        anchors.fill: parent
        radius: caption.cornerRadius
        // Full from the first line of the text on.
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.alpha(caption.shade, 0) }
            GradientStop { position: Math.min(1, caption.textTop / Math.max(1, caption.height)); color: caption.shade }
            GradientStop { position: 1; color: caption.shade }
        }
    }

    KanteSticker {
        id: sticker
        objectName: "newSticker"
        anchors {
            left: label.left
            bottom: label.top
            bottomMargin: Kirigami.Units.smallSpacing
        }
        visible: caption._isNew
        text: i18n("New")
    }

    PlasmaComponents3.Label {
        id: label
        objectName: "caption"
        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
            leftMargin: Kirigami.Units.largeSpacing
            rightMargin: Kirigami.Units.largeSpacing
            bottomMargin: caption.bottomRoom + Kirigami.Units.largeSpacing
        }
        text: caption.text
        color: KanteStyle.stageTextColor
        textFormat: Text.PlainText
        wrapMode: caption.lines === PhotoCaption.Lines.ONE ? Text.NoWrap : Text.Wrap
        maximumLineCount: caption.lines === PhotoCaption.Lines.ONE ? 1 : 2
        elide: Text.ElideRight
        Accessible.role: Accessible.StaticText
        Accessible.name: caption.spoken
    }
}
