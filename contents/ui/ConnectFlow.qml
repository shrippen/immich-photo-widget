import QtQuick

/**
 * The way from what was typed to a stored connection, for the setup and the settings page. It keeps
 * the order of the steps, writes the two settings of a new connection and drops the answer to every
 * question but the latest. The pages only show where it is and what came out.
 *
 *   findServer ──► connectTo ──► taking() ──► serverUrl, keyRevision ──► done
 *   └───────── connectTyped: both in one ────┘
 *   checkStored, checkQuietly: the stored key, writes nothing
 */
QtObject {
    id: flow

    required property ServerLink link

    // Where a new connection is written: settings[prefix + "serverUrl"] and […"keyRevision"],
    // e.g. the widget's configuration, or a settings page with "cfg_".
    required property var settings
    property string prefix: ""

    // What is on its way and shows as such: looking for the server, connecting with a typed key,
    // or asking about the stored one.
    enum Asking { NOTHING, SERVER, NEW_KEY, STORED_KEY }

    property int asking: ConnectFlow.Asking.NOTHING

    // connectTyped knows the address it goes to, before the key is checked.
    signal found(string server)
    // The key is stored; what the page does before the settings are written.
    signal taking(string used, var lacking)

    // Counts the questions; the answer to an earlier one is dropped.
    property int _turn: 0

    // Marks a question as on its way. done(error, result, more) is only called for the latest one.
    function _ask(what, done) {
        const turn = ++_turn;
        asking = what;
        return function(err, result, more) {
            if (turn !== _turn) {
                return;
            }
            asking = ConnectFlow.Asking.NOTHING;
            done(err, result, more);
        };
    }

    // done(error, server)
    function findServer(typed, done) {
        _search(ConnectFlow.Asking.SERVER, typed, done);
    }

    function _search(what, typed, done) {
        link.findServer(typed, _ask(what, done));
    }

    // Checks the key at `server`, a cleaned address, and keeps it. done(error, lacking, used)
    function connectTo(server, key, done) {
        const answer = _ask(ConnectFlow.Asking.NEW_KEY, done);
        const turn = _turn;
        link.connectTo(server, key, function(err, lacking, used) {
            if (!err && turn === _turn) {
                _take(used, lacking);
            }
            answer(err, lacking, used);
        });
    }

    function _take(used, lacking) {
        taking(used, lacking);
        settings[prefix + "serverUrl"] = used;
        // The new revision tells the widget to fetch the key.
        settings[prefix + "keyRevision"]++;
    }

    // Both steps in one. With a scheme there is nothing to look for. done(error, lacking, used)
    function connectTyped(typed, key, done) {
        if (typed.includes("://")) {
            const server = link.cleanUrl(typed);
            found(server);
            connectTo(server, key, done);
            return;
        }

        // Looking for the server is part of connecting here.
        _search(ConnectFlow.Asking.NEW_KEY, typed, function(err, server) {
            if (err) {
                done(err, null, "");
                return;
            }
            found(server);
            connectTo(server, key, done);
        });
    }

    // Whether the server still takes the stored key. done(error, lacking)
    function checkStored(server, done) {
        link.checkStored(server, _ask(ConnectFlow.Asking.STORED_KEY, done));
    }

    // The same, without showing that it is asked.
    function checkQuietly(server, done) {
        const turn = _turn;
        link.checkStored(server, function(err, lacking) {
            if (turn === _turn) {
                done(err, lacking);
            }
        });
    }

    // The pending answer no longer counts.
    function drop() {
        _turn++;
        asking = ConnectFlow.Asking.NOTHING;
    }

    // Takes it back: a key on its way is not kept, either.
    function cancel() {
        link.cancel();
        drop();
    }
}
