import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

import "Kante"
import "Steps.js" as Steps
import "ViewModes.js" as Views

/**
 * How often a new photo shows, in words. The last step, a day, is the daily photo; every
 * other one is the slideshow. Only a move by the person reports a choice.
 *
 *   5 s ── 10 s ── 30 s ── 1 min ── 10 min ── 1 h ── day
 *   └──────────────── slideshow ──────────────────┘   daily
 */
ColumnLayout {
    id: pace

    // The stored settings
    property string viewMode
    property int seconds

    signal chosen(string viewMode, int seconds)

    readonly property var _seconds: [5, 10, 30, 60, 600, 3600]
    readonly property var _words: [
        i18n("every 5 seconds"), i18n("every 10 seconds"), i18n("every 30 seconds"),
        i18n("every minute"), i18n("every 10 minutes"), i18n("every hour"), i18n("every day")
    ]
    readonly property int _step: viewMode === Views.View.DAILY ? _seconds.length
                                                               : Steps.nearest(_seconds, seconds)

    function _choose(step) {
        if (step === _seconds.length) {
            chosen(Views.View.DAILY, seconds);
            return;
        }
        chosen(Views.View.SLIDESHOW, _seconds[step]);
    }

    spacing: Kirigami.Units.smallSpacing

    KanteSectionLabel {
        id: title
        Layout.fillWidth: true
        text: i18n("New photo: %1", pace._words[pace._step])
        wrapMode: Text.Wrap
    }

    QQC2.Slider {
        Layout.fillWidth: true
        from: 0
        to: pace._seconds.length
        stepSize: 1
        snapMode: QQC2.Slider.SnapAlways
        value: pace._step
        onMoved: pace._choose(Math.round(value))
        Accessible.name: title.text
    }

    // The two ends of the slider
    RowLayout {
        Layout.fillWidth: true

        QQC2.Label {
            Layout.fillWidth: true
            text: i18n("5 seconds")
            color: KanteStyle.mutedTextColor
            wrapMode: Text.Wrap
        }

        QQC2.Label {
            text: i18n("every day")
            color: KanteStyle.mutedTextColor
        }
    }
}
