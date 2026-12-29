import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

import "Kante"
import "ErrorKinds.js" as Errors

/**
 * The photos hidden here since it opened, and before. A tick brings one back at once, taken away
 * it is hidden again.
 *
 *   settings.hiddenPhotos ─► tiles ─tick─► PhotoActions.reveal() / conceal()
 *
 * Pictures that did not come are asked for again: now and then, and once the server is back.
 */
Rectangle {
    id: page

    required property var actions
    required property var feed

    // The last hidden one first
    property var _ids: []
    readonly property var _hiddenNow: Array.from(actions.settings.hiddenPhotos)
    on_HiddenNowChanged: _addNew()

    // How long until pictures that did not come are asked for again; each time twice as long.
    property int askEvery: 10000
    readonly property int _longestWait: 300000
    property int _tries: 0
    readonly property int _wait: Math.min(askEvery * Math.pow(2, _tries), _longestWait)
    // What became of each picture, { id: _here or ErrorKind }. NONE: the server answered since.
    property var _pictures: ({})
    readonly property string _here: "here"
    // The photos with a tile. Further down nothing is asked for, so nothing is missing.
    property var _seen: []
    // Date and place come on their own way, and may be missing alone.
    readonly property bool _isIncomplete: _seen.some(function(id) {
        return page._pictures[id] !== page._here || page.feed.info(id) === null;
    })
    // That many failing at once are not broken pictures but a broken server.
    readonly property int _manyFailed: 3
    // What keeps the pictures away, to say so
    readonly property string _problem: {
        const states = _seen.map(function(id) { return page._pictures[id]; });
        const failed = states.filter(function(state) { return state && state !== page._here; });
        const all = failed.find(Errors.stopsAll);
        if (all) {
            return all;
        }
        const isServer = failed.length >= _manyFailed || !states.includes(_here);
        return isServer && failed.length > 0 ? failed[0] : Errors.ErrorKind.NONE;
    }
    readonly property Lifetime _life: Lifetime {}

    signal closeRequested()
    // Tiles without picture or words ask once more.
    signal askAgain()

    // The keys start at the first photo.
    function start() {
        grid.forceActiveFocus(Qt.TabFocusReason);
    }

    function _isShown(id) {
        return !actions.settings.hiddenPhotos.includes(id);
    }

    // One brought back keeps its tile, so a slip can be taken back.
    function _addNew() {
        const added = _hiddenNow.filter(function(id) { return !page._ids.includes(id); });
        if (added.length > 0) {
            _ids = added.reverse().concat(_ids);
        }
    }

    function _pictureEnded(pictureId, err) {
        // Deleted, or a proxy says so while Immich starts: asked for again, but no trouble to tell.
        const isAnswer = !err || err.kind === Errors.ErrorKind.GONE;
        const pictures = Object.assign({}, _pictures);
        if (isAnswer) {
            Object.keys(pictures).filter(function(id) { return pictures[id] !== page._here; })
                .forEach(function(id) { pictures[id] = Errors.ErrorKind.NONE; });
            _tries = err ? _tries : 0;
        }
        pictures[pictureId] = err ? (isAnswer ? Errors.ErrorKind.NONE : err.kind) : _here;
        _pictures = pictures;
    }

    color: Kirigami.Theme.backgroundColor
    Component.onCompleted: _addNew()

    Keys.onEscapePressed: closeRequested()

    ThumbnailQueue {
        id: thumbnails
        load: function(pictureId, callback) {
            page.feed.loadSmall(pictureId, page._life.bind(function(err, uri) {
                page._pictureEnded(pictureId, err);
                callback(err, uri);
            }));
        }
    }

    Timer {
        interval: page._wait
        repeat: true
        running: page._isIncomplete && !page.feed.isUnwatched
        onTriggered: {
            page._tries++;
            page.askAgain();
        }
    }

    Connections {
        target: page.feed
        function onPhotoDue() {
            page.askAgain();
        }
        function onRefreshed() {
            page.askAgain();
        }
    }

    ErrorTexts {
        id: errorTexts
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Kirigami.Units.largeSpacing
        spacing: Kirigami.Units.largeSpacing

        QQC2.Label {
            Layout.fillWidth: true
            text: i18n("Tick the photos you want to see again.")
            wrapMode: Text.Wrap
        }

        KanteCallout {
            objectName: "problem"
            Layout.fillWidth: true
            visible: page._problem !== Errors.ErrorKind.NONE
            kind: KanteCallout.Kind.Danger
            // It answers, but wrongly.
            text: page._problem === Errors.ErrorKind.SERVER ? i18n("The photos come back by themselves.")
                : page._problem === Errors.ErrorKind.UNREACHABLE ? errorTexts.sentence(page._problem)
                : errorTexts.text(page._problem)
            Accessible.role: Accessible.AlertMessage
            Accessible.name: text
        }

        GridView {
            id: grid
            objectName: "hiddenGrid"

            // Tiles are at least this wide and fill the row.
            readonly property int columns: Math.max(1, Math.floor(width / (Kirigami.Units.gridUnit * 10)))

            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            focus: true
            keyNavigationEnabled: true
            boundsBehavior: Flickable.StopAtBounds
            cellWidth: Math.floor(width / columns)
            // The picture, 3:4 of the width, and two lines below it
            cellHeight: Math.round(cellWidth * 0.75) + Kirigami.Units.gridUnit * 3
            model: page._ids

            QQC2.ScrollBar.vertical: QQC2.ScrollBar {}

            delegate: Item {
                id: cell

                required property string modelData
                required property int index

                width: grid.cellWidth
                height: grid.cellHeight

                // The focus of the grid goes to the current cell and on to its tile.
                onActiveFocusChanged: {
                    if (activeFocus) {
                        tile.forceActiveFocus(Qt.TabFocusReason);
                    }
                }
                Component.onCompleted: {
                    page._seen = page._seen.concat([modelData]);
                    page.feed.askAbout(modelData);
                }
                Component.onDestruction: {
                    const id = modelData;
                    page._seen = page._seen.filter(function(other) { return other !== id; });
                }

                // Never seen: it says when, where and who.
                PhotoCaption {
                    id: words
                    visible: false
                    // Kept: a new list forgets what was told about photos it does not name.
                    readonly property var _told: page.feed.info(cell.modelData)
                    on_ToldChanged: info = _told || info
                    Component.onCompleted: info = _told
                }

                ChoiceTile {
                    id: tile
                    objectName: "hidden-" + cell.modelData
                    anchors.fill: parent
                    anchors.margins: Kirigami.Units.smallSpacing / 2
                    // Tab reaches one tile, the arrow keys the others.
                    focusPolicy: cell.GridView.isCurrentItem || activeFocus ? Qt.StrongFocus : Qt.ClickFocus

                    name: words.text || i18n("Photo")
                    iconName: "view-preview"
                    pictureId: cell.modelData
                    pictures: thumbnails
                    isChosen: page._isShown(cell.modelData)

                    Connections {
                        target: page
                        function onAskAgain() {
                            page.feed.askAbout(cell.modelData);
                            if (tile._uri === "") {
                                tile.showPicture();
                            }
                        }
                    }

                    onClicked: {
                        grid.currentIndex = cell.index;
                        if (page._isShown(cell.modelData)) {
                            page.actions.conceal(cell.modelData);
                        } else {
                            page.actions.reveal([cell.modelData]);
                        }
                        // The click itself toggled the mark.
                        checked = Qt.binding(function() { return tile.isChosen; });
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true

            KanteButton {
                objectName: "revealAll"
                text: i18n("Show all again")
                icon.name: "view-visible"
                enabled: page._ids.some(function(id) { return !page._isShown(id); })
                onClicked: page.actions.reveal(page._ids)
            }

            Item {
                Layout.fillWidth: true
            }

            KanteButton {
                objectName: "done"
                text: i18n("Done")
                icon.name: "dialog-ok-apply"
                onClicked: page.closeRequested()
            }
        }
    }
}
