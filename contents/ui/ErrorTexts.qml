import QtQuick

import "ErrorKinds.js" as Errors

/** What went wrong and what to do, in plain words. */
QtObject {
    readonly property RightTexts _rights: RightTexts {}

    // In a row: the same as its text, or as what refusal says.
    readonly property string _asText: ""
    readonly property string _asRefusal: ""

    // What several rows say.
    readonly property string _serverProblem: i18n("Server problem")
    readonly property string _serverIcon: "network-server-database"
    readonly property string _triesAgain: i18n("The widget tries again by itself.")
    readonly property string _noImmich: i18n("There is no working Immich server at this address. Please check it.")
    readonly property string _serverBroken: i18n("The photo server has a problem. Please try again later.")

    // One row per kind of error, each with every field:
    //   title, icon    heading and Breeze icon of the widget's message
    //   text           what is wrong and what to do
    //   sentence       the one sentence below the heading: there is little room in the widget
    //   settings       for somebody in the settings, who can correct address and key right there
    //   list           for the lists of albums and people: the address is right, but nothing tries again
    //   setup          in the setup, whose button is named otherwise
    //   needsSettings  only a change in the settings helps
    readonly property var _rows: ({
        [Errors.ErrorKind.NONE]: {
            title: _serverProblem,
            icon: _serverIcon,
            text: _triesAgain,
            sentence: _asText,
            settings: _asText,
            list: _asText,
            setup: _asRefusal,
            needsSettings: false
        },
        [Errors.ErrorKind.UNREACHABLE]: {
            title: i18n("No connection"),
            icon: "network-disconnect",
            text: i18n("The photo server does not answer. Is this computer online?"),
            sentence: i18n("The photo server does not answer. The photos come back by themselves."),
            settings: i18n("The photo server does not answer. Please check the address. At home it often starts with “http://”."),
            list: _asText,
            setup: _asRefusal,
            needsSettings: false
        },
        [Errors.ErrorKind.KEY]: {
            title: i18n("Access refused"),
            icon: "dialog-password",
            text: i18n("The photo server does not accept the API key. Please connect again in the settings."),
            sentence: i18n("Please connect again in the settings."),
            settings: i18n("The photo server does not know this API key. Please copy it again."),
            list: _asText,
            setup: _asRefusal,
            needsSettings: true
        },
        [Errors.ErrorKind.PERMISSION]: {
            title: i18n("Not allowed"),
            icon: "object-locked",
            text: i18n("The API key may not show these photos. The settings list the permissions it needs."),
            sentence: i18n("The settings list what the API key must be allowed to do."),
            settings: _asText,
            list: _asText,
            setup: _asRefusal,
            needsSettings: true
        },
        [Errors.ErrorKind.NOT_OWN]: {
            title: _serverProblem,
            icon: _serverIcon,
            text: _triesAgain,
            sentence: _asText,
            settings: _asText,
            list: _asText,
            setup: _asRefusal,
            needsSettings: false
        },
        [Errors.ErrorKind.GONE]: {
            title: i18n("Selection is gone"),
            icon: "dialog-warning",
            text: _triesAgain,
            sentence: i18n("Please choose something else in the settings."),
            settings: _noImmich,
            list: _serverBroken,
            setup: _asRefusal,
            needsSettings: true
        },
        [Errors.ErrorKind.SERVER]: {
            title: _serverProblem,
            icon: _serverIcon,
            text: _triesAgain,
            sentence: _asText,
            settings: _noImmich,
            list: _serverBroken,
            setup: _asRefusal,
            needsSettings: false
        },
        [Errors.ErrorKind.NOT_CONNECTED]: {
            title: i18n("Not connected yet"),
            icon: "network-connect",
            text: i18n("Connect to your photo server in the settings to see your photos here."),
            sentence: _asText,
            settings: i18n("No key is stored for this photo server. Please paste your API key."),
            list: _asText,
            setup: _asRefusal,
            needsSettings: true
        },
        [Errors.ErrorKind.NO_ALBUM]: {
            title: i18n("No album chosen"),
            icon: "folder-pictures",
            text: i18n("Please choose an album in the settings."),
            sentence: _asText,
            settings: _asText,
            list: _asText,
            setup: _asRefusal,
            needsSettings: true
        },
        [Errors.ErrorKind.NO_PERSON]: {
            title: i18n("No person chosen"),
            icon: "user-identity",
            text: i18n("Please choose a person in the settings."),
            sentence: _asText,
            settings: _asText,
            list: _asText,
            setup: _asRefusal,
            needsSettings: true
        },
        [Errors.ErrorKind.NO_THEME]: {
            title: i18n("No theme chosen"),
            icon: "edit-find",
            text: i18n("Please choose a theme in the settings."),
            sentence: _asText,
            settings: _asText,
            list: _asText,
            setup: _asRefusal,
            needsSettings: true
        },
        [Errors.ErrorKind.NO_SEARCH]: {
            title: i18n("Themes not possible"),
            icon: "edit-find",
            text: i18n("Your photo server cannot search inside pictures. Please choose another source in the settings."),
            sentence: _asText,
            settings: _asText,
            list: _asText,
            setup: _asRefusal,
            needsSettings: true
        },
        [Errors.ErrorKind.SEARCH_AWAY]: {
            title: i18n("Image search not answering"),
            icon: "edit-find",
            text: i18n("The picture search of your photo server does not answer right now. The widget keeps trying; or choose another source in the settings."),
            sentence: _asText,
            settings: _asText,
            list: _asText,
            setup: _asRefusal,
            needsSettings: false
        },
        [Errors.ErrorKind.NO_MATCH]: {
            title: i18n("Nothing found"),
            icon: "edit-find",
            text: i18n("No photos for your themes yet. New photos appear here by themselves."),
            sentence: _asText,
            settings: _asText,
            list: _asText,
            setup: _asRefusal,
            needsSettings: false
        },
        [Errors.ErrorKind.OUT_OF_PERIOD]: {
            title: i18n("Nothing from this time"),
            icon: "view-calendar",
            text: i18n("No photos from this time. Please change the period in the settings, under “More”."),
            sentence: _asText,
            settings: _asText,
            list: _asText,
            setup: _asRefusal,
            needsSettings: true
        },
        [Errors.ErrorKind.EMPTY]: {
            title: i18n("No photos yet"),
            icon: "image-x-generic",
            text: i18n("New photos appear here by themselves."),
            sentence: _asText,
            settings: _asText,
            list: _asText,
            setup: _asRefusal,
            needsSettings: false
        },
        [Errors.ErrorKind.ALL_HIDDEN]: {
            title: i18n("All photos hidden"),
            icon: "view-hidden",
            text: i18n("You hid every photo here. The button shows them again."),
            sentence: _asText,
            settings: _asText,
            list: _asText,
            setup: _asRefusal,
            needsSettings: false
        },
        [Errors.ErrorKind.LOCKED]: {
            title: i18n("Wallet locked"),
            icon: "wallet-closed",
            text: i18n("The KDE wallet with the API key is locked. Please unlock it and try again."),
            sentence: i18n("Please unlock the KDE wallet and try again."),
            settings: _asText,
            list: _asText,
            setup: _asRefusal,
            needsSettings: false
        },
        [Errors.ErrorKind.NOT_STORED]: {
            title: _serverProblem,
            icon: _serverIcon,
            text: i18n("The API key could not be saved. Please unlock the KDE wallet and press “Connect” again."),
            sentence: _asText,
            settings: _asText,
            list: _asText,
            setup: i18n("The key could not be saved. Please unlock the KDE wallet and press “Next” again."),
            needsSettings: false
        },
        [Errors.ErrorKind.PLAIN_ONLY]: {
            title: _serverProblem,
            icon: _serverIcon,
            text: _triesAgain,
            sentence: _asText,
            settings: _asText,
            list: _asText,
            setup: _asRefusal,
            needsSettings: false
        },
        [Errors.ErrorKind.MOVED]: {
            title: _serverProblem,
            icon: _serverIcon,
            text: _triesAgain,
            sentence: _asText,
            settings: _asText,
            list: _asText,
            setup: _asRefusal,
            needsSettings: false
        }
    })

    function text(kind) {
        return _rows[kind].text;
    }

    function title(kind) {
        return _rows[kind].title;
    }

    function icon(kind) {
        return _rows[kind].icon;
    }

    // word: the own word of "Themes", which is named where nothing fits it
    function sentence(kind, word = "") {
        if (kind === Errors.ErrorKind.NO_MATCH && word !== "") {
            return i18n("No photos for “%1” yet. New photos appear here by themselves.", word);
        }
        return _rows[kind].sentence || text(kind);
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

    // The same in the setup.
    function setupRefusal(error, typed = "") {
        return _rows[error.kind].setup || refusal(error, typed);
    }

    function settingsText(kind) {
        return _rows[kind].settings || text(kind);
    }

    function listText(kind) {
        return _rows[kind].list || text(kind);
    }

    function needsSettings(kind) {
        return _rows[kind].needsSettings;
    }
}
