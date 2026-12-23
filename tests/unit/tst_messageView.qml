import QtQuick
import QtQuick.Templates as T
import QtTest
import "../../contents/ui"
import "../../contents/ui/ErrorKinds.js" as Errors

TestCase {
    id: test
    name: "MessageView"
    when: windowShown
    width: 480
    height: 320
    visible: true

    function i18n(text) {
        return text;
    }

    Component { id: views; MessageView { width: test.width; height: test.height } }
    SignalSpy { id: settings; signalName: "settingsRequested" }
    SignalSpy { id: retries; signalName: "retryRequested" }

    function show(changes) {
        const view = createTemporaryObject(views, test, changes);
        settings.target = view;
        retries.target = view;
        settings.clear();
        retries.clear();
        return view;
    }

    // The first item below item that accepts() takes.
    function find(item, accepts) {
        if (accepts(item)) {
            return item;
        }
        for (const child of item.children) {
            const found = find(child, accepts);
            if (found) {
                return found;
            }
        }
        return null;
    }

    function label(view, text) {
        return find(view, function(i) { return i.text === text; });
    }

    function icon(view, name) {
        return find(view, function(i) { return i.source === name; });
    }

    function test_eachProblem_data() {
        return [
            { kind: Errors.ErrorKind.UNREACHABLE, title: "No connection", icon: "network-disconnect",
              sentence: "The photo server does not answer. The photos come back by themselves.", opens: false },
            { kind: Errors.ErrorKind.KEY, title: "Access refused", icon: "dialog-password",
              sentence: "Please connect again in the settings.", opens: true },
            { kind: Errors.ErrorKind.PERMISSION, title: "Not allowed", icon: "object-locked",
              sentence: "The settings list what the API key must be allowed to do.", opens: true },
            { kind: Errors.ErrorKind.GONE, title: "Selection is gone", icon: "dialog-warning",
              sentence: "Please choose something else in the settings.", opens: true },
            { kind: Errors.ErrorKind.SERVER, title: "Server problem", icon: "network-server-database",
              sentence: "The widget tries again by itself.", opens: false },
            { kind: Errors.ErrorKind.NOT_CONNECTED, title: "Not connected yet", icon: "network-connect",
              sentence: "Connect to your photo server in the settings to see your photos here.", opens: true },
            { kind: Errors.ErrorKind.NO_ALBUM, title: "No album chosen", icon: "folder-pictures",
              sentence: "Please choose an album in the settings.", opens: true },
            { kind: Errors.ErrorKind.NO_PERSON, title: "No person chosen", icon: "user-identity",
              sentence: "Please choose a person in the settings.", opens: true },
            { kind: Errors.ErrorKind.EMPTY, title: "No photos yet", icon: "image-x-generic",
              sentence: "New photos appear here by themselves.", opens: false },
            { kind: Errors.ErrorKind.LOCKED, title: "Wallet locked", icon: "wallet-closed",
              sentence: "Please unlock the KDE wallet and try again.", opens: false }
        ].map(function(row) { row.tag = row.kind; return row; });
    }

    function test_eachProblem(data) {
        const view = show({ problem: data.kind });
        verify(label(view, data.title).visible);
        verify(label(view, data.sentence).visible);
        verify(icon(view, data.icon).visible);

        const button = label(view, data.opens ? "Open settings" : "Try again");
        verify(button.visible);
        verify(!button.activeFocus);
        mouseClick(button);
        compare(settings.count, data.opens ? 1 : 0);
        compare(retries.count, data.opens ? 0 : 1);
    }

    function test_allHidden() {
        const view = show({ problem: Errors.ErrorKind.ALL_HIDDEN });
        verify(label(view, "All photos hidden"));
        // Says what to do, for where the button is only its icon.
        verify(label(view, "You hid every photo here. The button shows them again."));
        verify(icon(view, "view-hidden"));
        verify(!label(view, "Try again"));

        mouseClick(label(view, "Show hidden photos again"));
        compare(retries.count, 0);
        compare(settings.count, 0);
    }

    function test_noProblemShowsNothing() {
        const view = show({});
        verify(!label(view, "Try again").visible);
        verify(!find(view, function(i) { return i.color === view.noteBackground; }).visible);
    }

    function test_keys_data() {
        return [{ tag: "space", key: Qt.Key_Space }, { tag: "return", key: Qt.Key_Return }];
    }

    function test_keys(data) {
        const view = show({ problem: Errors.ErrorKind.SERVER });
        label(view, "Try again").forceActiveFocus(Qt.TabFocusReason);
        keyClick(data.key);
        compare(retries.count, 1);
    }

    function test_smallSizes_data() {
        return [
            { tag: "large", w: 480, h: 320, icon: true, sentence: true },
            { tag: "no icon", w: 240, h: 130, icon: false, sentence: true },
            { tag: "heading and button", w: 150, h: 70, icon: false, sentence: false }
        ];
    }

    function test_smallSizes(data) {
        const view = show({ problem: Errors.ErrorKind.UNREACHABLE, width: data.w, height: data.h });
        compare(icon(view, "network-disconnect").visible, data.icon);
        compare(label(view, "The photo server does not answer. The photos come back by themselves.").visible, data.sentence);
        const textOnly = data.w < view.narrowWidth;
        compare(label(view, "Try again").display === T.AbstractButton.TextOnly, textOnly);

        for (const item of [label(view, "No connection"), label(view, "Try again")]) {
            verify(item.visible);
            const top = item.mapToItem(view, 0, 0);
            verify(top.x >= 0 && top.y >= 0);
            verify(top.x + item.width <= data.w && top.y + item.height <= data.h);
        }
    }

    function test_noteWithPhotos_data() {
        return [
            { tag: "unreachable", kind: Errors.ErrorKind.UNREACHABLE, title: "No connection",
              icon: "network-disconnect" },
            { tag: "server", kind: Errors.ErrorKind.SERVER, title: "Server problem",
              icon: "network-server-database" }
        ];
    }

    function test_noteWithPhotos(data) {
        const view = show({ hasPhoto: true });
        // The heading has the same words: look in the corner.
        const corner = find(view, function(i) { return i.color === view.noteBackground; });
        verify(!corner.visible);

        view.problem = data.kind;
        verify(corner.visible);
        verify(label(corner, data.title).visible);
        verify(icon(corner, data.icon).visible);
        verify(!label(view, "Try again").visible);
        compare(corner.x + corner.width, view.width - 4);
        compare(corner.y + corner.height, view.height - 4);

        // Nothing sticks out of the smallest widget.
        view.width = 150;
        tryVerify(function() { return corner.x >= 0; });

        view.problem = Errors.ErrorKind.NONE;
        verify(!corner.visible);
    }

    function test_settingsProblemCoversPhoto() {
        const view = show({ hasPhoto: true, problem: Errors.ErrorKind.KEY });
        verify(label(view, "Access refused").visible);
        verify(label(view, "Open settings").visible);
        verify(!find(view, function(i) { return i.color === view.noteBackground; }).visible);
    }

    // Without a photo the message stays while the next try is on its way.
    function test_messageStaysWhileLoading() {
        const view = show({ loading: true, problem: Errors.ErrorKind.UNREACHABLE });
        verify(label(view, "Try again").visible);
        verify(findChild(view, "busy").visible);

        view.hasPhoto = true;
        verify(!label(view, "Try again").visible);
        verify(!findChild(view, "busy").visible);
    }
}
