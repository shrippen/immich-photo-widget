import QtQuick
import org.kde.plasma.workspace.dbus as DBus

/**
 * The API key in KWallet, one entry per server. Asked over D-Bus: a helper program would get the
 * key on its command line, where every user of the computer can read it.
 *
 *   networkWallet ─► open ─► readPassword / writePassword
 *                    KWallet asks for its password at any of the last two steps
 */
QtObject {
    id: store

    readonly property string app: "Immich Photo Widget"
    // KDE's name for the first wallet, for a system that has none yet.
    readonly property string firstWallet: "kdewallet"

    // D-Bus waits 25 seconds for an answer, KWallet gives none while its password dialog is open.
    // So a call is repeated: this often makes more than three minutes for typing.
    readonly property int patience: 8

    readonly property Lifetime _life: Lifetime {}

    function _call(tries, member, signature, args, done, failed) {
        DBus.SessionBus.asyncCall({
            service: "org.kde.kwalletd6",
            path: "/modules/kwalletd6",
            iface: "org.kde.KWallet",
            member: member,
            signature: signature,
            arguments: args
        }, _life.bind(function(reply) {
            // Numbers and texts arrive wrapped, booleans as they are.
            const value = reply.value;
            done(typeof value === "object" && value !== null ? value.value : value);
        }), _life.bind(function() {
            if (tries <= 1) {
                failed();
                return;
            }
            _call(tries - 1, member, signature, args, done, failed);
        }));
    }

    // opened(handle) or failed()
    function _open(opened, failed) {
        _call(1, "networkWallet", "", [], function(name) {
            _openWallet(name, opened, failed);
        }, function() {
            // No wallet yet: KWallet makes one, but refuses this call and opens it at the next.
            _openWallet(firstWallet, opened, function() { _openMade(opened, failed); });
        });
    }

    function _openMade(opened, failed) {
        _call(1, "networkWallet", "", [], function(name) {
            _openWallet(name, opened, failed);
        }, failed);
    }

    function _openWallet(name, opened, failed) {
        const noWindow = 0;
        _call(patience, "open", "(sxs)", [name, noWindow, app], function(handle) {
            if (handle < 0) {
                failed();
                return;
            }
            opened(handle);
        }, failed);
    }

    // callback(ok, key): ok is false when the wallet stays locked; "" when it has no key.
    function load(server, callback) {
        function failed() {
            callback(false, "");
        }

        _open(function(handle) {
            const entry = [handle, app, server, app];
            _call(patience, "readPassword", "(isss)", entry, function(key) {
                if (key !== "") {
                    callback(true, key);
                    return;
                }
                // KWallet calls a locked wallet open. But an entry it cannot read is locked.
                _call(1, "hasEntry", "(isss)", entry, function(isThere) { callback(!isThere, ""); }, failed);
            }, failed);
        }, failed);
    }

    // callback(true) when the key is stored. Nothing is written, and no callback comes, once
    // isWanted() says no, e.g. after "Back" while the wallet asked for its password.
    function save(server, key, callback, isWanted = () => true) {
        function failed() {
            callback(false);
        }

        _open(function(handle) {
            // Changes nothing when the folder is there.
            _call(patience, "createFolder", "(iss)", [handle, app, app], function() {
                if (!isWanted()) {
                    return;
                }
                const entry = [handle, app, server, key, app];
                _call(patience, "writePassword", "(issss)", entry, function(result) {
                    callback(result === 0);
                }, failed);
            }, failed);
        }, failed);
    }
}
