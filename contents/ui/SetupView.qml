import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components 3.0 as PlasmaComponents3

import "Kante"
import "KantePlasma"
import "Addresses.js" as Addresses
import "ErrorKinds.js" as Errors
import "PhotoSource.js" as Source

/**
 * From the new widget to the first photo in three steps. It holds what was typed and chosen; the
 * steps only show it.
 *
 *   ADDRESS ─ ping ─► KEY ─ check, wallet ─► PHOTOS ─ "Done"
 *     nothing stored     address and key stored    source stored
 */
Rectangle {
    id: setup

    // Has the properties of Plasmoid.configuration.
    required property var settings

    // The widget's list of photos, which tries again by itself while the server is away.
    property var feed: null

    enum Step { ADDRESS, KEY, PHOTOS }

    property int step: SetupView.Step.ADDRESS

    readonly property var _names: [i18n("Address"), i18n("Key"), i18n("Photos")]
    // What was typed, and the address the server answered at.
    property string _address: ""
    property string _server: ""
    // The stored address, as last seen
    property string _known: ""
    // What is shown as chosen: the settings, and over them what was picked here (_choice). Only
    // what was picked is stored with "Done".
    readonly property var _stored: Source.valuesOf(settings)
    property var _choice: ({})
    readonly property var _shown: Object.assign({}, _stored, _choice)
    // Set up before, only the connection is another one: the stored source was somebody's choice.
    property bool isAgain: false
    // The source was picked here. Until then "Recent" is only the preselection.
    property bool _hasPicked: false
    property string _problem: ""
    readonly property bool _isBusy: _flow.asking !== ConnectFlow.Asking.NOTHING
    // Step 3 could not ask for the key's rights, the server is not there.
    property bool _isAway: false
    // The step went back without being asked to.
    property bool _isSentBack: false
    // Until it is asked again
    property int _pause: 0
    // The optional rights the key does not have
    property var _lacking: []

    // When a choice of step 3 is stored: with "Done", or as it is picked, where another "OK" beside
    // it stores the page, e.g. Plasma's window around the wallpaper's settings.
    enum Picks { ON_DONE, AT_ONCE }
    property int picks: SetupView.Picks.ON_DONE

    // See SourceChoice.Limit
    property int limit: SourceChoice.Limit.NAMED

    // What a key already in the wallet for the typed address does. OFFERED where another part
    // shares the wallet, e.g. the wallpaper: a key the widget stored need not be typed again.
    enum WalletKey { IGNORED, OFFERED }
    property int walletKey: SetupView.WalletKey.IGNORED
    // What a widget shows, see ChoiceStore, or null: it can be taken over at the first step.
    property var shared: null
    // The address whose key was found in the wallet, "" for none
    property string _walletServer: ""

    // The settings name this address and its key.
    readonly property bool _isStored: settings.keyRevision > 0
                                      && _link.cleanUrl(settings.serverUrl) === _server
    // The key is in the wallet for this address.
    readonly property bool _isKept: _isStored || _walletServer !== "" && _walletServer === _server
    readonly property bool _canGoOn: {
        if (_isBusy || !page.item) {
            return false;
        }
        if (step !== SetupView.Step.PHOTOS) {
            return page.item.isFilled;
        }
        // Each chosen source has what it needs.
        return Source.unready(_shown, _lacking) === null;
    }

    readonly property ServerLink _link: ServerLink {}

    readonly property ConnectFlow _flow: ConnectFlow {
        link: setup._link
        settings: setup.settings
        onTaking: function(used) {
            setup._server = used;
            // Written by the setup itself, so no news to _takeStored.
            setup._know(used);
            // First of all, so the photos do not show in between.
            setup.settings.setupOpen = true;
        }
    }

    color: Kirigami.Theme.backgroundColor
    radius: Kirigami.Units.cornerRadius

    ErrorTexts {
        id: errorTexts
    }

    // For Qt.callLater: by then “Done” may have taken the setup away.
    readonly property Lifetime _life: Lifetime {}
    readonly property var _askAgainLater: _life.bind(function() { setup._askAgain(); })

    // Text nothing here takes would leave the widget, and on the desktop open its search, which
    // shows it: e.g. a key typed while its field is locked.
    Keys.onPressed: function(event) {
        event.accepted = setup._isText(event);
    }

    // Typed or pasted. The way out and the shortcuts are not.
    function _isText(event) {
        if (event.matches(StandardKey.Paste)) {
            return true;
        }
        const shortcuts = Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier;
        const ways = [Qt.Key_Tab, Qt.Key_Backtab, Qt.Key_Escape];
        return event.text !== "" && !(event.modifiers & shortcuts) && !ways.includes(event.key);
    }

    // Takes back what is on its way: a key not stored yet stays unstored.
    function cancel() {
        _flow.cancel();
    }

    function back() {
        _flow.cancel();
        _problem = "";
        _isAway = false;
        step--;
    }

    function next() {
        if (!_canGoOn) {
            return;
        }
        switch (step) {
        case SetupView.Step.ADDRESS:
            _findServer();
            return;
        case SetupView.Step.KEY:
            _takeKey(page.item.key);
            return;
        default:
            _finish();
        }
    }

    function _findServer() {
        _address = page.item.address.trim();
        _problem = "";
        _flow.findServer(_address, function(err, server) {
            if (err) {
                _problem = errorTexts.refusal(err, _address);
                return;
            }
            if (_wanted && server !== _link.cleanUrl(_wanted.serverUrl)) {
                _wanted = null;
            }
            _server = server;
            _lookInWallet(server);
            step = SetupView.Step.KEY;
        });
    }

    function _lookInWallet(server) {
        if (walletKey !== SetupView.WalletKey.OFFERED || _isStored) {
            return;
        }
        _link.hasKey(server, function(has) {
            _walletServer = has ? server : "";
        });
    }

    // Server, key and photos of the widget in one go. The key is in the wallet, but it may be
    // refused by now, or be gone: then the way leads on from step 2, and step 3 shows the photos
    // of the widget as chosen. Anything else is told here.
    function _takeShared() {
        const choice = shared;
        const server = _link.cleanUrl(choice.serverUrl);
        _problem = "";
        _flow.checkStored(server, function(err) {
            if (err) {
                _address = choice.serverUrl;
                if ([Errors.ErrorKind.KEY, Errors.ErrorKind.NOT_CONNECTED].includes(err.kind)) {
                    _server = server;
                    _wanted = choice;
                    step = SetupView.Step.KEY;
                }
                _problem = errorTexts.setupRefusal(err, _address);
                return;
            }
            _know(server);
            // Open until all is written, so no half of it shows.
            settings.setupOpen = true;
            _write(choice);
            settings.keyRevision++;
            settings.setupOpen = false;
        });
    }

    // What a widget shows, to be chosen here once its server has a key again, or null.
    property var _wanted: null

    function _write(choice) {
        for (const name in choice) {
            settings[name] = choice[name];
        }
    }

    // An empty field keeps the saved key.
    function _takeKey(typed) {
        const key = typed.trim();
        _problem = "";
        if (key === "") {
            _flow.checkStored(_server, _storedTaken);
            return;
        }
        _flow.connectTo(_server, key, _keyTaken);
    }

    // The key of the wallet works; where the settings do not name it yet, they do now.
    function _storedTaken(err, lacking) {
        if (!err && !_isStored) {
            // In the order of a new connection, see onTaking.
            settings.setupOpen = true;
            settings.serverUrl = _server;
            settings.keyRevision++;
        }
        _keyTaken(err, lacking);
    }

    function _keyTaken(err, lacking) {
        if (err) {
            // What is wrong with the address is mended where it can be typed.
            if (err.kind === Errors.ErrorKind.PLAIN_ONLY || err.kind === Errors.ErrorKind.MOVED) {
                _isSentBack = true;
                step = SetupView.Step.ADDRESS;
            }
            _problem = errorTexts.setupRefusal(err, _address);
            return;
        }
        // Stored now: typed without https:// it would pass for another address.
        _address = settings.serverUrl;
        _lacking = lacking;
        if (_wanted) {
            _write(Object.assign({}, _wanted, { serverUrl: settings.serverUrl }));
            _wanted = null;
        }
        // The field and its key go with the step.
        step = SetupView.Step.PHOTOS;
    }

    // The first pick takes the place of the preselection: mostly it has scrolled away by then, and
    // photos nobody asked for would come along.
    function _withoutPreset(changes) {
        if (changes.contentSource === undefined) {
            return changes;
        }
        const isPreset = !isAgain && !_hasPicked && _shown.contentSource === Source.Kind.RECENT;
        _hasPicked = true;
        const others = Source.kinds(changes.contentSource).filter(function(kind) {
            return kind !== Source.Kind.RECENT;
        });
        return isPreset && others.length > 0 ? Object.assign({}, changes, { contentSource: others.join(" ") })
                                             : changes;
    }

    // Chosen in the settings meanwhile: that is newer than what was picked here.
    on_StoredChanged: _choice = ({})

    function _finish() {
        // Writing the first one empties _choice.
        const picked = _choice;
        for (const name in picked) {
            settings[name] = picked[name];
        }
        settings.setupOpen = false;
    }

    // With or without "http://" it is the same server.
    function _isSame(address, otherAddress) {
        return Addresses.shownAddress(_link.cleanUrl(address))
               === Addresses.shownAddress(_link.cleanUrl(otherAddress));
    }

    // The stored address from now on. Albums and people picked here belong to the server before.
    function _know(url) {
        if (!_isSame(url, _known)) {
            _dropPicks();
        }
        _known = url;
    }

    // An address stored meanwhile, e.g. on the settings page, is newer than the one here, unless
    // another one was typed. A question about the old one no longer counts: its answer would
    // write the old address back.
    function _takeStored() {
        const url = _link.cleanUrl(settings.serverUrl);
        // Known already, or none: the last one stays what typed ones are compared with.
        if (url === "" || url === _known) {
            return;
        }
        const before = _known;
        _know(url);
        const typed = step === SetupView.Step.ADDRESS ? page.item.address.trim() : _server;
        if (typed !== "" && !_isSame(typed, before)) {
            return;
        }

        _flow.cancel();
        _address = settings.serverUrl;
        _server = _known;
        _problem = "";
        _isAway = false;
        if (step === SetupView.Step.PHOTOS) {
            _lacking = [];
            _askStored();
        }
    }

    // Albums and people picked here are the old server's; source and themes hold on any.
    function _dropPicks() {
        const kept = Object.assign({}, _choice);
        for (const name of Source.Pick.ALBUM.settings.concat(Source.Pick.PERSON.settings)) {
            delete kept[name];
        }
        _choice = kept;
        if (picks !== SetupView.Picks.AT_ONCE || _known === "") {
            return;
        }
        // Stored as they were picked, so they go from there, too.
        for (const name of Source.Pick.ALBUM.settings.concat(Source.Pick.PERSON.settings)) {
            settings[name] = typeof settings[name] === "string" ? "" : [];
        }
    }

    Connections {
        target: setup.settings
        function onServerUrlChanged() {
            setup._takeStored();
        }
    }

    // Begins at the first open step.
    Component.onCompleted: {
        _address = settings.serverUrl;
        _server = _link.cleanUrl(settings.serverUrl);
        _known = _server;
        if (!_isKept) {
            return;
        }

        step = SetupView.Step.PHOTOS;
        _askStored();
    }

    // For step 3 after a restart: the address is right and there is no field, so while the server
    // is away there is nothing to do but wait and ask again.
    function _askStored() {
        _pause = feed ? feed.firstRetry : 0;
        _problem = "";
        _flow.checkStored(_server, _rightsTold);
    }

    // Asks without showing that it does: the sentence stays until there is an answer.
    function _askQuietly() {
        _isAway = false;
        _flow.checkQuietly(_server, _rightsTold);
    }

    function _rightsTold(err, lacking) {
        _isAway = err !== null && Errors.isOutage(err.kind);
        if (err) {
            _problem = _isAway ? errorTexts.sentence(Errors.ErrorKind.UNREACHABLE)
                               : errorTexts.refusal(err);
            return;
        }
        _problem = "";
        _lacking = lacking;
    }

    // The list has tried again, and no longer says that the server is away.
    function _askAgain() {
        if (_isAway && !Errors.isOutage(feed.error)) {
            _askQuietly();
        }
    }

    // The same pauses as the list's, which grow. The list itself does not ask while it has photos.
    Timer {
        interval: setup._pause
        running: setup._isAway && setup.visible && setup.feed !== null
        onTriggered: {
            setup._pause = Math.min(setup._pause * 2, setup.feed.longestRetry);
            setup._askQuietly();
        }
    }

    // Later: the list sets its error after it says that loading ended.
    Connections {
        target: setup.feed
        function onLoadingChanged() {
            Qt.callLater(setup._askAgainLater);
        }
    }

    // The popup of a panel widget keeps the setup while it is closed.
    onVisibleChanged: {
        if (visible && page.item) {
            page.item.focusFirst();
        }
    }

    FocusReveal {
        id: reveal
        flickable: view
        follow: FocusReveal.Follow.EVERY_FOCUS
        message: page.item ? page.item.problem : ""
        notice: page.item ? page.item.notice : null
        field: page.item ? page.item.input : null
    }

    // A button which locks, or a step which goes, hands the keyboard to the next focus scope:
    // without this one that is outside the setup, and typed text goes with it.
    FocusScope {
        anchors.fill: parent

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Kirigami.Units.largeSpacing
            spacing: Kirigami.Units.smallSpacing

            // 1 Address · 2 Key · 3 Photos
            KanteSteps {
                objectName: "steps"
                Layout.alignment: Qt.AlignHCenter
                Layout.fillWidth: true
                Layout.maximumWidth: implicitWidth
                model: setup._names
                current: setup.step
                // Kante fills in the numbers of each step itself.
                stepText: i18n("Step %1 of %2", "%1", "%2")
                stateNames: ({ done: i18n("done"), current: i18n("current"), upcoming: i18n("upcoming") })
                Accessible.name: i18n("Step %1 of %2", setup.step + 1, setup._names.length)
            }

            Flickable {
                id: view
                objectName: "view"
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                contentWidth: width
                contentHeight: page.height
                boundsBehavior: Flickable.StopAtBounds

                PlasmaComponents3.ScrollBar.vertical: PlasmaComponents3.ScrollBar {
                    id: scrollBar
                }

                Loader {
                    id: page
                    objectName: "page"
                    // The room of the scroll bar is always kept: a width that hangs on the height can flip
                    // for ever, as narrower album tiles are lower.
                    width: view.width - scrollBar.width
                    sourceComponent: [addressStep, keyStep, photosStep][setup.step]
                    onLoaded: {
                        view.contentY = 0;
                        // A key still being typed must not show in the address: Tab leads to it.
                        if (setup._isSentBack) {
                            setup._isSentBack = false;
                            view.forceActiveFocus();
                        } else {
                            item.focusFirst();
                        }
                        // A step can open with a message, e.g. a moved server.
                        reveal.settle();
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true

                KantePlasmaButton {
                    objectName: "back"
                    visible: setup.step !== SetupView.Step.ADDRESS
                    text: i18n("Back")
                    icon.name: mirrored ? "go-next" : "go-previous"
                    onClicked: setup.back()
                }

                // Why "Done" is locked
                PlasmaComponents3.Label {
                    objectName: "waitsFor"
                    Layout.fillWidth: true
                    text: page.item && page.item.waitsFor || ""
                    wrapMode: Text.Wrap
                    horizontalAlignment: Text.AlignRight
                    font: KanteStyle.smallFont
                    Accessible.role: Accessible.AlertMessage
                    Accessible.name: text
                    Accessible.ignored: text === ""
                }

                PlasmaComponents3.BusyIndicator {
                    visible: setup._isBusy
                    running: visible
                    Layout.preferredWidth: Kirigami.Units.iconSizes.medium
                    Layout.preferredHeight: Kirigami.Units.iconSizes.medium
                    Accessible.name: i18n("Checking the connection…")
                }

                KantePlasmaButton {
                    objectName: "next"
                    text: setup.step === SetupView.Step.PHOTOS ? i18n("Done") : i18n("Next")
                    icon.name: setup.step === SetupView.Step.PHOTOS ? "dialog-ok-apply"
                               : mirrored ? "go-previous" : "go-next"
                    enabled: setup._canGoOn
                    onClicked: setup.next()
                }
            }
        }
    }

    Component {
        id: addressStep

        SetupAddressStep {
            text: setup._address
            problem: setup._problem
            isBusy: setup._isBusy
            stepText: i18n("Step %1 of %2", setup.step + 1, setup._names.length)
            sharedHost: setup.shared ? Addresses.shownAddress(setup.shared.serverUrl) : ""
            onAccepted: setup.next()
            onShareRequested: setup._takeShared()
        }
    }

    Component {
        id: keyStep

        SetupKeyStep {
            server: setup._server
            problem: setup._problem
            isBusy: setup._isBusy
            isKept: setup._isKept
            isPlain: setup._link.isPlainAtHome(setup._server)
            stepText: i18n("Step %1 of %2", setup.step + 1, setup._names.length)
            onAccepted: setup.next()
        }
    }

    Component {
        id: photosStep

        SetupPhotosStep {
            link: setup._link
            serverUrl: setup.settings.serverUrl
            revision: setup.settings.keyRevision
            choice: setup._shown
            lacking: setup._lacking
            limit: setup.limit
            problem: setup._problem
            stepText: i18n("Step %1 of %2", setup.step + 1, setup._names.length)
            onFocused: function(tile) {
                reveal.show(tile);
            }
            onPicked: function(picked) {
                const changes = setup._withoutPreset(picked);
                setup._choice = Object.assign({}, setup._choice, changes);
                if (setup.picks === SetupView.Picks.AT_ONCE) {
                    for (const name in changes) {
                        setup.settings[name] = changes[name];
                    }
                }
            }
        }
    }
}
