.pragma library
.import "TextTables.js" as Tables

// The wallpaper's texts, in place of KDE's i18n(): Plasma reads no catalog from a wallpaper's
// package before 6.8, and never on the lock screen. TextTables.js is written by the package script
// from translate/translations.json.

const ENGLISH = "";

// The first language of the person which has texts, e.g. ["de-Latn-AT", "de-AT", "fr"] gives "de".
// English, where it comes first or none fits.
function pick(languages) {
    for (const name of languages) {
        const parts = name.split(/[-_]/);
        if (parts[0] === "en") {
            return ENGLISH;
        }
        const region = parts.slice(1).find(function(part) { return /^[A-Z]{2}$/.test(part); });
        const regional = parts[0] + "_" + region;
        if (regional in Tables.TEXTS) {
            return regional;
        }
        if (parts[0] in Tables.TEXTS) {
            return parts[0];
        }
    }
    return ENGLISH;
}

const LANGUAGE = pick(Qt.locale().uiLanguages);

// The text before its placeholders are filled. `many` and `count` only for a text with a number.
function lookup(language, text, many, count) {
    const known = language === ENGLISH ? undefined : Tables.TEXTS[language][text];
    if (many === undefined) {
        return known === undefined ? text : known;
    }
    if (known === undefined) {
        return count === 1 ? text : many;
    }
    return known[Tables.PLURALS[language](count)];
}

// %1 is the first value; whole numbers are written as KDE writes them, e.g. "1.000".
function fill(text, values) {
    return text.replace(/%(\d)/g, function(all, place) {
        const value = values[place - 1];
        if (value === undefined) {
            return all;
        }
        return Number.isInteger(value) ? value.toLocaleString(Qt.locale(), "f", 0) : String(value);
    });
}

function i18n(text, ...values) {
    return fill(lookup(LANGUAGE, text), values);
}

// No text of ours has two meanings: the context changes nothing.
function i18nc(context, text, ...values) {
    return i18n(text, ...values);
}

function i18np(one, many, count, ...values) {
    return fill(lookup(LANGUAGE, one, many, count), [count, ...values]);
}
