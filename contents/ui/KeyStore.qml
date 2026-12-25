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

    // Whether a key just saved is the one that was there. OTHER, too, where that cannot be told.
    enum Change { SAME, OTHER }

    function _call(tries, member, signature, args, done, failed) {
        // The form without callbacks: the only one Plasma 6.2 and 6.3 have.
        const reply = DBus.SessionBus.asyncCall({
            service: "org.kde.kwalletd6",
            path: "/modules/kwalletd6",
            iface: "org.kde.KWallet",
            member: member,
            signature: signature,
            arguments: args
        });

        const answered = _life.bind(function() {
            if (!reply.isError) {
                // Numbers and texts arrive wrapped; booleans too before Plasma 6.4.
                const value = reply.value;
                done(typeof value === "object" && value !== null ? value.value : value);
                return;
            }
            if (tries <= 1) {
                failed();
                return;
            }
            _call(tries - 1, member, signature, args, done, failed);
        });

        // The answer cannot be there yet: it comes through the event loop. The connected
        // function holds the reply until then, destroy() lets it go.
        reply.finished.connect(function() {
            answered();
            reply.destroy();
        });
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

    // callback(has): asked without opening the wallet, which may show windows of its own
    function has(server, callback) {
        function none() {
            callback(false);
        }

        _call(1, "networkWallet", "", [], function(name) {
            _call(patience, "keyDoesNotExist", "(sss)", [name, app, server], function(isMissing) {
                callback(!isMissing);
            }, none);
        }, none);
    }

    // callback(isOpen): whether the key can be read without asking for the wallet's password;
    // false where that cannot be told
    function isOpen(callback) {
        function no() {
            callback(false);
        }

        _call(1, "networkWallet", "", [], function(name) {
            _call(1, "isOpen", "(s)", [name], callback, no);
        }, no);
    }

    // callback(true, change) when the key is stored. Once isWanted() says no, e.g. after "Back" while the
    // wallet asked for its password, no callback comes, no further write is tried, and what was
    // written is taken back:
    //
    //   hasEntry ─► readPassword ─► writePassword ─► still wanted? ─► callback
    //                 (the old key)                   └► no: old key back, or remove the new entry
    function save(server, key, callback, isWanted = () => true) {
        function failed() {
            callback(false);
        }

        _open(function(handle) {
            // Changes nothing when the folder is there.
            _call(patience, "createFolder", "(iss)", [handle, app, app], function() {
                _readEntry(handle, server, function(before) {
                    if (!isWanted()) {
                        return;
                    }
                    const write = { handle: handle, server: server, key: key, before: before, isWanted: isWanted };
                    const isSame = before.isThere && before.key === key;
                    const change = isSame ? KeyStore.Change.SAME : KeyStore.Change.OTHER;
                    _write(patience, write, function(ok) { callback(ok, change); });
                }, failed);
            }, failed);
        }, failed);
    }

    // found({ isThere, key }): what the wallet has for this address; key "" when unreadable
    function _readEntry(handle, server, found, failed) {
        const entry = [handle, app, server, app];
        _call(patience, "hasEntry", "(isss)", entry, function(isThere) {
            if (!isThere) {
                found({ isThere: false, key: "" });
                return;
            }
            _call(patience, "readPassword", "(isss)", entry, function(key) {
                found({ isThere: true, key: key });
            }, failed);
        }, failed);
    }

    // One try at a time: each asks whether it is still wanted. A try that ran into the time limit
    // may still be carried out later, so giving up takes it back, too.
    function _write(tries, write, callback) {
        const entry = [write.handle, app, write.server, write.key, app];
        _call(1, "writePassword", "(issss)", entry, function(result) {
            if (write.isWanted()) {
                callback(result === 0);
                return;
            }
            if (result === 0) {
                _takeBack(write);
            }
        }, function() {
            if (!write.isWanted()) {
                _takeBack(write);
                return;
            }
            if (tries <= 1) {
                callback(false);
                return;
            }
            _write(tries - 1, write, callback);
        });
    }

    // Puts back what was there before the write. Nobody waits for the answer.
    function _takeBack(write) {
        const nobody = function() {};
        if (!write.before.isThere) {
            const entry = [write.handle, app, write.server, app];
            _call(patience, "removeEntry", "(isss)", entry, nobody, nobody);
            return;
        }
        if (write.before.key !== "") {
            const entry = [write.handle, app, write.server, write.before.key, app];
            _call(patience, "writePassword", "(issss)", entry, nobody, nobody);
        }
    }
}
