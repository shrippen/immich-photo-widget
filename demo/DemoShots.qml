import QtQuick
import QtQuick.Window
import org.kde.kirigami as Kirigami

import "Kante"
import "DemoPlan.js" as Plan

/**
 * Takes the screenshots of demo/shots.json: builds each scene in a window of its own, waits for its
 * photos and saves it as a picture. Says DEMO_SHOTS_DONE in the log and quits.
 *
 * Internal: demo/shots.sh puts this file into its copy of the widget; no package has it.
 *
 *   shot ─► scene (widgets on a wallpaper, the photos as the wallpaper, large view, setup or settings page) ─► settled ─► PNG
 */
Window {
    id: studio

    property int _at: 0
    readonly property var _shot: Plan.plan.shots[_at]
    property int _waited: 0
    readonly property int _tick: 250
    readonly property int _patience: 15000
    // Pictures fade in and small ones load after the photo is there.
    readonly property int _settleTime: 3000
    // Longer than any shot takes, also on a busy computer.
    readonly property int _barTime: 600000

    visible: true
    width: _shot.size[0]
    height: _shot.size[1]
    color: Kirigami.Theme.backgroundColor

    // As Plasmoid.configuration, one for each widget of a scene.
    component Settings: QtObject {
        property string serverUrl: Plan.plan.server
        property int keyRevision: 1
        property bool setupOpen: false
        property string viewMode: "slideshow"
        property int slideshowInterval: 600
        property int refreshInterval: 86400
        property int photoCount: 30
        property string contentSource: "recent"
        property string albumId: ""
        property var albumName: []
        property string personId: ""
        property var personName: []
        property string themes: ""
        property string themeWord: ""
        property string period: "all"
        property bool inSeason: false
        property bool pauseOnBattery: false
        // Asked for by the wallpaper, as Plasma's map of settings has it.
        signal valueChanged(string key, var value)
        property bool shufflePhotos: false
        property bool useAllPhotos: false
        property var hiddenPhotos: []
        property string frameStyle: "rounded"
        property bool showDateAndPlace: true
        property bool showPeople: true
        property double widgetOpacity: 1.0
        property int dailyResetHour: 0
    }

    // One widget as main.qml builds it, with a photo of its own.
    component DemoWidget: Item {
        id: demo

        required property var modelData
        readonly property bool isReady: stage.view !== null && stage.view.shownId === modelData.photo
        property alias feed: state.feed
        property alias widgetState: state
        property alias actions: actions

        x: modelData.x || 0
        y: modelData.y || 0
        width: modelData.width || studio.width
        height: modelData.height || studio.height

        Settings {
            id: settings
            frameStyle: demo.modelData.frame || "rounded"
        }

        WidgetState {
            id: state
            settings: settings
        }

        PhotoActions {
            id: actions
            feed: state.feed
            settings: settings
            view: stage.view
        }

        PhotoWidget {
            anchors.fill: parent
            widgetState: state
            actions: actions
            stage: PhotoStage {
                id: stage
                feed: state.feed
                settings: settings
                widgetId: "demo"
            }
        }

        // Goes to the wanted photo as soon as the list is there.
        Timer {
            interval: studio._tick
            repeat: true
            running: !demo.isReady
            onTriggered: {
                if (state.feed.photos.length > 0 && stage.view) {
                    stage.view.showPhoto(demo.modelData.photo);
                }
            }
        }
    }

    Item {
        id: scene
        anchors.fill: parent

        Rectangle {
            anchors.fill: parent
            color: Kirigami.Theme.backgroundColor
        }

        Image {
            anchors.fill: parent
            visible: !!studio._shot.widgets
            source: Plan.plan.wallpaper
            fillMode: Image.PreserveAspectCrop
        }

        Loader {
            id: ground
            anchors.fill: parent
            active: !!studio._shot.ground
            sourceComponent: WallpaperPhotos {
                readonly property bool isReady: actions.photoId === studio._shot.ground
                settings: Settings { showDateAndPlace: false }
                widgetId: "ground"

                Timer {
                    interval: studio._tick
                    repeat: true
                    running: !parent.isReady
                    onTriggered: {
                        if (parent.hasPhoto) {
                            parent.actions.show(studio._shot.ground);
                        }
                    }
                }
            }
        }

        Repeater {
            id: widgets
            model: studio._shot.widgets || []
            DemoWidget {}
        }

        // The large view shows what a widget shows; that one lies unseen behind it.
        Loader {
            id: large
            anchors.fill: parent
            active: !!studio._shot.large
            sourceComponent: Item {
                readonly property bool isReady: hidden.isReady

                DemoWidget {
                    id: hidden
                    modelData: ({ photo: studio._shot.large })
                }

                Rectangle {
                    anchors.fill: parent
                    color: KanteStyle.stageColor
                }

                LargePhoto {
                    anchors.fill: parent
                    actions: hidden.actions
                    feed: hidden.feed
                    widgetState: hidden.widgetState
                    idleTime: studio._patience * 2
                }
            }
        }

        Loader {
            anchors.fill: parent
            anchors.margins: Kirigami.Units.largeSpacing * 2
            active: !!studio._shot.setup
            sourceComponent: SetupView {
                settings: Settings { serverUrl: ""; keyRevision: 0 }
                Component.onCompleted: {
                    // Shown in the drawing of Immich's page.
                    _server = "https://immich.example.com";
                    step = SetupView.Step[studio._shot.setup];
                }
            }
        }

        Loader {
            id: page
            anchors.fill: parent
            anchors.margins: Kirigami.Units.largeSpacing * 2
        }
    }

    function _start() {
        _waited = 0;
        if (_shot.page) {
            const values = { cfg_serverUrl: Plan.plan.server, cfg_keyRevision: 1 };
            page.setSource(_shot.page + ".qml", Object.assign(values, _shot.values));
        } else {
            page.setSource("");
        }
        waiting.restart();
    }

    function _isReady() {
        for (let i = 0; i < widgets.count; i++) {
            if (!widgets.itemAt(i) || !widgets.itemAt(i).isReady) {
                return false;
            }
        }
        return (!large.active || large.item.isReady) && (!ground.active || ground.item.isReady);
    }

    function _named(item, name) {
        if (item.objectName === name) {
            return item;
        }
        return Array.from(item.children).reduce((found, child) => found || _named(child, name), null);
    }

    // The bars of the widgets that are to show theirs
    function _bars() {
        return (_shot.widgets || []).map((widget, i) => widget.bar ? _named(widgets.itemAt(i), "barCard").parent : null)
            .filter(bar => bar !== null);
    }

    function _save() {
        scene.grabToImage(function(result) {
            console.warn("DEMO_SHOT", _shot.name, result.saveToFile(Plan.plan.folder + "/" + _shot.name + ".png"));
            if (_at === Plan.plan.shots.length - 1) {
                console.warn("DEMO_SHOTS_DONE");
                Qt.quit();
                return;
            }
            _at++;
            _start();
        }, Qt.size(scene.width * Plan.plan.scale, scene.height * Plan.plan.scale));
    }

    Timer {
        id: waiting
        interval: studio._tick
        repeat: true
        onTriggered: {
            studio._waited += interval;
            if (studio._isReady()) {
                stop();
                // The bar comes only while the mouse points at the widget.
                studio._bars().forEach(function(bar) {
                    bar.revealTime = studio._barTime;
                    bar.reveal();
                });
                settling.restart();
            } else if (studio._waited > studio._patience) {
                stop();
                console.warn("DEMO_SHOT_FAILED", studio._shot.name);
                Qt.quit();
            }
        }
    }

    Timer {
        id: settling
        interval: studio._settleTime
        onTriggered: {
            // On a busy computer the bar fades in late.
            if (studio._bars().some(bar => bar.opacity < 1)) {
                restart();
                return;
            }
            studio._save();
        }
    }

    Component.onCompleted: _start()
}
