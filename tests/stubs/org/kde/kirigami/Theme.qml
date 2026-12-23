pragma Singleton
import QtQuick

QtObject {
    readonly property color negativeTextColor: "red"
    readonly property color positiveTextColor: "green"
    readonly property color neutralTextColor: "orange"
    readonly property color textColor: "black"
    readonly property color disabledTextColor: "gray"
    readonly property color backgroundColor: "white"
    readonly property color alternateBackgroundColor: "gray"
    readonly property color highlightColor: "blue"
    readonly property color focusColor: "cyan"
    // Read by KanteStyle, which forwards the theme.
    readonly property color highlightedTextColor: "white"
    readonly property color linkColor: "navy"
    readonly property color visitedLinkColor: "purple"
    readonly property font defaultFont: Qt.application.font
    readonly property font smallFont: Qt.application.font
}
