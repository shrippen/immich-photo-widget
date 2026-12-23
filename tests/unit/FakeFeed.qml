import QtQuick
import "../../contents/ui/ImmichApi.js" as API

// A photo list by hand; the pictures come from tests/fake_immich.py.
QtObject {
    property var photos: []
    property string server: "http://127.0.0.1:18283/v4"
    property var asked: []
    property int ends: 0

    function list(ids) {
        photos = ids.map(function(id) { return { id: id }; });
    }

    function loadPhoto(id, callback) {
        asked = asked.concat([id]);
        API.loadPhoto(server, "key", id, callback);
    }

    function reachedEnd() {
        ends++;
    }
}
