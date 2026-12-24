import QtQuick

// Stands in for the watcher of D-Bus signals: the screen locker's only.
QtObject {
    id: watcher

    property string service
    property string path
    property string iface

    readonly property Connections _screen: Connections {
        target: SessionBus
        function onScreenLockChanged(isLocked) {
            if (watcher.service === "org.freedesktop.ScreenSaver" && SessionBus.hasScreenSaver) {
                watcher.dbusActiveChanged(isLocked);
            }
        }
    }
}
