import QtQuick

/**
 * The small pictures of the tiles: a few at a time, each asked for once. A tile that left the
 * screen while it waited is passed over.
 *
 *   tile ─ask()─► _waiting ─► at most `limit` load() ─► _uris ─arrived()─► tiles
 */
QtObject {
    id: queue

    // load(pictureId, callback(error, dataUri))
    property var load
    readonly property int limit: 6

    // pictureId -> data URI, "" when the picture did not come
    property var _uris: new Map()
    // Tiles with { pictureId, isPooled }
    property var _waiting: []
    property var _loading: new Set()

    readonly property Lifetime _life: Lifetime {}

    signal arrived(string pictureId, string uri)

    // The picture if it is here already, else ""
    function uri(pictureId) {
        return _uris.get(pictureId) || "";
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
            _uris.set(pictureId, err ? "" : uri);
            arrived(pictureId, _uris.get(pictureId));
            _next();
        }));
    }
}
