import QtQuick
import QtQuick.Layouts

import "Kante"

/**
 * A setting that is on or off. A tap anywhere on the line switches it: a large target. There is no
 * second control, so Tab and the screen reader meet the switch alone.
 */
KanteSettingRow {
    id: row

    property alias checked: box.checked
    property alias switchName: box.objectName

    // By the person, not by a new stored value
    signal toggled()

    Layout.fillWidth: true

    TapHandler {
        parent: row
        onTapped: function(point) {
            // The switch handles its own taps.
            if (box.contains(box.mapFromItem(row, point.position))) {
                return;
            }
            box.toggle();
            box.toggled();
        }
    }

    KanteSwitch {
        id: box
        Accessible.name: row.title
        onToggled: row.toggled()
        Keys.onReturnPressed: { toggle(); toggled(); }
        Keys.onEnterPressed: { toggle(); toggled(); }
    }
}
