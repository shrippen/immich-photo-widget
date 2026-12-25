import QtQuick
import org.kde.plasma.workspace.dbus as DBus

import "DBusValues.js" as Values

/**
 * Whether the screen is locked. Without a screen locker it never is.
 * An optional part (RestWatch.qml): SignalWatcher is missing before Plasma 6.4.
 */
Item {
    id: watch

    property bool isLocked: false

    readonly property string service: query.service
    readonly property string path: query.path

    readonly property LockQuery _query: LockQuery {
        id: query
    }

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
    Component.onCompleted: query.ask(function(isLocked) { watch.isLocked = isLocked; })
}
