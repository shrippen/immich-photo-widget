pragma Singleton
import QtQuick

// The state of the power as UPower tells it.
QtObject {
    property bool isThere: true
    property bool onBattery: false
    property bool hasBattery: true

    signal changed()

    function set(values) {
        Object.assign(this, values);
        changed();
    }

    function reset() {
        set({ isThere: true, onBattery: false, hasBattery: true });
    }
}
