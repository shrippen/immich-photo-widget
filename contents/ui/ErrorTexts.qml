import QtQuick

import "ErrorKinds.js" as Errors

/** What went wrong and what to do, in plain words. */
QtObject {
    readonly property RightTexts _rights: RightTexts {}

    function text(kind) {
        switch (kind) {
        case Errors.ErrorKind.UNREACHABLE:
            return i18n("The photo server does not answer. Is this computer online?");
        case Errors.ErrorKind.KEY:
            return i18n("The photo server does not accept the API key. Please connect again in the settings.");
        case Errors.ErrorKind.PERMISSION:
            return i18n("The API key may not show these photos. The settings list the permissions it needs.");
        case Errors.ErrorKind.NOT_CONNECTED:
            return i18n("Connect to your photo server in the settings to see your photos here.");
        case Errors.ErrorKind.NO_ALBUM:
            return i18n("Please choose an album in the settings.");
        case Errors.ErrorKind.NO_PERSON:
            return i18n("Please choose a person in the settings.");
        case Errors.ErrorKind.EMPTY:
            return i18n("New photos appear here by themselves.");
        case Errors.ErrorKind.ALL_HIDDEN:
            return i18n("You hid every photo here. The button shows them again.");
        case Errors.ErrorKind.LOCKED:
            return i18n("The KDE wallet with the API key is locked. Please unlock it and try again.");
        case Errors.ErrorKind.NOT_STORED:
            return i18n("The API key could not be saved. Please unlock the KDE wallet and press “Connect” again.");
        default:
            return i18n("The widget tries again by itself.");
        }
    }

    // Heading of the widget's message.
    function title(kind) {
        switch (kind) {
        case Errors.ErrorKind.UNREACHABLE:
            return i18n("No connection");
        case Errors.ErrorKind.KEY:
            return i18n("Access refused");
        case Errors.ErrorKind.PERMISSION:
            return i18n("Not allowed");
        case Errors.ErrorKind.GONE:
            return i18n("Selection is gone");
        case Errors.ErrorKind.NOT_CONNECTED:
            return i18n("Not connected yet");
        case Errors.ErrorKind.NO_ALBUM:
            return i18n("No album chosen");
        case Errors.ErrorKind.NO_PERSON:
            return i18n("No person chosen");
        case Errors.ErrorKind.EMPTY:
            return i18n("No photos yet");
        case Errors.ErrorKind.ALL_HIDDEN:
            return i18n("All photos hidden");
        case Errors.ErrorKind.LOCKED:
            return i18n("Wallet locked");
        default:
            return i18n("Server problem");
        }
    }

    // Breeze icon of the widget's message.
    function icon(kind) {
        switch (kind) {
        case Errors.ErrorKind.UNREACHABLE:
            return "network-disconnect";
        case Errors.ErrorKind.KEY:
            return "dialog-password";
        case Errors.ErrorKind.PERMISSION:
            return "object-locked";
        case Errors.ErrorKind.GONE:
            return "dialog-warning";
        case Errors.ErrorKind.NOT_CONNECTED:
            return "network-connect";
        case Errors.ErrorKind.NO_ALBUM:
            return "folder-pictures";
        case Errors.ErrorKind.NO_PERSON:
            return "user-identity";
        case Errors.ErrorKind.EMPTY:
            return "image-x-generic";
        case Errors.ErrorKind.ALL_HIDDEN:
            return "view-hidden";
        case Errors.ErrorKind.LOCKED:
            return "wallet-closed";
        default:
            return "network-server-database";
        }
    }

    // The one sentence below the heading: there is little room in the widget.
    function sentence(kind) {
        switch (kind) {
        case Errors.ErrorKind.UNREACHABLE:
            return i18n("The photo server does not answer. The photos come back by themselves.");
        case Errors.ErrorKind.KEY:
            return i18n("Please connect again in the settings.");
        case Errors.ErrorKind.PERMISSION:
            return i18n("The settings list what the API key must be allowed to do.");
        case Errors.ErrorKind.GONE:
            return i18n("Please choose something else in the settings.");
        case Errors.ErrorKind.LOCKED:
            return i18n("Please unlock the KDE wallet and try again.");
        default:
            return text(kind);
        }
    }

    // In place of the sentence of an outage, where a new key took the kept photos.
    function lostToNewKey() {
        return i18n("The API key was changed, so the photos kept here were removed. New ones come once the photo server answers.");
    }

    // Why a key or address was refused: missing rights or the new address by name.
    // error: { kind, missing, address }; typed: the address as it was typed, "" where it is not in
    // question. A sentence must not ask for what is already there.
    function refusal(error, typed = "") {
        const isHttps = typed.toLowerCase().startsWith("https://");
        // Without a scheme https is tried first, so leaving out http:// leads on.
        if (error.kind === Errors.ErrorKind.UNREACHABLE && typed.toLowerCase().startsWith("http://")) {
            return i18n("No photo server answers at this address. Please check it or leave out http://.");
        }
        // Without a scheme http was tried already.
        if (error.kind === Errors.ErrorKind.UNREACHABLE && !isHttps) {
            return i18n("No photo server answers at this address. Please check it.");
        }
        // Immich has answered there, so never "no photo server".
        if (error.kind === Errors.ErrorKind.MOVED && !error.address) {
            return i18n("The photo server has moved, but the new address cannot be shown here. Ask whoever set it up.");
        }
        if (error.kind === Errors.ErrorKind.MOVED) {
            return i18n("The photo server has moved. Type this address: %1", error.address);
        }
        if (error.kind === Errors.ErrorKind.PLAIN_ONLY) {
            return i18n("The photo server can only be reached unencrypted. If you want that anyway, type this address: %1", error.address);
        }
        if (error.missing) {
            return i18n("%1. Allow this for the key in Immich and try again.", _rights.missing(error.missing));
        }
        return settingsText(error.kind);
    }

    // The same for somebody in the settings, who can correct address and key right there.
    function settingsText(kind) {
        switch (kind) {
        case Errors.ErrorKind.NOT_CONNECTED:
            return i18n("No key is stored for this photo server. Please paste your API key.");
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
