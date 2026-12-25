import QtQuick
import QtTest
import "../../contents/ui"
import "../../contents/ui/ErrorKinds.js" as Errors

// What is said for every kind of error: heading, icon and sentences, word for word.
TestCase {
    id: test
    name: "ErrorTexts"
    when: windowShown
    width: 400
    height: 400
    visible: true

    readonly property string offline: "The photo server does not answer. Is this computer online?"
    readonly property string triesAgain: "The widget tries again by itself."
    readonly property string noImmich: "There is no working Immich server at this address. Please check it."
    readonly property string broken: "The photo server has a problem. Please try again later."

    Component { id: texts; ErrorTexts {} }
    Component { id: views; SetupView { width: 360; height: 300 } }
    Component {
        id: configs
        QtObject {
            property string serverUrl: ""
            property int keyRevision: 0
            property bool setupOpen: false
            property string contentSource: "recent"
            property string albumId: ""
            property var albumName: []
            property string personId: ""
            property var personName: []
        }
    }

    function i18n(text) {
        const args = Array.from(arguments).slice(1);
        return text.replace(/%(\d)/g, function(all, n) { return args[n - 1]; });
    }

    function i18np(one, many, count) {
        return (count === 1 ? one : many).replace("%1", count);
    }

    // A row without sentence, settings, list or setup says there what text says (setup: what
    // refusal says, which is settings).
    function said(tag, kind, title, icon, text, other) {
        const settings = other.settings || text;
        return {
            tag: tag, kind: kind, title: title, icon: icon, text: text,
            sentence: other.sentence || text,
            settings: settings,
            list: other.list || text,
            refusal: other.refusal || settings,
            setup: other.setup || other.refusal || settings,
            needsSettings: other.needsSettings === true
        };
    }

    function plain(tag, kind, text, other) {
        return said(tag, kind, "Server problem", "network-server-database", text, other);
    }

    function test_kind_data() {
        const Kind = Errors.ErrorKind;
        const keyRefused = "The photo server does not accept the API key. Please connect again in the settings.";
        const lacking = "The API key may not show these photos. The settings list the permissions it needs.";
        const notConnected = "Connect to your photo server in the settings to see your photos here.";
        const noSearch = "Your photo server cannot search inside pictures. Please choose another source in the settings.";
        const locked = "The KDE wallet with the API key is locked. Please unlock it and try again.";
        const unencrypted = "The photo server can only be reached unencrypted. If you want that anyway, type this address: there";

        return [
            plain("none", Kind.NONE, triesAgain, {}),
            said("unreachable", Kind.UNREACHABLE, "No connection", "network-disconnect", offline, {
                sentence: "The photo server does not answer. The photos come back by themselves.",
                settings: "The photo server does not answer. Please check the address. At home it often starts with “http://”.",
                refusal: "No photo server answers at this address. Please check it."
            }),
            said("key", Kind.KEY, "Access refused", "dialog-password", keyRefused, {
                sentence: "Please connect again in the settings.",
                settings: "The photo server does not know this API key. Please copy it again.",
                needsSettings: true
            }),
            said("permission", Kind.PERMISSION, "Not allowed", "object-locked", lacking, {
                sentence: "The settings list what the API key must be allowed to do.",
                needsSettings: true
            }),
            plain("notOwn", Kind.NOT_OWN, triesAgain, {}),
            said("gone", Kind.GONE, "Selection is gone", "dialog-warning", triesAgain, {
                sentence: "Please choose something else in the settings.",
                settings: noImmich,
                list: broken,
                needsSettings: true
            }),
            plain("server", Kind.SERVER, triesAgain, { settings: noImmich, list: broken }),
            said("notConnected", Kind.NOT_CONNECTED, "Not connected yet", "network-connect", notConnected, {
                settings: "No key is stored for this photo server. Please paste your API key.",
                needsSettings: true
            }),
            said("noAlbum", Kind.NO_ALBUM, "No album chosen", "folder-pictures",
                 "Please choose an album in the settings.", { needsSettings: true }),
            said("noPerson", Kind.NO_PERSON, "No person chosen", "user-identity",
                 "Please choose a person in the settings.", { needsSettings: true }),
            said("noTheme", Kind.NO_THEME, "No theme chosen", "edit-find",
                 "Please choose a theme in the settings.", { needsSettings: true }),
            said("noSearch", Kind.NO_SEARCH, "Themes not possible", "edit-find",
                 noSearch, { needsSettings: true }),
            said("noMatch", Kind.NO_MATCH, "Nothing found", "edit-find",
                 "No photos for your themes yet. New photos appear here by themselves.", {}),
            said("outOfPeriod", Kind.OUT_OF_PERIOD, "Nothing from this time", "view-calendar",
                 "No photos from this time. Please change the period in the settings, under “More”.",
                 { needsSettings: true }),
            said("empty", Kind.EMPTY, "No photos yet", "image-x-generic",
                 "New photos appear here by themselves.", {}),
            said("allHidden", Kind.ALL_HIDDEN, "All photos hidden", "view-hidden",
                 "You hid every photo here. The button shows them again.", {}),
            said("locked", Kind.LOCKED, "Wallet locked", "wallet-closed", locked, {
                sentence: "Please unlock the KDE wallet and try again."
            }),
            plain("notStored", Kind.NOT_STORED,
                  "The API key could not be saved. Please unlock the KDE wallet and press “Connect” again.", {
                setup: "The key could not be saved. Please unlock the KDE wallet and press “Next” again."
            }),
            plain("plainOnly", Kind.PLAIN_ONLY, triesAgain, { refusal: unencrypted }),
            plain("moved", Kind.MOVED, triesAgain, {
                refusal: "The photo server has moved. Type this address: there"
            })
        ];
    }

    function test_kind(data) {
        const words = createTemporaryObject(texts, test);
        compare(words.title(data.kind), data.title);
        compare(words.icon(data.kind), data.icon);
        compare(words.text(data.kind), data.text);
        compare(words.sentence(data.kind), data.sentence);
        compare(words.settingsText(data.kind), data.settings);
        compare(words.listText(data.kind), data.list);
        compare(words.refusal({ kind: data.kind, address: "there" }), data.refusal);
        compare(words.needsSettings(data.kind), data.needsSettings);
    }

    // The setup's button is named otherwise than the one of the settings.
    function test_setup_data() {
        return test_kind_data().filter(function(row) { return row.kind !== Errors.ErrorKind.NONE; });
    }

    function test_setup(data) {
        const view = createTemporaryObject(views, test, { settings: createTemporaryObject(configs, test) });
        view._keyTaken({ kind: data.kind, address: "there" });
        compare(view._problem, data.setup);
    }

    // The own word is named, the other kinds do not care.
    function test_word() {
        const words = createTemporaryObject(texts, test);
        compare(words.sentence(Errors.ErrorKind.NO_MATCH, "Oldtimer"),
                "No photos for “Oldtimer” yet. New photos appear here by themselves.");
        compare(words.sentence(Errors.ErrorKind.EMPTY, "Oldtimer"), "New photos appear here by themselves.");
    }

    function test_lostToNewKey() {
        compare(createTemporaryObject(texts, test).lostToNewKey(),
                "The API key was changed, so the photos kept here were removed. New ones come once the photo server answers.");
    }
}
