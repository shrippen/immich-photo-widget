import QtQuick

/**
 * Drops answers that arrive after their owner is gone, e.g. a closed settings page:
 *
 *     readonly property Lifetime _life: Lifetime {}
 *     server.ask(_life.bind(function(error, result) { ... }));
 */
QtObject {
    // A plain object: an answer can still read it when this one is gone.
    readonly property var _state: ({ isOver: false })
    Component.onDestruction: _state.isOver = true

    // callback(first, second, third) that is not called once the owner is gone
    function bind(callback) {
        const state = _state;
        return function(first, second, third) {
            if (!state.isOver) {
                callback(first, second, third);
            }
        };
    }
}
