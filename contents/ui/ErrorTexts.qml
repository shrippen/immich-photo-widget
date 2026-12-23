import QtQuick

import "ErrorKinds.js" as Errors

/** What went wrong and what to do, in one or two plain sentences. */
QtObject {
    function text(kind) {
        switch (kind) {
        case Errors.ErrorKind.UNREACHABLE:
            return i18n("The photo server does not answer. Is this computer online?");
        case Errors.ErrorKind.KEY:
            return i18n("The photo server does not accept the API key. Please connect again in the settings.");
        case Errors.ErrorKind.PERMISSION:
            return i18n("The API key may not show these photos. The settings list the permissions it needs.");
        case Errors.ErrorKind.GONE:
            return i18n("What you chose no longer exists. Please choose something else in the settings.");
        case Errors.ErrorKind.NOT_CONNECTED:
            return i18n("Connect to your photo server in the settings to see your photos here.");
        case Errors.ErrorKind.NO_ALBUM:
            return i18n("Please choose an album in the settings.");
        case Errors.ErrorKind.NO_PERSON:
            return i18n("Please choose a person in the settings.");
        case Errors.ErrorKind.EMPTY:
            return i18n("There are no photos here yet.");
        case Errors.ErrorKind.LOCKED:
            return i18n("The KDE wallet with the API key is locked. Please unlock it and try again.");
        case Errors.ErrorKind.NOT_STORED:
            return i18n("The API key could not be saved. Please unlock the KDE wallet and press “Connect” again.");
        default:
            return i18n("The photo server has a problem. The widget tries again by itself.");
        }
    }

    // The same for somebody in the settings, who can correct address and key right there.
    function settingsText(kind) {
        switch (kind) {
        case Errors.ErrorKind.KEY:
            return i18n("The photo server does not know this API key. Please copy it again.");
        case Errors.ErrorKind.UNREACHABLE:
            return i18n("The photo server does not answer. Please check the address. At home it often starts with “http://”.");
        case Errors.ErrorKind.GONE:
        case Errors.ErrorKind.SERVER:
            return i18n("There is no working Immich server at this address. Please check it.");
        default:
            return text(kind);
        }
    }

    // The same for the lists of albums and people: the address is right, but nothing tries again.
    function listText(kind) {
        if (kind === Errors.ErrorKind.GONE || kind === Errors.ErrorKind.SERVER) {
            return i18n("The photo server has a problem. Please try again later.");
        }
        return text(kind);
    }

    // True when only a change in the settings helps.
    function needsSettings(kind) {
        return [Errors.ErrorKind.KEY, Errors.ErrorKind.PERMISSION, Errors.ErrorKind.GONE, Errors.ErrorKind.NOT_CONNECTED,
                Errors.ErrorKind.NO_ALBUM, Errors.ErrorKind.NO_PERSON].includes(kind);
    }
}
