import QtQuick
import org.kde.plasma.configuration

ConfigModel {
    ConfigCategory {
        name: i18n("Photos")
        icon: "folder-pictures"
        source: "configPhotos.qml"
    }
    ConfigCategory {
        name: i18n("Look")
        icon: "viewimage"
        source: "configLook.qml"
    }
    ConfigCategory {
        name: i18n("Connection")
        icon: "network-connect"
        source: "configConnection.qml"
    }
}
