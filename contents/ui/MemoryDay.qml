import QtQuick

import "PhotoSource.js" as Source

/**
 * What today remembers, for a PhotoFeed. Its source carries the day and the ids of the last
 * answer, so each new list replaces them, also one that names the same photos as before.
 *
 *   PhotoSource ─► source { day, remembered } ─► MemoryDay ─► PhotoFeed ─► years ago, on the photo
 */
QtObject {
    id: memory

    // The source of the list, or null while there is none.
    property var source: null
    // The day by the last look at the clock: a list of another one has nothing to remember.
    property string today: ""

    signal looked()

    // A long timer would stand still while the computer sleeps.
    readonly property Timer _clock: Timer {
        interval: 60000
        repeat: true
        running: memory.source !== null
        onTriggered: memory.looked()
    }

    function look() {
        today = Source.dayOf(new Date());
    }

    // Looks at the clock: whether the list is of an earlier day.
    function isPast() {
        look();
        return source !== null && Source.isOutdated(source);
    }

    // Whether the list was made of memories, of whatever day.
    function isMade() {
        return source !== null && source.remembered.length > 0;
    }

    // info with isMemory where today remembers the photo; info may be null.
    function mark(info, assetId) {
        const isRemembered = source !== null && source.day === today && source.remembered.includes(assetId);
        return info && isRemembered ? Object.assign({ isMemory: true }, info) : info;
    }
}
