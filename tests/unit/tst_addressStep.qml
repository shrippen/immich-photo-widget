import QtQuick
import QtTest
import "../../contents/ui"
import "../../contents/ui/ErrorKinds.js" as Errors
import "../../contents/ui/ImmichApi.js" as API

// Every way the address step can end, for every way to type the address: the sentence fits what
// was typed, and typing what it proposes connects or leads on. The servers are made up, as the
// fake server has no https.
TestCase {
    id: test
    name: "AddressStep"

    Component { id: links; ServerLink {} }
    Component { id: texts; ErrorTexts {} }

    readonly property string path: "/api/server/ping"
    // What sentences ask to start with
    readonly property var httpHints: ["start the address with http://", "write http:// before it",
                                      "write http:// instead of https://", "starts with “http://”"]

    function i18n(text) {
        const args = Array.from(arguments).slice(1);
        return text.replace(/%(\d)/g, function(all, n) { return args[n - 1]; });
    }

    function written(url) {
        return String(Qt.resolvedUrl(url));
    }

    // world: { home, to, scheme, isRedirecting, isPong }. The server is at scheme://to, e.g.
    // "nas" typed and reached there, or elsewhere. Asked any other way, the typed computer sends
    // on; the server's own computer sends on or, without redirects, is silent.
    function answer(world, url) {
        const parts = written(url).match(/^(https?):\/\/([^\/]+)(.*)$/);
        const target = written(world.scheme + "://" + world.to + path);
        const host = parts[2];
        const isHome = host === written("http://" + world.home + "/").slice(7, -1);
        const isThere = host === target.match(/^https?:\/\/([^\/]+)/)[1];
        if (isThere && parts[1] === world.scheme) {
            return { answered: written(url), isPong: world.isPong };
        }
        if (isThere && !world.isRedirecting || !isThere && !isHome) {
            return { answered: "", isPong: false };
        }
        return { answered: target, isPong: world.isPong };
    }

    // findServer against the made-up world; typed with a scheme it asks that one address, as the
    // page "Connection" does with connectTo.
    function find(world, typed) {
        const link = createTemporaryObject(links, test);
        link._ping = function(url, callback) {
            const got = answer(world, url);
            const result = API.pingResult(url, got.answered, got.isPong);
            callback(result.error || null, result.server || null);
        };
        const found = { isDone: false, err: null, server: "" };
        link.findServer(typed, function(err, server) {
            found.isDone = true;
            found.err = err;
            found.server = server;
        });
        verify(found.isDone);
        return found;
    }

    function bare(typed) {
        return typed.replace(/^https?:\/\//, "");
    }

    // What somebody types after reading the sentence, "" without a proposal.
    function proposed(sentence, error, typed) {
        if (error.address) {
            return error.address;
        }
        if (sentence.includes("leave out http://")) {
            return bare(typed);
        }
        return httpHints.some(function(hint) { return sentence.includes(hint); }) ? "http://" + bare(typed) : "";
    }

    // The servers: typed computer, the one the server is at, its scheme, whether the other scheme
    // is sent on, and whether Immich is there.
    function worlds() {
        const places = [["nas", "nas"], ["nas", "cloud"], ["nas", "cloud.example.org"],
                        ["photos.example.org", "photos.example.org"], ["photos.example.org", "nas"],
                        ["photos.example.org", "www.example.org:8443/immich"], ["nas", "m\u00fcller.lan"]];
        let all = places.map(function(place) { return { home: place[0], to: place[1] }; });
        const choices = { scheme: ["http", "https"], isRedirecting: [true, false], isPong: [true, false] };
        for (const name in choices) {
            all = [].concat(...all.map(function(world) {
                return choices[name].map(function(value) {
                    return Object.assign({}, world, { [name]: value });
                });
            }));
        }
        return all;
    }

    function row(world, typed) {
        return { tag: [typed + world.home, "->", world.scheme, world.to,
                       world.isRedirecting ? "sends" : "silent", world.isPong ? "pong" : "none"].join(" "),
                 world: world, typed: typed + world.home };
    }

    function test_addressStep_data() {
        return [].concat(...worlds().map(function(world) {
            return ["", "http://", "https://"].map(function(typed) { return row(world, typed); });
        }));
    }

    function test_addressStep(data) {
        const errorTexts = createTemporaryObject(texts, test);
        const seen = [];
        let typed = data.typed;
        for (;;) {
            const found = find(data.world, typed);
            if (!found.err) {
                // Unencrypted and away only when the user wrote http:// himself.
                const isPlain = found.server.startsWith("http:") && !API.isHomeAddress(found.server);
                verify(!isPlain || typed.startsWith("http://"), "plain by itself: " + found.server);
                return;
            }

            const sentence = errorTexts.refusal(found.err, typed);
            verify(!seen.includes(sentence), "said again for " + typed + ": " + sentence);
            seen.push(sentence);
            if (typed.startsWith("http://")) {
                verify(!httpHints.some(function(hint) { return sentence.includes(hint); }),
                       "asks for what is there: " + sentence);
            }
            if (typed.startsWith("https://")) {
                verify(!sentence.includes("write http:// before it"), "before https://: " + sentence);
            }

            if (!typed.startsWith("http://")) {
                verify(!sentence.includes("leave out http://"), "nothing to leave out: " + sentence);
            }

            const next = proposed(sentence, found.err, typed);
            if (next === "") {
                // Without a proposal only where nothing is there.
                verify(!data.world.isPong, "dead end at " + typed + ": " + sentence);
                return;
            }
            verify(next !== typed, "proposes what was typed: " + sentence);
            typed = next;
        }
    }
}
