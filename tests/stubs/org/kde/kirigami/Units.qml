pragma Singleton
import QtQuick

// Stands in for Kirigami, so the views run without KDE.
QtObject {
    readonly property int gridUnit: 18
    readonly property int smallSpacing: 4
    readonly property int largeSpacing: 8
    readonly property int cornerRadius: 5
    readonly property int longDuration: 200
    readonly property int toolTipDelay: 700
    readonly property QtObject iconSizes: QtObject {
        readonly property int small: 16
        readonly property int smallMedium: 22
        readonly property int medium: 32
        readonly property int huge: 64
    }
}
