import QtQuick

/**
 * The small pictures of the tiles: a few at a time. The last shown ones are kept, others load
 * again; a tile holds its own, so none on screen goes blank. A tile that left the screen while
 * it waited is passed over. One that did not come is asked for again when a tile asks again.
 *
 *   tile ─ask()─► _waiting ─► at most `limit` load() ─► _uris ─arrived()─► tiles
 */
QtObject {
    id: queue

    // load(pictureId, callback(error, dataUri))
    property var load
    readonly property int limit: 6
    // Pictures held in memory, a few more than are seen at once: a long list would fill it.
    readonly property int kept: 48

    // pictureId -> data URI of those that came; the last shown one at the end
    property var _uris: new Map()
    // Tiles with { pictureId, isPooled }
    property var _waiting: []
    property var _loading: new Set()

    readonly property Lifetime _life: Lifetime {}

    signal arrived(string pictureId, string uri)

    // The picture if it is here already, else ""
    function uri(pictureId) {
        if (!_uris.has(pictureId)) {
            return "";
        }
        const found = _uris.get(pictureId);
        _keep(pictureId, found);
        return found;
    }

    // To the end of the line, which a Map keeps; the one longest not shown goes.
    function _keep(pictureId, uri) {
        _uris.delete(pictureId);
        _uris.set(pictureId, uri);
        if (_uris.size > kept) {
            _uris.delete(_uris.keys().next().value);
        }
    }

    function ask(tile) {
        if (tile.pictureId === "" || _uris.has(tile.pictureId)) {
            return;
        }
        _waiting.push(tile);
        _next();
    }

    // Forgets everything, e.g. for another server. Answers still on their way are dropped.
    function reset() {
        _uris = new Map();
        _waiting = [];
        _loading = new Set();
    }

    function _next() {
        while (_loading.size < limit && _waiting.length > 0) {
            const tile = _waiting.shift();
            // Gone, out of sight, or served meanwhile
            if (!tile || !tile.pictureId || tile.isPooled
                    || _uris.has(tile.pictureId) || _loading.has(tile.pictureId)) {
                continue;
            }
            _start(tile.pictureId);
        }
    }

    function _start(pictureId) {
        const loading = _loading;
        loading.add(pictureId);
        load(pictureId, _life.bind(function(err, uri) {
            if (loading !== _loading) {
                return;
            }
            loading.delete(pictureId);
            if (!err) {
                _keep(pictureId, uri);
            }
            arrived(pictureId, err ? "" : uri);
            _next();
        }));
    }
}
