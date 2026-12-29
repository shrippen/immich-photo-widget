import QtQuick
import QtQuick.Window
import org.kde.kirigami as Kirigami

/** The window of the hidden photos. Its content exists only while it is open. */
Window {
    id: window

    required property var actions
    required property var feed

    // Opens on the screen of this item, or comes to the front.
    function open(item) {
        const name = item.Screen.name;
        const home = Qt.application.screens.find(function(s) { return s.name === name; });
        if (home && !visible) {
            screen = home;
            x = home.virtualX + (home.width - width) / 2;
            y = home.virtualY + (home.height - height) / 2;
        }
        show();
        raise();
        requestActivate();
    }

    width: Kirigami.Units.gridUnit * 36
    height: Kirigami.Units.gridUnit * 28
    minimumWidth: Kirigami.Units.gridUnit * 16
    minimumHeight: Kirigami.Units.gridUnit * 14
    // Not a dialog of the desktop or the panel: those would keep it below others.
    transientParent: null
    title: i18n("Hidden photos")
    visible: false

    Loader {
        objectName: "content"
        anchors.fill: parent
        active: window.visible
        // A window of its own inherits no direction.
        LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
        LayoutMirroring.childrenInherit: true
        onLoaded: item.start()

        sourceComponent: HiddenPhotos {
            actions: window.actions
            feed: window.feed
            onCloseRequested: window.close()
        }
    }
}
