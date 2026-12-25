import QtQuick
import "../../contents/ui/ErrorKinds.js" as Errors
import "../../contents/ui/ImmichApi.js" as API

// A photo list by hand; the pictures come from tests/fake_immich.py.
QtObject {
    property var photos: []
    property var hidden: []
    property string listSource: "recent"
    property string server: "http://127.0.0.1:18283/v4"
    property string key: "key"
    property var asked: []
    property var askedSmall: []
    property int ends: 0
    property int refreshSeconds: 0
    property var archived: []
    property string photoError: ""
    property string error: ""
    property bool outdated: false
    property bool isUnwatched: false

    signal photoDue()
    signal refreshed()

    signal dropped(string assetId)

    function drop(id) {
        dropped(id);
        photos = photos.filter(function(p) { return p.id !== id; });
    }

    function photoArrived() {
        photoError = "";
    }

    // The ids which count as new
    property var fresh: []
    // This one cannot be had for now.
    property string away: ""

    function newOnes() {
        return fresh;
    }

    property int apart: 12

    // Comes in between once.
    property string between: ""

    function interlude(barred) {
        const id = between;
        between = "";
        return id;
    }

    function sawPhotos(ids) {
    }

    function showsKept() {
        return false;
    }

    function list(ids) {
        photos = ids.map(function(id) { return { id: id }; });
    }

    function isFavorite(id) {
        return false;
    }

    function info(id) {
        return null;
    }

    function lookUp(assetId) {
    }

    function askAbout(assetId) {
    }

    function askFaces(assetId, callback) {
        callback([]);
    }

    function loadPhoto(id, callback) {
        asked = asked.concat([id]);
        if (id === away) {
            callback({ kind: Errors.ErrorKind.UNREACHABLE });
            return;
        }
        API.loadPhoto(server, key, id, callback);
    }

    function loadSmall(id, callback) {
        askedSmall = askedSmall.concat([id]);
        API.loadPhoto(server, key, id, callback);
    }

    function checkPhoto(id, callback) {
        callback(archived.includes(id) ? { kind: Errors.ErrorKind.GONE } : null);
    }

    function reportPhoto(error) {
    }

    function isOutdated() {
        return outdated;
    }

    function reachedEnd() {
        ends++;
    }
}
