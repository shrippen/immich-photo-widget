import QtQuick
import "../../contents/ui"

// The bar of the large view, with the focus on "hide", counting what it hides.
Item {
    id: root
    width: 600
    height: 100

    property int hidden: 0

    function i18n(text) {
        return text;
    }

    PhotoBar {
        id: bar
        canEnlarge: false
        room: 600
        actions: QtObject {
            property bool hasPhoto: true
            property bool canBrowse: true
            property bool isPair: false
            property bool isFavorite: false
            property bool paused: false
            function hide() {
                root.hidden++;
            }
        }
    }

    Component.onCompleted: {
        const row = Array.from(bar.children).find(item => Array.from(item.children).some(b => b.objectName === "hide"));
        Array.from(row.children).find(b => b.objectName === "hide").forceActiveFocus(Qt.TabFocusReason);
    }
}
