.pragma library

// What holds where the settings do not have it: the wallpaper offers no choice of these. The same
// values as the defaults of the widget, contents/config/main.xml.
const FIXED = {
    refreshInterval: 300,
    photoCount: 30,
    shufflePhotos: false,
    dailyResetHour: 0
};

function read(settings, name) {
    return settings[name] ?? FIXED[name];
}
