import QtQuick
import org.kde.plasma.workspace.dbus as DBus

import "DBusValues.js" as Values

/**
 * Asks once whether the screen is locked. Without a screen locker it never is. Apart from
 * LockWatch.qml, which follows changes and needs Plasma 6.4; this asks on 6.2 and 6.3, too.
 */
QtObject {
    id: query

    readonly property string service: "org.freedesktop.ScreenSaver"
    readonly property string path: "/ScreenSaver"

    readonly property Lifetime _life: Lifetime {}

    // done(isLocked)
    function ask(done) {
        // The form without callbacks, as in KeyStore.qml.
        const reply = DBus.SessionBus.asyncCall({
            service: service,
            path: path,
            iface: service,
            member: "GetActive",
            signature: "",
            arguments: []
        });
        const answered = _life.bind(function() {
            done(!reply.isError && Values.isTrue(reply.value));
        });

        // The connected function holds the reply until the answer, destroy() lets it go.
        reply.finished.connect(function() {
            answered();
            reply.destroy();
        });
    }
}
