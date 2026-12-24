import QtQuick
import QtTest
import "../../contents/ui"
import "../../contents/ui/Addresses.js" as Addresses
import "../../contents/ui/ErrorKinds.js" as Errors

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

    function test_cleanUrl_data() {
        return [
            { tag: "slash", typed: " https://photos.example.org/ ", url: "https://photos.example.org" },
            { tag: "no scheme", typed: "photos.example.org", url: "https://photos.example.org" },
            { tag: "port", typed: "nas:2283", url: "https://nas:2283" },
            { tag: "http", typed: "http://nas:2283", url: "http://nas:2283" },
            { tag: "empty", typed: " ", url: "" }
        ];
    }

    function test_cleanUrl(data) {
        compare(Addresses.cleanUrl(data.typed), data.url);
    }

    function test_urls_data() {
        return [
            { tag: "bare", typed: " nas:2283/ ", urls: ["https://nas:2283", "http://nas:2283"] },
            { tag: "https", typed: "https://nas", urls: ["https://nas"] },
            { tag: "http", typed: "http://nas", urls: ["http://nas"] }
        ];
    }

    function test_urls(data) {
        compare(Addresses.serverUrls(data.typed), data.urls);
    }

    function test_homeAddress_data() {
        const home = ["nas", "nas:2283/photos", "localhost:2283", "127.0.0.1", "10.1.2.3", "172.16.0.1",
                      "172.31.255.1", "192.168.1.20:2283", "169.254.3.4", "[::1]:2283", "[fd12::5]",
                      "[fe80::1]", "nas.local", "Photos.LAN", "immich.home", "nas.home.arpa",
                      "pi.internal", "box.fritz.box", "http://nas.local"];
        const away = ["photos.example.org", "8.8.8.8", "172.32.0.1", "172.15.0.1", "192.169.1.1",
                      "11.0.0.1", "[2001:db8::1]", "192.168.1.1.example.org", "10.example.org",
                      "fd.example.org", "evil.lan.example.org", "192.168.1.1@example.org",
                      "nas@example.org", "3232235777", "0x7f000001", "example\u3002org", "%65xample%2eorg", ""];
        return home.map(function(a) { return { tag: "home " + a, address: a, isHome: true }; })
            .concat(away.map(function(a) { return { tag: "away " + a, address: a, isHome: false }; }));
    }

    function test_homeAddress(data) {
        compare(Addresses.isHomeAddress(data.address), data.isHome);
    }

    function test_downgrade_data() {
        return [
            { tag: "to http", asked: "https://a.example", got: "http://a.example/api/server/ping", isDown: true },
            { tag: "stays", asked: "https://a.example", got: "https://b.example/api/server/ping", isDown: false },
            { tag: "was http", asked: "http://nas", got: "http://nas/api/server/ping", isDown: false },
            { tag: "upgraded", asked: "http://nas", got: "https://nas/api/server/ping", isDown: false }
        ];
    }

    function test_downgrade(data) {
        compare(Addresses.isDowngrade(data.asked, data.got), data.isDown);
    }

    function test_redirect_data() {
        const ping = "/api/server/ping";
        return [
            { tag: "none", asked: "https://nas", got: "https://nas" + ping, use: "https://nas" },
            { tag: "nothing", asked: "https://nas", got: "", use: "https://nas" },
            { tag: "to https", asked: "http://nas/photos", got: "https://nas/photos" + ping,
              use: "https://nas/photos" },
            // Stored as the widget looks it up later, or the key is never found again.
            { tag: "to https slash", asked: "http://nas", got: "https://nas/" + ping, use: "https://nas" },
            { tag: "to https port", asked: "http://nas:2283", got: "https://nas" + ping, use: "https://nas" },
            { tag: "to http", asked: "https://nas", got: "http://nas" + ping, use: "" },
            { tag: "to http login", asked: "https://nas", got: "http://nas/login", use: "" },
            { tag: "other computer", asked: "https://nas", got: "https://other" + ping, use: "" },
            { tag: "to https elsewise", asked: "http://nas", got: "https://nas/login", use: "" }
        ];
    }

    function test_redirect(data) {
        const target = Addresses.redirectTarget(data.asked, data.got);
        compare(target.error ? "" : target.server, data.use);
    }

    // One computer, typed in one way and written by Qt in another, as `got`; and others that only
    // look alike.
    function test_sameComputer_data() {
        const same = [
            ["http://xn--mller-kva.de:2283", "http://müller.de:2283"],
            ["http://XN--MLLER-KVA.de", "http://müller.de"],
            ["http://müller.example", "http://xn--mller-kva.example"],
            ["http://127.1:2283", "http://127.0.0.1:2283"],
            ["http://2130706433", "http://127.0.0.1"],
            ["http://[0:0:0:0:0:0:0:1]", "http://[::1]"],
            ["http://[::ffff:7f00:1]", "http://[::ffff:127.0.0.1]"],
            ["http://nas.lan.", "http://nas.lan"],
            ["http://nas.lan", "http://nas.lan."],
            ["https://nas:443", "https://nas"],
            ["http://nas:80", "http://nas"],
            ["http://me:pw@nas", "http://nas"],
            ["http://%6eas", "http://nas"]
        ];
        const other = [
            ["https://muller.de", "https://müller.de"],
            ["https://mueller.example", "https://xn--mller-kva.example"],
            ["https://nas", "https://nas.example.org"],
            ["http://127.1", "http://127.0.0.2"],
            ["http://[::1]", "http://127.0.0.1"],
            ["https://nas@other", "https://nas"],
            ["https://nas", "https://nas@other"]
        ];
        const row = function(isSame) {
            return function(pair) {
                return { tag: pair.join(" "), asked: pair[0], got: pair[1] + "/api/server/ping", isSame: isSame };
            };
        };
        return same.map(row(true)).concat(other.map(row(false)));
    }

    function test_sameComputer(data) {
        compare(!Addresses.redirectTarget(data.asked, data.got).error, data.isSame);
    }

    // The new address as it can be typed, and only one that looks like an address. `got` is where
    // the ping of https://example.org ended, without its path.
    function test_newAddress_data() {
        const rows = [
            ["name", "https://www.example.org", "www.example.org"],
            ["umlaut and port", "https://www.müller.de:8443", "www.müller.de:8443"],
            ["IPv6", "https://[2001:db8::1]:8443", "[2001:db8::1]:8443"],
            ["subfolder", "https://cloud.example.org/Fotos/immich", "cloud.example.org/Fotos/immich"],
            ["default port", "https://www.example.org:443", "www.example.org"],
            ["dot and slash", "https://www.example.org./", "www.example.org"],
            ["user", "https://me:pw@www.example.org", "www.example.org"],
            ["markup", "https://<b>click</b>", ""],
            ["sentence", "https://call%20us", ""],
            ["sentence in the path", "https://a.example/please%20call", ""],
            ["markup in the path", "https://a.example/<b>", ""],
            ["too long", "https://" + "a".repeat(300), ""],
            ["long path", "https://a.example/" + "b".repeat(100), ""],
            ["none", "https://", ""]
        ];
        return rows.map(function(row) {
            return { tag: row[0], got: row[1] + "/api/server/ping", address: row[2] };
        });
    }

    function test_newAddress(data) {
        const error = Addresses.redirectTarget("https://example.org", data.got).error;
        // Immich answered there, so it moved, even where the address cannot be shown.
        compare(error.kind, Errors.ErrorKind.MOVED);
        compare(error.address || "", data.address);
    }

    // A name with an umlaut counts as away: in doubt the warning.
    function test_plainMoveUmlaut() {
        const got = "http://m\u00fcller.lan/api/server/ping";
        const error = Addresses.redirectTarget("http://nas", got).error;
        compare(error.kind, Errors.ErrorKind.PLAIN_ONLY);
        compare(error.address, "http://m\u00fcller.lan");
    }

    // Query and fragment are no part of it; http is named, as typing without it means https.
    function test_newHttpAddress() {
        const got = "http://other:80/immich/api/server/ping?from=a#b";
        compare(Addresses.redirectTarget("http://nas", got).error.address, "http://other/immich");
    }

    // An answer from somewhere else than the ping's own path tells no address.
    function test_newPathUnknown() {
        const error = Addresses.redirectTarget("https://example.org", "https://other/login").error;
        compare(error.kind, Errors.ErrorKind.MOVED);
        compare(error.address, "");
    }
}
