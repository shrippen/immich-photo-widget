import QtQuick
import QtTest
import "../../contents/ui"
import "../../contents/ui/ErrorKinds.js" as Errors
import "../../contents/ui/ImmichApi.js" as API

// Every way the address step can end, for every way to type the address: a named address connects
// as it stands, none is named where no Immich answers, and no sentence leads in circles. The
// servers are made up, as the fake server has no https: http and https at the typed computer each
// behave on their own, and every other computer or port answers one way.
TestCase {
    id: test
    name: "AddressStep"

    Component { id: links; ServerLink {} }
    Component { id: texts; ErrorTexts {} }

    readonly property string path: "/api/server/ping"
    // Qt gives up on a chain of redirects, too.
    readonly property int hops: 4

    function i18n(text) {
        const args = Array.from(arguments).slice(1);
        return text.replace(/%(\d)/g, function(all, n) { return args[n - 1]; });
    }

    function written(url) {
        return String(Qt.resolvedUrl(url));
    }

    // The port written out only where one was typed or another one is meant.
    function at(world, scheme, host, isOtherPort) {
        return written(scheme + "://" + host + (isOtherPort ? ":9000" : world.port) + path);
    }

    // "shut", "pong", "page" (a web page, no Immich) or "http|https same|other same|other": sent
    // to that scheme, computer and port.
    function behaviour(world, url) {
        if (url === at(world, "https", world.host, false)) {
            return world.https;
        }
        return url === at(world, "http", world.host, false) ? world.http : world.elsewhere;
    }

    // Where the ping of url ends, as Qt follows it: { answered, isPong }
    function answer(world, url) {
        let now = written(url);
        for (let hop = 0; hop < hops; hop++) {
            const does = behaviour(world, now);
            if (does === "shut") {
                return { answered: hop ? now : "", isPong: false };
            }
            if (does === "pong" || does === "page") {
                return { answered: now, isPong: does === "pong" };
            }
            const to = does.split(" ");
            now = at(world, to[0], to[1] === "same" ? world.host : world.other, to[2] === "other");
        }
        return { answered: now, isPong: false };
    }

    // findServer against the made-up world; typed with a scheme it asks that one address, as the
    // page "Connection" does with connectTo. isPong: whether any ping of it found Immich.
    function find(world, typed) {
        const link = createTemporaryObject(links, test);
        const found = { isDone: false, isPong: false, err: null, server: "" };
        link._ping = function(url, callback) {
            const got = answer(world, url + path);
            const result = API.pingResult(url, got.answered, got.isPong);
            found.isPong = found.isPong || got.isPong;
            callback(result.error || null, result.server || null, got.answered);
        };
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
        return sentence.includes("starts with “http://”") ? "http://" + bare(typed) : "";
    }

    // The two sentences that name an address, and which one is right for it.
    function checkNamed(sentence, address) {
        const isPlain = address.startsWith("http://") && !API.isHomeAddress(address);
        const start = isPlain ? "The photo server can only be reached unencrypted."
                              : "The photo server has moved.";
        verify(sentence.startsWith(start) && sentence.endsWith(": " + address), sentence);
    }

    function worlds() {
        const does = ["shut", "pong", "page"];
        for (const scheme of ["http", "https"]) {
            for (const host of ["same", "other"]) {
                for (const port of ["same", "other"]) {
                    does.push([scheme, host, port].join(" "));
                }
            }
        }
        const choices = {
            https: does,
            http: does,
            elsewhere: ["pong", "page"],
            host: ["nas", "photos.example.org"],
            other: ["cloud", "cloud.example.org"],
            port: ["", ":8000"]
        };
        let all = [{}];
        for (const name in choices) {
            all = [].concat(...all.map(function(world) {
                return choices[name].map(function(value) {
                    return Object.assign({}, world, { [name]: value });
                });
            }));
        }
        // An address that sends to itself is no case.
        return all.filter(function(w) { return w.https !== "https same same" && w.http !== "http same same"; });
    }

    function test_addressStep_data() {
        return worlds().map(function(w) {
            return { tag: [w.host + w.port, "https:", w.https, "http:", w.http, "else:", w.other,
                           w.elsewhere].join(" "), world: w };
        });
    }

    // One chain: type, read, type what the sentence proposes. Returns whether it ends connected.
    function follow(world, first) {
        const errorTexts = createTemporaryObject(texts, test);
        const seen = [];
        let typed = first;
        for (;;) {
            const found = find(world, typed);
            if (!found.err) {
                // Unencrypted and away only when the user wrote http:// himself.
                const isPlain = found.server.startsWith("http:") && !API.isHomeAddress(found.server);
                verify(!isPlain || typed.startsWith("http://"), "plain by itself: " + found.server);
                return true;
            }

            // Immich answered somewhere: the sentence says where. Else it names nothing.
            const sentence = errorTexts.refusal(found.err, typed);
            compare(!!found.err.address, found.isPong, typed + ": " + sentence);
            verify(!seen.includes(sentence), "said again for " + typed + ": " + sentence);
            seen.push(sentence);

            const next = proposed(sentence, found.err, typed);
            if (found.err.address) {
                checkNamed(sentence, next);
                verify(!find(world, next).err, typed + " names " + next + ", which does not connect");
            }
            if (next === "") {
                return false;
            }
            verify(next !== typed, "proposes what was typed: " + sentence);
            typed = next;
        }
    }

    function test_addressStep(data) {
        const host = data.world.host + data.world.port;
        const isThere = follow(data.world, host);
        for (const scheme of ["http://", "https://"]) {
            const isReached = follow(data.world, scheme + host);
            verify(isReached || !isThere, "dead end from " + scheme + host);
        }
    }
}
