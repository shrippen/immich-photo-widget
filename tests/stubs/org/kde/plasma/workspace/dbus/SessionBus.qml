pragma Singleton
import QtQuick

// Stands in for the session bus with KWallet on it, as Plasma 6.8 behaves:
// - it makes the first wallet at `open`, but refuses that call
// - after a cancelled password dialog it still hands out a handle and calls the wallet open,
//   but reads and writes nothing
// - while the dialog is there, calls run into the time limit of D-Bus
// - numbers and texts arrive wrapped as { value: … }, only booleans as they are
QtObject {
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
    }

    function release() {
        isHeld = false;
        holdAt = "";
        const calls = held;
        held = [];
        calls.forEach(function(call) { asyncCall(call.message, call.resolve, call.reject); });
    }

    // The waiting calls run into the time limit instead.
    function giveUp() {
        const calls = held;
        held = [];
        holdAt = "";
        calls.forEach(function(call) { call.reject({ error: { message: "stub" } }); });
    }

    function asyncCall(message, resolve, reject) {
        if (message.service === "org.freedesktop.ScreenSaver") {
            if (hasScreenSaver) {
                resolve({ value: isScreenLocked });
            } else {
                reject({ error: { message: "stub" } });
            }
            return;
        }
        if (isHeld || message.member === holdAt) {
            held.push({ message: message, resolve: resolve, reject: reject });
            return;
        }
        if (message.member === "writePassword") {
            writes++;
        }
        if (message.member === "readPassword") {
            reads++;
        }
        const isAnswered = message.member !== "networkWallet" || wallet !== "";
        if (!isAnswered || (message.member !== "networkWallet" && timeouts > 0)) {
            timeouts = Math.max(0, timeouts - 1);
            reject({ error: { message: "stub" } });
            return;
        }
        const answer = _answer(message.member, message.arguments);
        resolve({ value: typeof answer === "boolean" ? answer : { value: answer } });
    }

    function _answer(member, args) {
        const id = args[1] + "/" + args[2];
        switch (member) {
        case "networkWallet":
            return wallet;
        case "open":
            return _open();
        case "createFolder":
            return !isLocked;
        case "hasEntry":
            return id in entries;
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
