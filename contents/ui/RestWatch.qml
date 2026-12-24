import QtQuick

import "ViewModes.js" as Views

/**
 * Whether nobody looks at the photos, so the widget may rest. A reason whose service or module is
 * missing never applies.
 *
 *   LockWatch  (screen locked)              ──┐
 *   CoverWatch (full screen, not our own)   ──┼─► isResting ──► PhotoFeed ──► views
 *   PowerWatch (on battery, if asked for)   ──┘
 */
Item {
    id: rest

    // Has the properties of Plasmoid.configuration.
    required property var settings
    // The window of the large photo: that one is looked at.
    required property var ownWindow
    // Of the widget's screen.
    property rect screenGeometry

    readonly property bool isResting: _isLocked || _isCovered || _savesPower

    readonly property bool _isLocked: lock.item !== null && lock.item.isLocked
    readonly property bool _isCovered: cover.item !== null && cover.item.isCovered && !ownWindow.active
    readonly property bool _savesPower: power.item !== null && power.item.isOnBattery

    Loader {
        id: lock
        objectName: "lockWatch"
        source: "LockWatch.qml"
    }

    Loader {
        id: cover
        objectName: "coverWatch"
        source: "CoverWatch.qml"
    }

    // Only where the switch shows: the slideshow.
    Loader {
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
