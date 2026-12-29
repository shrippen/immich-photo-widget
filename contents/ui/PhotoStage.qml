import QtQuick

import "ViewModes.js" as Views
import "FixedSettings.js" as Fixed

/**
 * The slideshow or the photo of the day. There is one per widget, whether it shows or not: in a
 * panel it goes on while closed, and opening it loads nothing anew.
 */
Item {
    id: stage

    required property var feed
    // Has the properties of Plasmoid.configuration.
    required property var settings
    required property string widgetId
    // The slideshow holds its change of photos.
    property bool isResting: false
    // The large view is open.
    property bool isEnlarged: false
    // Somebody can see the area, not so behind a closed popup.
    property bool isAreaSeen: true

    // SlideshowView or DailyPhotoView
    readonly property var view: loader.item
    readonly property string shownSource: view ? view.shownSource : ""
    readonly property var shownFaces: view ? view.shownFaces : []

    anchors.fill: parent

    Loader {
        id: loader
        anchors.fill: parent
        sourceComponent: stage.settings.viewMode === Views.View.SLIDESHOW ? slideshow : dailyPhoto
    }

    Component {
        id: slideshow
        SlideshowView {
            feed: stage.feed
            intervalSeconds: stage.settings.slideshowInterval
            isResting: stage.isResting
            isEnlarged: stage.isEnlarged
            isAreaSeen: stage.isAreaSeen
        }
    }

    Component {
        id: dailyPhoto
        DailyPhotoView {
            feed: stage.feed
            widgetId: stage.widgetId
            sourceId: stage.feed.chosenSource
            resetHour: Fixed.read(stage.settings, "dailyResetHour")
        }
    }
}
