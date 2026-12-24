import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components 3.0 as PlasmaComponents3

import "Kante"
import "KantePlasma"
import "Choice.js" as Choice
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
    // What is shown as chosen: the settings, and over them what was picked here (_choice). Only
    // what was picked is stored with "Done".
    readonly property var _stored: ({
        contentSource: settings.contentSource,
        albumId: settings.albumId,
        albumName: settings.albumName,
        personId: settings.personId,
        personName: settings.personName
    })
    property var _choice: ({})
    readonly property var _shown: Object.assign({}, _stored, _choice)
    property string _problem: ""
    property bool _isBusy: false
    // Step 3 could not ask for the key's rights, the server is not there.
    property bool _isAway: false
    // The step went back without being asked to.
    property bool _isSentBack: false
    // How long the layout has to rest before a new message is scrolled to, in ms
    readonly property int _settleTime: 50
    // Until it is asked again
    property int _pause: 0
    // The optional rights the key does not have
    property var _lacking: []
    // Counts the questions; the answer to an earlier one is dropped.
    property int _turn: 0

    // The key is in the wallet for this address.
    readonly property bool _isKept: settings.keyRevision > 0 && _link.cleanUrl(settings.serverUrl) === _server
    readonly property var _source: Source.row(_shown.contentSource)
    readonly property bool _lacksRight: _lacking.includes(_source.right)
    readonly property bool _hasChosen: _source.setting === Source.Setting.NONE
                                       || Choice.ids(_shown[_source.setting] || "").length > 0
    readonly property bool _canGoOn: {
        if (_isBusy || !page.item) {
            return false;
        }
        return step === SetupView.Step.PHOTOS ? !_lacksRight && _hasChosen : page.item.isFilled;
    }

    readonly property ServerLink _link: ServerLink {}

    color: Kirigami.Theme.backgroundColor
    radius: Kirigami.Units.cornerRadius

    ErrorTexts {
        id: errorTexts
    }

    // For Qt.callLater: by then “Done” may have taken the setup away.
    readonly property Lifetime _life: Lifetime {}
    readonly property var _askAgainLater: _life.bind(function() { setup._askAgain(); })
    readonly property var _revealLater: _life.bind(function() { setup._reveal(); })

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

    function back() {
        _link.cancel();
        _turn++;
        _isBusy = false;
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

    // Marks a question as on its way. done(error, result, more) is only called for the latest one.
    function _ask(done) {
        const turn = ++_turn;
        _isBusy = true;
        _problem = "";
        return function(err, result, more) {
            if (turn !== _turn) {
                return;
            }
            _isBusy = false;
            done(err, result, more);
        };
    }

    function _findServer() {
        _address = page.item.address.trim();
        _link.findServer(_address, _ask(function(err, server) {
            if (err) {
                _problem = errorTexts.refusal(err, _address);
                return;
            }
            _server = server;
            step = SetupView.Step.KEY;
        }));
    }

    // An empty field keeps the saved key.
    function _takeKey(typed) {
        const key = typed.trim();
        if (key === "") {
            _link.checkStored(_server, _ask(_keyTaken));
            return;
        }
        _link.connectTo(_server, key, _ask(function(err, lacking, used) {
            if (!err) {
                _server = used;
                // First of all, so the photos do not show in between.
                settings.setupOpen = true;
                settings.serverUrl = _server;
                settings.keyRevision++;
            }
            _keyTaken(err, lacking);
        }));
    }

    function _keyTaken(err, lacking) {
        if (err) {
            // What is wrong with the address is mended where it can be typed.
            if (err.kind === Errors.ErrorKind.PLAIN_ONLY || err.kind === Errors.ErrorKind.MOVED) {
                _isSentBack = true;
                step = SetupView.Step.ADDRESS;
            }
            _problem = err.kind === Errors.ErrorKind.NOT_STORED
                ? i18n("The key could not be saved. Please unlock the KDE wallet and press “Next” again.")
                : errorTexts.refusal(err);
            return;
        }
        _lacking = lacking;
        // The field and its key go with the step.
        step = SetupView.Step.PHOTOS;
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

    // Begins at the first open step.
    Component.onCompleted: {
        _address = settings.serverUrl;
        _server = _link.cleanUrl(settings.serverUrl);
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
        _link.checkStored(_server, _ask(_rightsTold));
    }

    // Asks without showing that it does: the sentence stays until there is an answer.
    function _askQuietly() {
        const turn = _turn;
        _isAway = false;
        _link.checkStored(_server, function(err, lacking) {
            if (turn === _turn) {
                _rightsTold(err, lacking);
            }
        });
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

    // The focused item, if it is part of the step
    function _focused() {
        const item = Window.activeFocusItem;
        for (let up = item; up; up = up.parent) {
            if (up === view.contentItem) {
                return item;
            }
        }
        return null;
    }

    function _top(item) {
        return item.mapToItem(view.contentItem, 0, 0).y;
    }

    // As little as needed; of what is higher than the view, the top shows.
    function _scrollTo(top, bottom) {
        view.contentY = Math.max(0, Math.min(top, Math.max(view.contentY, bottom - view.height)));
    }

    // What has the focus is scrolled into view.
    function _reveal() {
        // Before the first layout there is nothing to scroll by; it would push the step's
        // first words out of view.
        const item = view.height > 0 ? _focused() : null;
        if (!item) {
            return;
        }

        // The field a message is about: the message must not leave the view.
        if (page.item && item === page.item.input && page.item.problem !== "") {
            _showProblem();
            return;
        }
        _scrollTo(_top(item), _top(item) + item.height);
    }

    // The message, and with it what has the focus, if both fit.
    function _showProblem() {
        if (view.height <= 0 || !page.item || page.item.problem === "") {
            return;
        }

        const top = _top(page.item.notice);
        let bottom = top + page.item.notice.height;
        const item = _focused();
        if (item && _top(item) + item.height - top <= view.height) {
            bottom = Math.max(bottom, _top(item) + item.height);
        }
        _scrollTo(top, bottom);
    }

    // A timer goes with the step; a queued call would outlive a setup that closes.
    Timer {
        id: resized
        interval: 0
        onTriggered: setup._reveal()
    }

    // A new message has its place only after the layout: wait until the step rests.
    Timer {
        id: settle
        interval: setup._settleTime
        onTriggered: setup._showProblem()
    }

    Connections {
        target: page.item
        function onProblemChanged() {
            settle.restart();
        }
    }

    Connections {
        target: setup.Window.window
        function onActiveFocusItemChanged() {
            Qt.callLater(setup._revealLater);
        }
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
                // The layout moved while a new message waits.
                onContentHeightChanged: {
                    if (settle.running) {
                        settle.restart();
                    }
                }
                boundsBehavior: Flickable.StopAtBounds
                // The first layout, or a resized window
                onHeightChanged: resized.restart()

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
                        settle.restart();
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

                Item {
                    Layout.fillWidth: true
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
            onAccepted: setup.next()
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
            problem: setup._problem
            stepText: i18n("Step %1 of %2", setup.step + 1, setup._names.length)
            onPicked: function(changes) {
                setup._choice = Object.assign({}, setup._choice, changes);
            }
        }
    }
}
