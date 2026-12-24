import QtQuick

/**
 * A part that may be missing: where a module or a type of its file is not there, e.g. before
 * Plasma 6.4, `item` stays null. Unlike a Loader it writes nothing to the log then.
 */
Item {
    id: part

    property url source
    property bool active: true
    readonly property Item item: _item

    property Item _item: null
    property bool _isComplete: false

    function _load() {
        if (!_isComplete) {
            return;
        }
        if (_item) {
            _item.destroy();
            _item = null;
        }
        if (!active) {
            return;
        }
        // A file of the package: there at once, or not at all.
        const component = Qt.createComponent(source);
        if (component.status === Component.Ready) {
            _item = component.createObject(part);
        }
    }

    onSourceChanged: _load()
    onActiveChanged: _load()
    Component.onCompleted: {
        _isComplete = true;
        _load();
    }
}
