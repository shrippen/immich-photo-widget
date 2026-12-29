import QtQuick

import "ChoiceStore.js" as Choices

/** Keeps note of what a widget shows, for the setup of the wallpaper, see ChoiceStore. */
QtObject {
    id: sharer

    // Has the properties of Plasmoid.configuration.
    required property var settings
    required property string widgetId
    property bool isSettingUp: false
    // Taken off the desktop: its photos are no longer on offer.
    property bool isRemoved: false
    onIsRemovedChanged: {
        if (isRemoved) {
            _noted = Choices.noted(widgetId);
            Choices.forget(widgetId);
            return;
        }
        // Plasma's "Undo": as it was, also in age.
        if (_noted) {
            Choices.save(widgetId, _noted.choice, _noted.changed);
        }
        _later.restart();
    }
    property var _noted: null

    // Plasma writes the settings one by one, and the database holds up a frame.
    property int delay: 1000

    readonly property string _choice: isSettingUp ? "" : JSON.stringify(Choices.choiceOf(settings))
    on_ChoiceChanged: _later.restart()

    readonly property Timer _later: Timer {
        interval: sharer.delay
        running: true
        onTriggered: {
            if (sharer._choice !== "" && !sharer.isRemoved) {
                Choices.save(sharer.widgetId, JSON.parse(sharer._choice), Date.now());
            }
        }
    }
}
