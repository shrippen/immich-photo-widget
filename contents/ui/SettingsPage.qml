import QtQuick
import org.kde.kcmutils as KCM
import org.kde.plasma.plasmoid

import "PhotoSource.js" as Source

// The base of every settings page. Plasma hands each page all settings of
// contents/config/main.xml with their defaults and warns about each one the page
// does not declare. cfg_ properties are synced with the KConfig keys.
//
// "OK" and "Apply" write every cfg_ property back, so what the widget changes while the page is open
// would be undone. The page takes it over, unless the user changed that very setting here:
//
//   widget writes ─► Plasmoid.configuration ─► cfg_x == _taken.x ? cfg_x = new : the user's stays
KCM.SimpleKCM {
    id: settingsPage

    // Enter nobody on the page takes must not reach the window: there it presses “OK”, which
    // closes it, with what was typed. The window's own buttons are outside the page, and Escape
    // stays the window's.
    Keys.onReturnPressed: function(event) {
        event.accepted = true;
    }
    Keys.onEnterPressed: function(event) {
        event.accepted = true;
    }

    // Every page scrolls along with the keyboard focus and keeps it.
    FocusReveal {
        id: focusReveal
        flickable: settingsPage.flickable
    }

    // For a page that scrolls on its own account, e.g. within a list of tiles
    function reveal(item) {
        focusReveal.show(item);
    }

    // Address or key revision came from the widget.
    signal connectionTaken()

    // Plasma's KConfigPropertyMap; its valueChanged() tells of writes made in QML, as the widget's.
    readonly property var _config: Plasmoid.configuration || null
    // Each setting as the page last got it, as JSON text.
    // WARN: a list read from the KConfigPropertyMap is a live reference, which changes with the
    // setting. Kept as it is, what was taken would never differ; cfg_ properties get copies.
    property var _taken: ({})
    // What belongs together is never taken one from each side.
    readonly property var _connection: ["serverUrl", "keyRevision"]
    readonly property var _groups: [_connection].concat(Source.picks())

    readonly property Connections _outside: Connections {
        target: settingsPage._config
        function onValueChanged(key) {
            settingsPage._take(key);
        }
    }

    Component.onCompleted: {
        if (!_config) {
            return;
        }
        _config.keys().forEach(function(key) {
            settingsPage._taken[key] = JSON.stringify(settingsPage._config[key]);
            // Plasma may have handed the page the reference itself.
            const name = "cfg_" + key;
            if (typeof settingsPage[name] === "object") {
                settingsPage[name] = settingsPage._copy(settingsPage[name]);
            }
        });
    }

    function _copy(value) {
        return JSON.parse(JSON.stringify(value));
    }

    function _take(key) {
        const names = _groups.find(function(group) { return group.includes(key); }) || [key];
        const isChanged = names.some(function(name) {
            return JSON.stringify(settingsPage["cfg_" + name]) !== settingsPage._taken[name];
        });
        // E.g. after "Apply": the user's value is the widget's now.
        const isSaved = names.every(function(name) {
            return JSON.stringify(settingsPage["cfg_" + name]) === JSON.stringify(settingsPage._config[name]);
        });
        if (isChanged && !isSaved) {
            return;
        }

        let isNew = false;
        names.forEach(function(name) {
            const value = settingsPage._config[name];
            const text = JSON.stringify(value);
            settingsPage._taken[name] = text;
            if (JSON.stringify(settingsPage["cfg_" + name]) !== text) {
                settingsPage["cfg_" + name] = settingsPage._copy(value);
                isNew = true;
            }
        });
        if (isNew && names === _connection) {
            connectionTaken();
        }
    }

    property string cfg_serverUrl:         ""
    property int    cfg_keyRevision:       0
    property bool   cfg_setupOpen:         false
    property string cfg_viewMode:          "slideshow"
    property int    cfg_slideshowInterval: 10
    property int    cfg_refreshInterval:   300
    property int    cfg_photoCount:        30
    property string cfg_contentSource:     "recent" // space-separated kinds
    property string cfg_albumId:           ""   // comma-separated IDs
    property var    cfg_albumName:         []
    property string cfg_personId:          ""   // comma-separated IDs
    property var    cfg_personName:        []
    property string cfg_themes:            ""   // space-separated names, see Themes.js
    property string cfg_themeWord:         ""
    property string cfg_period:            "all"
    property bool   cfg_inSeason:          false
    property bool   cfg_shufflePhotos:     false
    property bool   cfg_useAllPhotos:      false
    property bool   cfg_showDateAndPlace:  true
    property bool   cfg_showPeople:        true
    property double cfg_widgetOpacity:     1.0
    property var    cfg_hiddenPhotos:      []
    property string cfg_frameStyle:        "rounded"
    property int    cfg_dailyResetHour:    0
    property bool   cfg_pauseOnBattery:    false

    // cfg_*Default stubs — Plasma injects these alongside cfg_* properties
    property string cfg_serverUrlDefault:        ""
    property int    cfg_keyRevisionDefault:      0
    property bool   cfg_setupOpenDefault:        false
    property string cfg_viewModeDefault:         "slideshow"
    property int    cfg_slideshowIntervalDefault: 10
    property int    cfg_refreshIntervalDefault:   300
    property int    cfg_photoCountDefault:        30
    property string cfg_contentSourceDefault:    "recent"
    property string cfg_albumIdDefault:          ""
    property var    cfg_albumNameDefault:        []
    property string cfg_personIdDefault:         ""
    property var    cfg_personNameDefault:       []
    property string cfg_themesDefault:           ""
    property string cfg_themeWordDefault:        ""
    property string cfg_periodDefault:           "all"
    property bool   cfg_inSeasonDefault:         false
    property bool   cfg_shufflePhotosDefault:    false
    property bool   cfg_useAllPhotosDefault:     false
    property bool   cfg_showDateAndPlaceDefault: true
    property bool   cfg_showPeopleDefault:       true
    property double cfg_widgetOpacityDefault:    1.0
    property var    cfg_hiddenPhotosDefault:     []
    property string cfg_frameStyleDefault:       "rounded"
    property int    cfg_dailyResetHourDefault:   0
    property bool   cfg_pauseOnBatteryDefault:   false
}
