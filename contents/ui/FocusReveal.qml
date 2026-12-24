import QtQuick
import org.kde.kirigami as Kirigami

/**
 * Scrolls a page along with the keyboard focus, so what has it is in view as a whole. Plasma's
 * settings pages do not do this by themselves.
 */
Item {
    id: reveal

    required property Flickable flickable

    function show(item) {
        const margin = Kirigami.Units.largeSpacing;
        const top = item.mapToItem(flickable.contentItem, 0, 0).y - margin;
        const lowest = top + item.height + 2 * margin - flickable.height;
        const end = Math.max(0, flickable.contentHeight - flickable.height);
        const wanted = Math.min(top, Math.max(flickable.contentY, lowest));
        flickable.contentY = Math.max(0, Math.min(wanted, end));
    }

    // A click focuses too, but must not move the page under the pointer: visualFocus is false
    // then. Fields have none.
    function _follow() {
        const item = reveal.Window.activeFocusItem;
        if (!item || item.visualFocus === false) {
            return;
        }
        for (let p = item.parent; p; p = p.parent) {
            if (p === flickable.contentItem) {
                show(item);
                return;
            }
        }
    }

    Connections {
        target: reveal.Window.window
        function onActiveFocusItemChanged() {
            Qt.callLater(reveal._follow);
        }
    }
}
