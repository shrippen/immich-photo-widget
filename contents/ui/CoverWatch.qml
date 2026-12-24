import QtQuick
import org.kde.taskmanager as TaskManager

/**
 * Whether the active window fills the screen, e.g. a film or a game.
 * Loaded on its own (RestWatch.qml): the widget runs without the task manager's module.
 */
Item {
    id: watch

    // Of the screen to look at.
    property alias screenGeometry: tasks.screenGeometry
    property bool isCovered: false

    TaskManager.TasksModel {
        id: tasks
        objectName: "tasks"
        filterByScreen: true
        // One row per window.
        groupMode: TaskManager.TasksModel.GroupDisabled
    }

    Instantiator {
        id: windows
        model: tasks

        delegate: QtObject {
            required property var model
            readonly property bool isCover: model.IsActive === true && model.IsFullScreen === true
            onIsCoverChanged: watch._look()
        }

        onObjectAdded: watch._look()
        onObjectRemoved: watch._look()
    }

    function _look() {
        let found = false;
        for (let i = 0; i < windows.count; i++) {
            found = found || windows.objectAt(i)?.isCover === true;
        }
        isCovered = found;
    }
}
