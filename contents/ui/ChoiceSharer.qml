import QtQuick

import "ChoiceStore.js" as Choices

/** Keeps note of what a widget shows, for the setup of the wallpaper, see ChoiceStore. */
QtObject {
    id: sharer

    // Has the properties of Plasmoid.configuration.
    required property var settings
    required property string widgetId
    property bool isSettingUp: false

    // Plasma writes the settings one by one, and the database holds up a frame.
    property int delay: 1000

    readonly property string _choice: isSettingUp ? "" : JSON.stringify(Choices.choiceOf(settings))
    on_ChoiceChanged: _later.restart()

    readonly property Timer _later: Timer {
        interval: sharer.delay
        running: true
        onTriggered: {
            if (sharer._choice !== "") {
                Choices.save(sharer.widgetId, JSON.parse(sharer._choice), Date.now());
            }
        }
    }
}
