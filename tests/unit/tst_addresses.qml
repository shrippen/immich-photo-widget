import QtQuick
import QtTest
import "../../contents/ui"

// The rules for addresses: where one is, whether the key may go there, how it is shown.
TestCase {
    name: "Addresses"

    Component { id: keySteps; SetupKeyStep {} }

    function i18n(text) {
        return text;
    }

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

    // The drawing of the key page names the server without the scheme.
    function test_drawingHost_data() {
        return [
            { tag: "https", server: "https://photos.example.org", host: "photos.example.org" },
            { tag: "http, port, folder", server: "http://nas:2283/immich", host: "nas:2283/immich" }
        ];
    }

    function test_drawingHost(data) {
        const step = createTemporaryObject(keySteps, this, { server: data.server });
        const drawing = find(step, function(i) { return i.host !== undefined; });
        compare(drawing.host, data.host);
    }
}
