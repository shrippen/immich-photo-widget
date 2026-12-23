import QtQuick
import org.kde.kcmutils as KCM

// The base of every settings page. Plasma hands each page all settings of
// contents/config/main.xml with their defaults and warns about each one the page
// does not declare. cfg_ properties are synced with the KConfig keys.
KCM.SimpleKCM {
    property string cfg_serverUrl:         ""
    property int    cfg_keyRevision:       0
    property bool   cfg_setupOpen:         false
    property string cfg_viewMode:          "slideshow"
    property int    cfg_slideshowInterval: 10
    property int    cfg_refreshInterval:   300
    property int    cfg_photoCount:        30
    property string cfg_contentSource:     "recent"
    property string cfg_albumId:           ""   // comma-separated IDs
    property var    cfg_albumName:         []
    property string cfg_personId:          ""   // comma-separated IDs
    property var    cfg_personName:        []
    property bool   cfg_shufflePhotos:     false
    property bool   cfg_useAllPhotos:      false
    property bool   cfg_showDateAndPlace:  true
    property bool   cfg_showPeople:        true
    property double cfg_widgetOpacity:     1.0
    property var    cfg_hiddenPhotos:      []
    property string cfg_frameStyle:        "rounded"
    property int    cfg_dailyResetHour:    0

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
    property bool   cfg_shufflePhotosDefault:    false
    property bool   cfg_useAllPhotosDefault:     false
    property bool   cfg_showDateAndPlaceDefault: true
    property bool   cfg_showPeopleDefault:       true
    property double cfg_widgetOpacityDefault:    1.0
    property var    cfg_hiddenPhotosDefault:     []
    property string cfg_frameStyleDefault:       "rounded"
    property int    cfg_dailyResetHourDefault:   0
}
