import QtQuick
import QtTest
import org.kde.plasma.workspace.dbus as DBus
import "../../contents/ui"
import "../../demo" as Demo

// The demo's stand-in for the KeyStore answers as the widget's one does.
TestCase {
    name: "DemoKeyStore"

    Component { id: stores; KeyStore {} }
    Component { id: standIns; Demo.KeyStore {} }

    function init() {
        DBus.SessionBus.reset();
    }

    function stores_data() {
        return [{ tag: "widget", component: stores }, { tag: "demo", component: standIns }];
    }

    // What the callback gets, or null while there is no answer.
    function answer(call) {
        let got = null;
        call(function() { got = Array.from(arguments); });
        tryVerify(function() { return got !== null; });
        return got;
    }

    function test_change() {
        compare(Demo.KeyStore.Change.SAME, KeyStore.Change.SAME);
        compare(Demo.KeyStore.Change.OTHER, KeyStore.Change.OTHER);
    }

    function test_load_data() { return stores_data(); }
    function test_load(data) {
        const store = createTemporaryObject(data.component, this);
        const got = answer(function(done) { store.load("https://nas", done); });
        compare(got.map(function(v) { return typeof v; }).join(), "boolean,string");
    }

    function test_save_data() { return stores_data(); }
    function test_save(data) {
        const store = createTemporaryObject(data.component, this);
        const got = answer(function(done) { store.save("https://nas", "key", done); });
        compare(got.length, 2);
        compare(got[0], true);
        verify([KeyStore.Change.SAME, KeyStore.Change.OTHER].includes(got[1]));
    }

    // Given up: no answer comes.
    function test_unwanted_data() { return stores_data(); }
    function test_unwanted(data) {
        const store = createTemporaryObject(data.component, this);
        let answers = 0;
        store.save("https://nas", "key", function() { answers++; }, function() { return false; });
        wait(200);
        compare(answers, 0);
    }
}
