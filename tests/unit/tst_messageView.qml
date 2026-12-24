import QtQuick
import QtQuick.Templates as T
import QtTest
import org.kde.kirigami as Kirigami
import "../../contents/ui"
import "../../contents/ui/KantePlasma"
import "../../contents/ui/ErrorKinds.js" as Errors

TestCase {
    id: test
    name: "MessageView"
    when: windowShown
    width: 480
    height: 320
    visible: true

    function i18n(text) {
        const args = Array.from(arguments).slice(1);
        return (text).replace(/%(\d)/g, function(all, n) { return args[n - 1]; });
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

    // The button is Kante's, and the note in the corner looks like the other notes on the photo:
    // Kante's floating card with the theme's text.
    function test_kanteParts() {
        const view = show({ hasPhoto: true, problem: Errors.ErrorKind.UNREACHABLE });
        verify(findChild(view, "button") instanceof KantePlasmaButton);
        const corner = findChild(view, "cornerNote");
        verify(find(corner, function(i) { return String(i).startsWith("KanteFloatingCard"); }));
        compare(findChild(view, "noteText").color, Kirigami.Theme.textColor);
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
            { kind: Errors.ErrorKind.NO_THEME, title: "No theme chosen", icon: "edit-find",
              sentence: "Please choose a theme in the settings.", opens: true },
            { kind: Errors.ErrorKind.NO_SEARCH, title: "Themes not possible", icon: "edit-find",
              sentence: "Your photo server cannot search inside pictures. Please choose another source in the settings.",
              opens: true },
            { kind: Errors.ErrorKind.NO_MATCH, title: "Nothing found", icon: "edit-find",
              sentence: "No photos for your themes yet. New photos appear here by themselves.", opens: false },
            { kind: Errors.ErrorKind.OUT_OF_PERIOD, title: "Nothing from this time", icon: "view-calendar",
              sentence: "No photos from this time. Please change the period in the settings, under “More”.",
              opens: true },
            { kind: Errors.ErrorKind.SEARCH_AWAY, title: "Image search not answering", icon: "edit-find",
              sentence: "The picture search of your photo server does not answer right now. The widget keeps trying; or choose another source in the settings.",
              opens: false },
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

    // The own word is shown as typed, never read as markup.
    function test_wordAsTyped() {
        const view = show({ problem: Errors.ErrorKind.NO_MATCH, word: "a<br>b" });
        const sentence = find(view, function(i) { return i.objectName === "sentence"; });
        compare(sentence.textFormat, Text.PlainText);
        verify(sentence.text.includes("a<br>b"), sentence.text);
        // The tooltip has no format of its own: nothing there may look like a tag.
        const tip = find(view, function(i) { return i.objectName === "button"; });
        verify(!tooltip(tip).text.includes("<br"), tooltip(tip).text);
    }

    function tooltip(button) {
        return findChild(button, "buttonTip");
    }

    // A new key took the kept photos: that says nothing about the picture search.
    function test_newKeySearchAway() {
        const view = show({ problem: Errors.ErrorKind.SEARCH_AWAY, lostToNewKey: true });
        const sentence = find(view, function(i) { return i.objectName === "sentence"; });
        verify(sentence.text.startsWith("The picture search"), sentence.text);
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
        verify(!findChild(view, "cornerNote").visible);
    }

    function test_keys_data() {
        return [{ tag: "space", key: Qt.Key_Space }, { tag: "return", key: Qt.Key_Return }];
    }

    function test_keys(data) {
        const view = show({ problem: Errors.ErrorKind.SERVER });
        label(view, "Try again").forceActiveFocus(Qt.TabFocusReason);
        keyClick(data.key);
        // Kante presses an own button with a short animation.
        tryCompare(retries, "count", 1);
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
        const corner = findChild(view, "cornerNote");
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
        verify(!findChild(view, "cornerNote").visible);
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
