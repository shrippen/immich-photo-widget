import QtQuick

import "ViewModes.js" as Views

/**
 * What may rest, and when. A reason whose service or module is missing never applies.
 *
 *   LockWatch  (screen locked)            ──┬─► isUnwatched ──► PhotoFeed ──► views
 *   CoverWatch (full screen, not our own) ──┤     nobody looks: nothing is asked for
 *                                           └─► isResting ──► slideshow
 *   PowerWatch (on battery, if asked for) ────►   no change of photos
 */
Item {
    id: rest

    // Has the properties of Plasmoid.configuration.
    required property var settings
    // The window of the large photo: that one is looked at.
    required property var ownWindow
    // Of the widget's screen.
    property rect screenGeometry

    readonly property bool isUnwatched: _isLocked || _isCovered
    readonly property bool isResting: isUnwatched || _savesPower

    readonly property bool _isLocked: lock.item !== null && lock.item.isLocked
    readonly property bool _isCovered: cover.item !== null && cover.item.isCovered && !ownWindow.active
    readonly property bool _savesPower: power.item !== null && power.item.isOnBattery

    OptionalPart {
        id: lock
        objectName: "lockWatch"
        source: "LockWatch.qml"
    }

    OptionalPart {
        id: cover
        objectName: "coverWatch"
        source: "CoverWatch.qml"
    }

    // Only where the switch shows: the slideshow.
    OptionalPart {
        id: power
        objectName: "powerWatch"
        active: rest.settings.pauseOnBattery === true && rest.settings.viewMode === Views.View.SLIDESHOW
        source: "PowerWatch.qml"
    }

    Binding {
        when: cover.item !== null
        target: cover.item
        property: "screenGeometry"
        value: rest.screenGeometry
    }
}
