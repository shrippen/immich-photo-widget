import QtQuick
import QtQuick.Controls as QQC2
import QtTest
import org.kde.plasma.workspace.dbus as DBus

TestCase {
    id: test
    name: "ConfigGeneral"
    when: windowShown
    width: 400
    height: 800
    visible: true

    readonly property string server: "http://127.0.0.1:18283/v4"

    SignalSpy { id: urlChanges; signalName: "cfg_serverUrlChanged" }

    function init() {
        DBus.SessionBus.reset();
    }

    function i18n(text, value) {
        return text.replace("%1", value);
    }

    // The page as shipped, without the row labels: only Kirigami itself can attach those.
    function openPage() {
        const request = new XMLHttpRequest();
        request.open("GET", "http://127.0.0.1:18283/v4/api/source?file=configGeneral.qml");
        request.send();
        tryCompare(request, "readyState", XMLHttpRequest.DONE);

        const code = request.responseText.replace(/Kirigami\.FormData\.\w+:[^\n}]*/g, "");
        const page = createTemporaryQmlObject(code, test,
                                              String(Qt.resolvedUrl("../../contents/ui/page.qml")));
        page.width = width;
        page.height = height;
        urlChanges.target = page;
        urlChanges.clear();
        return page;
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

    function urlField(page) {
        return find(page, function(i) { return i instanceof QQC2.TextField && i.echoMode !== TextInput.Password; });
    }

    // What Plasma writes shows in the field, what is typed reaches Plasma.
    function test_serverUrl() {
        const page = openPage();
        const field = urlField(page);

        page.cfg_serverUrl = "https://a.example";
        compare(field.text, "https://a.example");

        field.forceActiveFocus();
        field.selectAll();
        keyClick(Qt.Key_B);
        compare(page.cfg_serverUrl, "b");
        compare(urlChanges.count, 2);

        page.cfg_serverUrl = "https://c.example";
        compare(field.text, "https://c.example");
    }

    function test_connect() {
        const page = openPage();
        const field = urlField(page);
        field.text = " " + server + "/ ";
        find(page, function(i) { return i.echoMode === TextInput.Password; }).text = "key";

        find(page, function(i) { return i.text === "Connect"; }).clicked();
        compare(field.text, server);
        compare(page.cfg_serverUrl, server);
        tryCompare(page, "cfg_keyRevision", 1);

        // The field still follows after the page tidied the address.
        page.cfg_serverUrl = "https://c.example";
        compare(field.text, "https://c.example");
    }
}
