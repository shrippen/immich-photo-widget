import QtQuick
import org.kde.plasma.workspace.dbus as DBus

import "DBusValues.js" as Values

/**
 * What UPower says about the power. Without UPower there is no battery.
 * Loaded on its own (RestWatch.qml, configPhotos.qml): Properties is missing before Plasma 6.4.
 */
Item {
    id: watch

    property bool isOnBattery: false
    // A battery or an uninterruptible power supply.
    property bool hasBattery: false

    readonly property string service: "org.freedesktop.UPower"

    DBus.Properties {
        id: power
        busType: DBus.BusType.System
        service: watch.service
        path: "/org/freedesktop/UPower"
        iface: watch.service
        // Read when told: a binding would miss a value that was not there at first.
        onRefreshed: read()
        onPropertiesChanged: read()

        function read() {
            watch.isOnBattery = Values.isTrue(power.properties.OnBattery);
        }
    }

    DBus.Properties {
        id: device
        busType: DBus.BusType.System
        service: watch.service
        // All batteries of the computer as one.
        path: "/org/freedesktop/UPower/devices/DisplayDevice"
        iface: watch.service + ".Device"
        onRefreshed: read()
        onPropertiesChanged: read()

        function read() {
            watch.hasBattery = Values.isTrue(device.properties.IsPresent);
        }
    }
}
