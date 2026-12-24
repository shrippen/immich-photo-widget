import QtQuick

// Stands in for the properties of a D-Bus object, here of UPower. As in Plasma 6.8 they arrive
// after the start, then wrapped as { value: … }; later changes may come unwrapped.
QtObject {
    id: object

    property int busType: BusType.Session
    property string service
    property string path
    property string iface
    property var properties: ({})

    // A change of `properties` also serves as the signal of the same name.
    signal refreshed()

    function _read(wrap) {
        if (!UPower.isThere || busType !== BusType.System) {
            properties = {};
            return;
        }
        properties = path.endsWith("DisplayDevice")
            ? { IsPresent: wrap(UPower.hasBattery) }
            : { OnBattery: wrap(UPower.onBattery) };
    }

    function _start() {
        _read(function(value) { return { value: value }; });
        refreshed();
    }

    readonly property Connections _changes: Connections {
        target: UPower
        function onChanged() {
            object._read(function(value) { return value; });
        }
    }

    Component.onCompleted: Qt.callLater(_start)
}
