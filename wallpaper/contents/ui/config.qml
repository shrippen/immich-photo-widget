import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

import "Kante"
import "Addresses.js" as Addresses
import "ErrorKinds.js" as Errors
import "PhotoSource.js" as Source

/**
 * The settings of the wallpaper, inside Plasma's "Configure Desktop" window. Plasma hands over one
 * cfg_ property per setting and writes them back with "OK" or "Apply". Not hiddenPhotos: the
 * wallpaper writes it while this is open, and "Apply" would undo that.
 *
 *   not connected ─► SetupView, the three steps of the widget
 *   connected     ─► ConnectionCard, SourceChoice, pace, period, date and place
 */
QQC2.ScrollView {
    id: page

    // Plasma sets these.
    property var configDialog
    property var wallpaperConfiguration
    property var parentLayout

    property string cfg_serverUrl
    property int    cfg_keyRevision
    property bool   cfg_setupOpen
    property string cfg_viewMode
    property int    cfg_slideshowInterval
    property int    cfg_refreshInterval
    property int    cfg_photoCount
    property string cfg_contentSource
    property string cfg_albumId
    property var    cfg_albumName: []
    property string cfg_personId
    property var    cfg_personName: []
    property string cfg_themes
    property string cfg_themeWord
    property string cfg_period
    property bool   cfg_inSeason
    property bool   cfg_shufflePhotos
    property bool   cfg_useAllPhotos
    property bool   cfg_showDateAndPlace
    property int    cfg_dailyResetHour
    property bool   cfg_pauseOnBattery

    property string cfg_serverUrlDefault
    property int    cfg_keyRevisionDefault
    property bool   cfg_setupOpenDefault
    property string cfg_viewModeDefault
    property int    cfg_slideshowIntervalDefault
    property int    cfg_refreshIntervalDefault
    property int    cfg_photoCountDefault
    property string cfg_contentSourceDefault
    property string cfg_albumIdDefault
    property var    cfg_albumNameDefault
    property string cfg_personIdDefault
    property var    cfg_personNameDefault
    property string cfg_themesDefault
    property string cfg_themeWordDefault
    property string cfg_periodDefault
    property bool   cfg_inSeasonDefault
    property bool   cfg_shufflePhotosDefault
    property bool   cfg_useAllPhotosDefault
    property bool   cfg_showDateAndPlaceDefault
    property int    cfg_dailyResetHourDefault
    property bool   cfg_pauseOnBatteryDefault

    readonly property bool _isSettingUp: cfg_serverUrl === "" || cfg_keyRevision <= 0 || cfg_setupOpen
    // "Change" was pressed: the setup starts at the address, and there is a way back.
    property bool _isChanging: false
    // Connected just now: it counts once "OK" is pressed.
    property bool _isFresh: false
    property bool _isShown: false

    // What the server said about the stored connection, see ConnectionCard.Check
    property int _check: ConnectionCard.Check.CHECKING
    property string _refusal: ""
    property var _lacking: []

    // Plasma writes the settings one by one, so the question waits until both are there.
    on_IsSettingUpChanged: {
        _isFresh = _isShown && !_isSettingUp;
        _askLater();
    }
    Component.onCompleted: {
        _isShown = true;
        _askLater();
    }

    readonly property Lifetime _life: Lifetime {}
    readonly property var _asking: _life.bind(function() { page._ask(); })

    function _askLater() {
        Qt.callLater(_asking);
    }

    // Asks the server with the stored key. Writes no setting.
    function _ask() {
        _refusal = "";
        _lacking = [];
        _check = ConnectionCard.Check.CHECKING;
        if (_isSettingUp) {
            return;
        }
        _isChanging = false;
        const server = cfg_serverUrl;
        serverLink.checkStored(server, function(err, lacking) {
            if (server !== page.cfg_serverUrl) {
                return;
            }
            if (!err) {
                page._lacking = lacking;
                page._check = ConnectionCard.Check.CONNECTED;
                return;
            }
            page._showError(err);
        });
    }

    // Refused: only other input helps. Anything else may pass.
    function _showError(err) {
        if (err.kind === Errors.ErrorKind.LOCKED) {
            _check = ConnectionCard.Check.LOCKED;
            return;
        }
        if (errorTexts.needsSettings(err.kind)) {
            _refusal = errorTexts.refusal(err);
            _check = ConnectionCard.Check.REFUSED;
            return;
        }
        _check = ConnectionCard.Check.AWAY;
    }

    function _change() {
        _isChanging = true;
        cfg_setupOpen = true;
    }

    // Enter stays here: the window would take it for “OK”.
    Keys.onReturnPressed: function(event) {
        event.accepted = true;
    }
    Keys.onEnterPressed: function(event) {
        event.accepted = true;
    }

    // Little: Plasma 6.3 would make the page as high as it asks and scroll nothing. It gets the
    // room of the window and scrolls by itself.
    implicitHeight: Kirigami.Units.gridUnit * 20
    contentWidth: availableWidth

    ColumnLayout {
        id: column
        width: page.availableWidth
        spacing: Kirigami.Units.largeSpacing

        // Hidden: it only watches, and must not take room in the column.
        FocusReveal {
            visible: false
            flickable: page.contentItem
        }

        ServerLink {
            id: serverLink
        }

        ErrorTexts {
            id: errorTexts
        }

        // The settings under the names the setup knows them by.
        QtObject {
            id: chosen
            property alias serverUrl: page.cfg_serverUrl
            property alias keyRevision: page.cfg_keyRevision
            property alias setupOpen: page.cfg_setupOpen
            property alias contentSource: page.cfg_contentSource
            property alias albumId: page.cfg_albumId
            property alias albumName: page.cfg_albumName
            property alias personId: page.cfg_personId
            property alias personName: page.cfg_personName
            property alias themes: page.cfg_themes
            property alias themeWord: page.cfg_themeWord
        }

        // ---- Not connected yet, or changing the connection ----

        Loader {
            objectName: "setupLoader"
            Layout.fillWidth: true
            // So its buttons show in Plasma's window at its first size.
            Layout.preferredHeight: Kirigami.Units.gridUnit * 20
            visible: page._isSettingUp
            active: page._isSettingUp
            sourceComponent: SetupView {
                settings: chosen
                walletKey: SetupView.WalletKey.OFFERED
            }
            // Somebody who wants to change the connection means the address.
            onLoaded: {
                if (page._isChanging) {
                    item.step = SetupView.Step.ADDRESS;
                }
            }
        }

        KanteButton {
            objectName: "cancelChange"
            visible: page._isSettingUp && page._isChanging
            text: i18n("Cancel")
            icon.name: "dialog-cancel"
            onClicked: page.cfg_setupOpen = false
        }

        // ---- Connected ----

        ColumnLayout {
            objectName: "choices"
            Layout.fillWidth: true
            // Plasma's window puts the page right against its edges.
            Layout.leftMargin: Kirigami.Units.largeSpacing
            Layout.rightMargin: Kirigami.Units.largeSpacing
            visible: !page._isSettingUp
                ConnectionCard {
                objectName: "card"
                Layout.fillWidth: true
                visible: page._check !== ConnectionCard.Check.REFUSED
                check: page._check
                host: Addresses.shownAddress(page.cfg_serverUrl)
                onChangeRequested: page._change()
                onRetryRequested: page._ask()
            }

            KanteCallout {
                Layout.fillWidth: true
                visible: page._refusal !== ""
                kind: KanteCallout.Kind.Danger
                text: page._refusal
                Accessible.role: Accessible.AlertMessage
                Accessible.name: text

                KanteButton {
                    text: i18n("Change")
                    icon.name: "document-edit"
                    onClicked: page._change()
                }
            }

            KanteCallout {
                objectName: "pressOk"
                Layout.fillWidth: true
                visible: page._isFresh && page._check === ConnectionCard.Check.CONNECTED
                kind: KanteCallout.Kind.Ok
                text: i18n("Connected. Press “OK” to see your photos.")
                Accessible.role: Accessible.AlertMessage
                Accessible.name: text
            }

            KanteSectionLabel {
                Layout.fillWidth: true
                text: i18n("What should be shown?")
                wrapMode: Text.Wrap
            }

            Loader {
                Layout.fillWidth: true
                active: !page._isSettingUp
                sourceComponent: SourceChoice {
                    link: serverLink
                    serverUrl: page.cfg_serverUrl
                    revision: page.cfg_keyRevision
                    values: Source.valuesOf(page, "cfg_")
                    lacking: page._lacking
                    onPicked: function(changes) {
                        for (const name in changes) {
                            page["cfg_" + name] = changes[name];
                        }
                    }
                }
            }

            PaceSlider {
                Layout.fillWidth: true
                viewMode: page.cfg_viewMode
                seconds: page.cfg_slideshowInterval
                onChosen: function(viewMode, seconds) {
                    page.cfg_viewMode = viewMode;
                    page.cfg_slideshowInterval = seconds;
                }
            }

            PeriodRows {
                period: page.cfg_period
                inSeason: page.cfg_inSeason
                contentSource: page.cfg_contentSource
                onPeriodChosen: function(period) {
                    page.cfg_period = period;
                }
                onSeasonToggled: function(inSeason) {
                    page.cfg_inSeason = inSeason;
                }
            }

            SwitchRow {
                title: i18n("Date and place")
                switchName: "showDateAndPlace"
                checked: page.cfg_showDateAndPlace
                onToggled: page.cfg_showDateAndPlace = checked
            }
        }
    }
}
