import QtQuick

import "Kante"

/**
 * A combo box of a settings page. Enter opens the list, as Space does; the window must not take it
 * for “OK”. Opened on release: Qt closes an open list when Enter is let go.
 */
KanteComboBox {
    id: combo

    property bool _isOpening: false

    Keys.onPressed: function(event) {
        const isEnter = event.key === Qt.Key_Return || event.key === Qt.Key_Enter;
        _isOpening = isEnter && !popup.visible;
        event.accepted = _isOpening;
    }
    Keys.onReleased: function(event) {
        event.accepted = _isOpening;
        if (_isOpening) {
            _isOpening = false;
            popup.open();
        }
    }
}
