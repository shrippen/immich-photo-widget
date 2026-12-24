import QtQuick

// Stands in for the windows of the task manager; a test appends them, e.g.
// { IsActive: true, IsFullScreen: true }. The real model filters by screen itself.
ListModel {
    enum Grouping { GroupDisabled = 1 }

    property bool filterByScreen: false
    property rect screenGeometry
    property int groupMode: 0
}
