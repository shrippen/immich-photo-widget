pragma Singleton
import QtQuick

// Stands in for the session bus with KWallet on it, as Plasma 6.2 to 6.8 behaves:
// - asyncCall(message) hands out a pending reply; callbacks given with it are dropped (Plasma
//   takes them only from 6.4 on)
// - it makes the first wallet at `open`, but refuses that call
// - after a cancelled password dialog it still hands out a handle and calls the wallet open,
//   but reads and writes nothing
// - while the dialog is there, calls run into the time limit of D-Bus
// - numbers and texts arrive wrapped as { value: … }, booleans too before Plasma 6.4
QtObject {
    id: bus

    readonly property int handle: 7
    readonly property int refused: -1

    property string wallet: "kdewallet"
    property bool isLocked: false
    property bool isCancelled: false
    // How many calls still run into the time limit.
    property int timeouts: 0
    property var entries: ({})
    // True: calls wait for release(), as while a password dialog is open.
    property bool isHeld: false
    property var held: []
    // Calls of this member alone wait like this, e.g. "writePassword".
    property string holdAt: ""
    // How often a key was written.
    property int writes: 0
    // How often a key was asked for.
    property int reads: 0
    // True: the wallet is closed, `open` would ask for its password.
    property bool isShut: false
    // How often the wallet was opened.
    property int opens: 0
    // True: booleans arrive wrapped, as before Plasma 6.4.
    property bool isBoolWrapped: false
    // Over D-Bus no answer is there before the caller connected to `finished`. False plays that.
    // True answers within connect(): the pages' tests count on a wallet which takes no time.
    property bool isAtOnce: true
    // How many pending replies are still in memory.
    property int replies: 0

    property Component _ready: Component {
        QtObject {
            property bool isError: false
            property var value
            property bool isFinished: false
            property var _listener: null

            readonly property var finished: ({ connect: function(listener) {
                _listener = listener;
                if (isFinished) {
                    listener();
                }
            } })

            function answer(isFailed, result) {
                isError = isFailed;
                value = result;
                isFinished = true;
                if (_listener) {
                    _listener();
                }
            }

            Component.onDestruction: bus.replies--
        }
    }

    // Like the real one, only whoever asked holds it.
    property Component _pending: Component {
        QtObject {
            id: reply

            property bool isFinished: false
            property bool isError: false
            property var value

            signal finished()

            // As over D-Bus: not before the caller could connect.
            readonly property Timer _due: Timer {
                interval: 0
                onTriggered: {
                    reply.isFinished = true;
                    reply.finished();
                }
            }

            function answer(isError, value) {
                reply.isError = isError;
                reply.value = value;
                _due.start();
            }

            Component.onDestruction: bus.replies--
        }
    }

    // The screen locker; without one it does not answer.
    property bool hasScreenSaver: true
    property bool isScreenLocked: false
    signal screenLockChanged(bool isLocked)

    function lockScreen(isLocked) {
        isScreenLocked = isLocked;
        screenLockChanged(isLocked);
    }

    function reset() {
        hasScreenSaver = true;
        isScreenLocked = false;
        wallet = "kdewallet";
        isLocked = false;
        isCancelled = false;
        timeouts = 0;
        entries = {};
        isHeld = false;
        held = [];
        holdAt = "";
        writes = 0;
        reads = 0;
        isShut = false;
        opens = 0;
        isBoolWrapped = false;
        isAtOnce = true;
    }

    function release() {
        isHeld = false;
        holdAt = "";
        const calls = held;
        held = [];
        calls.forEach(function(call) { _finish(call.message, call.reply); });
    }

    // The waiting calls run into the time limit instead.
    function giveUp() {
        const calls = held;
        held = [];
        holdAt = "";
        calls.forEach(function(call) { call.reply.answer(true, undefined); });
    }

    function asyncCall(message) {
        const reply = (isAtOnce ? _ready : _pending).createObject(null);
        replies++;
        if (message.service === "org.freedesktop.ScreenSaver") {
            const isPlain = !isBoolWrapped;
            reply.answer(!hasScreenSaver, isPlain ? isScreenLocked : { value: isScreenLocked });
            return reply;
        }
        if (isHeld || message.member === holdAt) {
            held.push({ message: message, reply: reply });
            return reply;
        }
        _finish(message, reply);
        return reply;
    }

    function _finish(message, reply) {
        if (message.member === "writePassword") {
            writes++;
        }
        if (message.member === "open") {
            opens++;
        }
        if (message.member === "readPassword") {
            reads++;
        }
        const isAnswered = message.member !== "networkWallet" || wallet !== "";
        if (!isAnswered || (message.member !== "networkWallet" && timeouts > 0)) {
            timeouts = Math.max(0, timeouts - 1);
            reply.answer(true, undefined);
            return;
        }
        const answer = _answer(message.member, message.arguments);
        const isPlain = typeof answer === "boolean" && !isBoolWrapped;
        reply.answer(false, isPlain ? answer : { value: answer });
    }

    function _answer(member, args) {
        const id = args[1] + "/" + args[2];
        switch (member) {
        case "networkWallet":
            return wallet;
        case "isOpen":
            return !isShut;
        case "open":
            return _open();
        case "createFolder":
            return !isLocked;
        case "hasEntry":
            return id in entries;
        case "keyDoesNotExist":
            return !(id in entries);
        case "readPassword":
            return isLocked ? "" : entries[id] || "";
        case "removeEntry":
            delete entries[id];
            return 0;
        case "writePassword":
            if (isLocked) {
                return refused;
            }
            entries[id] = args[3];
            return 0;
        }
    }

    function _open() {
        if (wallet !== "") {
            return handle;
        }
        if (!isCancelled) {
            wallet = "kdewallet";
        }
        return refused;
    }
}
