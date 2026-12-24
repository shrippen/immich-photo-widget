import QtQuick
import org.kde.plasma.workspace.dbus as DBus

import "DBusValues.js" as Values

/**
 * Whether the screen is locked. Without a screen locker it never is.
 * Loaded on its own (RestWatch.qml): SignalWatcher is missing before Plasma 6.4.
 */
Item {
    id: watch

    property bool isLocked: false

    readonly property string service: "org.freedesktop.ScreenSaver"
    readonly property string path: "/ScreenSaver"

    readonly property Lifetime _life: Lifetime {}

    DBus.SignalWatcher {
        service: watch.service
        path: watch.path
        iface: watch.service

        // Named by the module: "dbus" and the name of the signal.
        function dbusActiveChanged(isActive) {
            watch.isLocked = Values.isTrue(isActive);
        }
    }

    // The signal only tells of changes; the screen may be locked already.
    Component.onCompleted: DBus.SessionBus.asyncCall({
        service: service,
        path: path,
        iface: service,
        member: "GetActive",
        signature: "",
        arguments: []
    }, _life.bind(function(reply) {
        watch.isLocked = Values.isTrue(reply.value);
    }), _life.bind(function() {}))
}
