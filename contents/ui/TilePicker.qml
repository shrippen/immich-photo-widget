import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

import "Kante"
import "Choice.js" as Choice
import "ErrorKinds.js" as Errors

/**
 * Chooses several albums or people by their pictures. The list loads by itself, once per
 * connection.
 *
 *   wanted + connection ─► fetch() ─► _rows ─┐
 *                     chosen, but not there ─┴► search ─► grid of ChoiceTile ─► chosen()
 */
ColumnLayout {
    id: picker

    // The stored choice
    property string idText: ""
    property var names: []

    property string noneText
    // How many are chosen, e.g. "2 albums selected"; a single known name stands instead
    property string countText
    // Shown when the server has nothing to choose from
    property string emptyText
    // Something to know about these entries, above the tiles
    property string note: ""

    // Whether this list is on the page at all
    property bool wanted: true
    property string serverUrl
    property int revision: 0

    // fetch(url, callback(error, entries))
    property var fetch
    // An entry of the server -> { entryId, entryName, count (-1: unknown), pictureId, isUnlisted,
    // isTogether: an album shared with people }
    // An unlisted one, e.g. a person without a name, is only offered when it is chosen already.
    property var entryOf
    // loadPicture(url, pictureId, callback(error, dataUri))
    property var loadPicture
    property int shape: ChoiceTile.Shape.Cover
    property string iconName

    enum Progress { Loading, Ready, Failed }

    // Few entries are found faster by looking.
    readonly property int searchFrom: 9
    // The grid scrolls by itself from here on; the half row shows that there is more. Low enough
    // to leave room around it, where the wheel scrolls the page.
    readonly property real shownRows: extent === TilePicker.Extent.WHOLE && _all.length <= wholeUpTo ? Infinity : 1.5
    // WHOLE where the page is so small that two scrolled areas in each other leave no room, as in the
    // setup. Every tile of the list exists then, so a long one scrolls by itself all the same.
    enum Extent { SCROLLED, WHOLE }
    property int extent: TilePicker.Extent.SCROLLED
    readonly property int wholeUpTo: 60

    readonly property int chosenCount: _choice.ids.length
    readonly property var _choice: Choice.read(idText, names)

    // "" while there is no server to ask
    readonly property string _connection: serverUrl !== "" && revision > 0 ? serverUrl + "\n" + revision : ""
    property string _loadedFor: ""
    // The latest load. Answers to earlier ones are dropped.
    property var _latest: null
    property int _progress: TilePicker.Progress.Loading
    property string _error: Errors.ErrorKind.NONE

    property var _rows: []
    // The unlisted ones of this load, by id
    property var _unlisted: new Map()
    // Chosen, but not in the list any more; they stay until the next load, also once unchosen.
    property var _gone: []
    readonly property var _all: _gone.concat(_rows)
    readonly property bool _isReady: _connection !== "" && _progress === TilePicker.Progress.Ready
    readonly property bool _isSearchable: _isReady && _all.length >= searchFrom
    readonly property var _shown: _matching(_all, _isSearchable ? search.text : "")

    readonly property Lifetime _life: Lifetime {}

    // The new choice after a click, to be stored
    signal chosen(string idText, var names)
    // A tile got the focus and the grid shows it; the page has to show it, too.
    signal focused(Item tile)

    function _toggle(id, name) {
        const next = Choice.toggle(_choice, id, name);
        chosen(Choice.idText(next), next.names);
    }

    // Lines below a face: a second one only for a long name, one more for "No longer there".
    function _faceLines(room) {
        const isLong = _all.some(function(entry) { return nameMetrics.advanceWidth(entry.entryName) >= room; });
        return (isLong ? 2 : 1) + (_gone.length > 0 ? 1 : 0);
    }

    // For the keys only, never for the mouse: the tile would move away from under the pointer.
    function _reveal() {
        const tile = grid.currentItem ? grid.currentItem.tile : null;
        if (!tile || !tile.activeFocus) {
            return;
        }
        grid.positionViewAtIndex(grid.currentIndex, GridView.Contain);
        focused(tile);
    }

    function _matching(entries, query) {
        const wanted = query.toLocaleLowerCase();
        return entries.filter(function(entry) {
            return entry.entryName.toLocaleLowerCase().includes(wanted);
        });
    }

    function _update() {
        if (!wanted || _connection === "" || _connection === _loadedFor) {
            return;
        }
        _load();
    }

    function _load() {
        const load = {};
        const connection = _connection;
        _latest = load;
        _loadedFor = connection;
        _progress = TilePicker.Progress.Loading;
        _rows = [];
        _gone = [];
        _unlisted = new Map();
        thumbnails.reset();

        fetch(serverUrl, _life.bind(function(err, entries) {
            // Loaded again or another connection: this answer is out of date.
            if (_latest !== load || connection !== _connection) {
                return;
            }
            if (err) {
                _error = err.kind;
                _progress = TilePicker.Progress.Failed;
                return;
            }
            const all = entries.map(entryOf);
            _unlisted = new Map(all.filter(function(entry) { return entry.isUnlisted; })
                                   .map(function(entry) { return [entry.entryId, entry]; }));
            _rows = _sorted(all.filter(function(entry) { return !entry.isUnlisted; }));
            _progress = TilePicker.Progress.Ready;
            _findChosen();
        }));
    }

    function _sorted(entries) {
        return entries.sort(function(a, b) { return a.entryName.localeCompare(b.entryName); });
    }

    // What is chosen but not listed: an unlisted one gets a tile under its stored name, what the
    // server does not have stands in front as gone.
    function _findChosen() {
        if (_progress !== TilePicker.Progress.Ready) {
            return;
        }
        const known = new Set(_all.map(function(entry) { return entry.entryId; }));
        const listed = [];
        const gone = [];
        _choice.ids.forEach(function(id, at) {
            if (known.has(id)) {
                return;
            }
            const name = _choice.names[at] || "";
            const unlisted = _unlisted.get(id);
            if (unlisted) {
                listed.push(Object.assign({}, unlisted, { entryName: name }));
            } else {
                gone.push({ entryId: id, entryName: name, count: -1, pictureId: "", isGone: true });
            }
        });
        if (listed.length > 0) {
            _rows = _sorted(_rows.concat(listed));
        }
        if (gone.length > 0) {
            _gone = _gone.concat(gone);
        }
    }

    function _subtitle(entry) {
        if (entry.isGone) {
            return i18n("No longer there");
        }
        // An album's count has its videos, too, so these are not all photos.
        const count = entry.count < 0 ? "" : i18np("1 item", "%1 items", entry.count);
        return entry.isTogether ? i18n("%1 · shared", count) : count;
    }

    // Later: address and revision, or ids and names, are set one after the other.
    onWantedChanged: Qt.callLater(_update)
    on_ConnectionChanged: Qt.callLater(_update)
    on_ChoiceChanged: Qt.callLater(_findChosen)
    Component.onCompleted: Qt.callLater(_update)

    visible: wanted
    spacing: Kirigami.Units.smallSpacing
    Layout.fillWidth: true

    ThumbnailQueue {
        id: thumbnails
        load: function(pictureId, callback) {
            picker.loadPicture(picker.serverUrl, pictureId, callback);
        }
    }

    // Summary line
    QQC2.Label {
        Layout.fillWidth: true
        text: picker.chosenCount === 0
              ? picker.noneText
              : (picker.chosenCount === 1 && picker._choice.names[0]) || picker.countText
        textFormat: Text.PlainText
        elide: Text.ElideRight
    }

    QQC2.Label {
        objectName: "listNote"
        Layout.fillWidth: true
        Layout.preferredWidth: Kirigami.Units.gridUnit * 20
        visible: picker._isReady && picker.note !== ""
        text: picker.note
        wrapMode: Text.Wrap
        font: KanteStyle.smallFont
    }

    Kirigami.SearchField {
        id: search
        Layout.fillWidth: true
        visible: picker._isSearchable
    }

    QQC2.BusyIndicator {
        Layout.alignment: Qt.AlignHCenter
        visible: picker._connection !== "" && picker._progress === TilePicker.Progress.Loading
        running: visible
        Accessible.name: i18n("Connecting…")
    }

    QQC2.Label {
        objectName: "listError"
        Layout.fillWidth: true
        Layout.preferredWidth: Kirigami.Units.gridUnit * 20
        visible: retry.visible
        Accessible.role: Accessible.AlertMessage
        Accessible.name: text
        text: errorTexts.listText(picker._error)
        wrapMode: Text.Wrap
        color: Kirigami.Theme.negativeTextColor
    }

    KanteButton {
        id: retry
        visible: picker._connection !== "" && picker._progress === TilePicker.Progress.Failed
        text: i18n("Try again")
        icon.name: "view-refresh"
        onClicked: picker._load()
    }

    ErrorTexts {
        id: errorTexts
    }

    QQC2.Label {
        Layout.fillWidth: true
        Layout.preferredWidth: Kirigami.Units.gridUnit * 20
        visible: picker._isReady && picker._rows.length === 0
        text: picker.emptyText
        wrapMode: Text.Wrap
    }

    QQC2.Label {
        Layout.fillWidth: true
        visible: picker._isReady && picker._all.length > 0 && picker._shown.length === 0
        text: i18n("Nothing found.")
        wrapMode: Text.Wrap
    }

    // One line as a tile's label lays it out; with some fonts that is higher than the font's
    // line spacing (Noto Sans: 17 and 16), and a second line stuck out of the tile. All names on
    // it: letters from a fallback font, e.g. Thai, can make a line higher still.
    QQC2.Label {
        id: oneLine
        visible: false
        text: " " + picker._all.map(function(entry) { return entry.entryName; }).join(" ")
        textFormat: Text.PlainText
        font.weight: Font.DemiBold
    }

    // As the names on the tiles are written
    FontMetrics {
        id: nameMetrics
        font.weight: Font.DemiBold
    }

    // No ScrollView: that takes the wheel also where all tiles are on the page, which stood still then.
    Item {
        id: scroller

        // As high as all entries need, up to shownRows; a search does not change it.
        readonly property real rows: Math.ceil(picker._all.length / grid.columns)

        visible: picker._isReady && picker._shown.length > 0
        Layout.fillWidth: true
        Layout.preferredHeight: Math.round(Math.min(rows, picker.shownRows) * grid.cellHeight)

        GridView {
            id: grid

            // Tiles are at least this wide and fill the row.
            readonly property int tileWidth: Kirigami.Units.gridUnit * 8
            readonly property int columns: Math.max(1, Math.floor(width / tileWidth))

            anchors.fill: parent
            anchors.rightMargin: interactive ? bar.width : 0
            interactive: scroller.rows > picker.shownRows
            // Would follow `interactive`, but the arrow keys are the way to all tiles but one.
            keyNavigationEnabled: true
            QQC2.ScrollBar.vertical: QQC2.ScrollBar {
                id: bar
                parent: scroller
                anchors { top: parent.top; right: parent.right; bottom: parent.bottom }
                visible: grid.interactive
            }

            clip: true
            model: picker._shown
            cellWidth: Math.floor(width / columns)
            // Width of a tile's content: the cell without margin and padding
            readonly property int room: cellWidth - Kirigami.Units.smallSpacing * 5
            // Albums: two lines of name and the count
            readonly property int lines: picker.shape === ChoiceTile.Shape.Face ? picker._faceLines(room) : 3
            // Picture, the lines, and the space around and between them
            cellHeight: Math.round(room * 0.75) + Math.ceil(oneLine.implicitHeight) * lines
                        + Kirigami.Units.smallSpacing * 5 + KanteStyle.unit(4) * 3
            boundsBehavior: Flickable.StopAtBounds
            // Only what is on screen exists, so only its pictures are asked for.
            reuseItems: true
            // Choosing a tile makes it current: the grid would move it from under the pointer.
            // _reveal() scrolls for the keys instead.
            highlightFollowsCurrentItem: false
            // True while a click makes its tile current.
            property bool isClicking: false

            // The arrow keys
            onCurrentIndexChanged: {
                if (!isClicking) {
                    Qt.callLater(picker._reveal);
                }
            }
            cacheBuffer: 0

            // The cell around a tile keeps the tiles apart.
            delegate: Item {
                id: cell

                required property var modelData
                required property int index
                property alias tile: tile

                width: grid.cellWidth
                height: grid.cellHeight

                GridView.onPooled: tile.isPooled = true
                GridView.onReused: {
                    tile.isPooled = false;
                    tile.showPicture();
                }

                // The focus of the grid goes to the current cell and on to its tile.
                onActiveFocusChanged: {
                    if (activeFocus) {
                        tile.forceActiveFocus();
                    }
                }

                ChoiceTile {
                    id: tile

                    anchors.fill: parent
                    anchors.margins: Kirigami.Units.smallSpacing / 2
                    // Tab reaches one tile, the arrow keys the others.
                    focusPolicy: cell.GridView.isCurrentItem || activeFocus ? Qt.StrongFocus : Qt.ClickFocus

                    name: cell.modelData.entryName
                    subtitle: picker._subtitle(cell.modelData)
                    shape: picker.shape
                    iconName: cell.modelData.isGone ? "dialog-warning" : picker.iconName
                    pictureId: cell.modelData.pictureId
                    pictures: thumbnails
                    isChosen: picker._choice.ids.indexOf(cell.modelData.entryId) >= 0

                    // Tab
                    onVisualFocusChanged: {
                        if (visualFocus) {
                            Qt.callLater(picker._reveal);
                        }
                    }

                    onClicked: {
                        grid.isClicking = true;
                        grid.currentIndex = cell.index;
                        grid.isClicking = false;
                        picker._toggle(cell.modelData.entryId, cell.modelData.entryName);
                    }
                }
            }
        }
    }
}
