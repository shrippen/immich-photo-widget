import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts

import "Kante"
import "Period.js" as Period
import "PhotoSource.js" as Source

/** Which years the photos are of, as the settings of the widget and of the wallpaper ask it. */
ColumnLayout {
    id: rows

    // The stored settings
    property string period
    property bool inSeason
    property string contentSource

    signal periodChosen(string period)
    signal seasonToggled(bool inSeason)

    // What Immich remembers is of all years: a period and the season are of no use there alone.
    readonly property bool _isTimeless: Source.kinds(contentSource).join() === Source.Kind.MEMORIES
    readonly property var _periods: [Period.Span.ALL, Period.Span.YEAR, Period.Span.FIVE]

    Layout.fillWidth: true

    KanteSettingRow {
        Layout.fillWidth: true
        title: i18n("Period")
        enabled: !rows._isTimeless

        PageCombo {
            objectName: "period"
            model: [i18n("All years"), i18n("Last twelve months"), i18n("Last five years")]
            currentIndex: Math.max(0, rows._periods.indexOf(rows.period))
            onActivated: rows.periodChosen(rows._periods[currentIndex])
            Accessible.name: i18n("Period")
        }
    }

    SwitchRow {
        title: i18n("In season")
        switchName: "inSeason"
        enabled: !rows._isTimeless
        checked: rows.inSeason
        onToggled: rows.seasonToggled(checked)
    }

    QQC2.Label {
        objectName: "timelessNote"
        Layout.fillWidth: true
        visible: rows._isTimeless
        text: i18n("“On this day” always looks at all years.")
        wrapMode: Text.Wrap
    }
}
