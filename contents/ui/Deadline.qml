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

    readonly property Lifetime _life: Lifetime {}

    // Wraps callback(error, result, more): it is called once, at the latest with "unreachable",
    // or never when the deadline is gone before the answer.
    function guard(callback) {
        const clock = _clock.createObject(deadline, { interval: limit });
        let isOpen = true;

        function answer(err, result, more) {
            if (!isOpen) {
                return;
            }
            isOpen = false;
            clock.destroy();
            callback(err, result, more);
        }

        clock.triggered.connect(function() {
            answer({ kind: Errors.ErrorKind.UNREACHABLE, detail: Errors.LogDetail.TIMEOUT }, null);
        });
        return _life.bind(answer);
    }
}
