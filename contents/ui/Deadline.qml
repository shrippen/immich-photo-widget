import QtQuick

import "ErrorKinds.js" as Errors

/** Requests that get no answer, e.g. because the connection broke while the computer slept. */
QtObject {
    id: deadline

    property int limit: 60000

    readonly property Component _clock: Component {
        Timer {
            running: true
        }
    }

    // A plain object: an answer can still read it when this one is gone with its page or widget.
    readonly property var _owner: ({ isGone: false })
    Component.onDestruction: _owner.isGone = true

    // Wraps callback(error, result): it is called once, at the latest with "unreachable",
    // or never when the deadline is gone before the answer.
    function guard(callback) {
        const clock = _clock.createObject(deadline, { interval: limit });
        const owner = _owner;
        let isOpen = true;

        function answer(err, result) {
            if (!isOpen || owner.isGone) {
                return;
            }
            isOpen = false;
            clock.destroy();
            callback(err, result);
        }

        clock.triggered.connect(function() {
            answer({ kind: Errors.ErrorKind.UNREACHABLE, detail: "timeout" }, null);
        });
        return answer;
    }
}
