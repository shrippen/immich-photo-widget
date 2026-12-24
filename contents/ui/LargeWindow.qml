import QtQuick
import QtQuick.Window

import "Kante"

/**
 * The window of the large photo: without a frame, over the panels, on the screen of the widget.
 * Declared once per widget, so it goes with it; its content exists only while it is open.
 */
Window {
    id: window

    required property var actions
    required property var feed
    required property var widgetState

    // Opens on the screen of this item, or comes to the front.
    function open(item) {
        const name = item.Screen.name;
        const home = Qt.application.screens.find(function(s) { return s.name === name; });
        if (home && !visible) {
            screen = home;
            // A window manager goes by where the window is, not only by its screen.
            x = home.virtualX;
            y = home.virtualY;
            width = home.width;
            height = home.height;
        }
        showFullScreen();
        requestActivate();
    }

    flags: Qt.Window | Qt.FramelessWindowHint
    // Not a dialog of the desktop or the panel: those would keep it below others.
    transientParent: null
    title: i18n("Photo")
    color: KanteStyle.stageColor
    visible: false

    Loader {
        id: content
        objectName: "content"
        anchors.fill: parent
        active: window.visible
        // A window of its own inherits no direction.
        LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
        LayoutMirroring.childrenInherit: true
        onLoaded: item.forceActiveFocus()

        sourceComponent: LargePhoto {
            actions: window.actions
            feed: window.feed
            widgetState: window.widgetState
            onCloseRequested: window.close()
        }
    }
}
