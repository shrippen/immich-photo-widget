import QtQuick
import QtTest
import org.kde.plasma.workspace.dbus as DBus
import "../../contents/ui"
import "../../contents/ui/Permissions.js" as Permissions

// What the setup says about the key, its rights, the wallet and a server that is away.
SetupCase {
    id: test
    name: "SetupMessages"

    function test_wrongKey() {
        const s = open();
        toKey(s);
        item(s, "key").text = "typo";
        next(s);
        tryVerify(function() { return problem(s).includes("does not know this API key"); });
        compare(s.view.step, SetupView.Step.KEY);
        compare(item(s, "key").text, "typo");
        compare(s.settings.serverUrl, "");
        compare(s.settings.keyRevision, 0);
        compare(stored(), "");
    }

    // The same words as in step 1, with their hint about http.
    function test_serverGoneAtKey_data() {
        return [
            { tag: "http typed", address: server, says: "Please check it or leave out http://." },
            { tag: "bare", address: host, says: "No photo server answers at this address. Please check it." }
        ];
    }

    function test_serverGoneAtKey(data) {
        const s = open();
        toKey(s, data.address);
        change("fail=503");
        item(s, "key").text = "key";
        next(s);
        tryCompare(item(s, "problem"), "visible", true);
        verify(problem(s).endsWith(data.says), problem(s));
    }

    // A stored https address which no longer answers
    function test_httpsGoneAtKey() {
        store("key", "https://127.0.0.1:18283/v4");
        const s = open({ serverUrl: "https://127.0.0.1:18283/v4", keyRevision: 1, setupOpen: true });
        back(s);
        reach(s, SetupView.Step.KEY);
        item(s, "key").text = "key";
        next(s);
        tryVerify(function() { return problem(s).includes("starts with “http://”"); });
    }

    function test_lockedWallet() {
        const s = open();
        toKey(s);
        DBus.SessionBus.isLocked = true;
        item(s, "key").text = "key";
        next(s);
        tryVerify(function() { return problem(s).includes("press “Next” again"); });
        compare(s.settings.keyRevision, 0);
        compare(s.settings.setupOpen, false);
    }

    function test_neededRights_data() {
        return [
            { tag: "view", rights: "asset.read", says: "asset.view (show photos)" },
            { tag: "read", rights: "asset.view", says: "asset.read (find photos)" },
            { tag: "both", rights: "album.read", says: "asset.read (find photos), asset.view (show photos)" }
        ];
    }

    function test_neededRights(data) {
        change("rights=" + data.rights);
        const s = open();
        toKey(s);
        item(s, "key").text = "key";
        next(s);
        tryCompare(item(s, "problem"), "visible", true);
        compare(problem(s), "The key is missing: " + data.says
                + ". Allow this for the key in Immich and try again.");
        compare(s.view.step, SetupView.Step.KEY);
        compare(s.settings.keyRevision, 0);
        compare(stored(), "");
    }

    function test_optionalRights_data() {
        return [
            { tag: "albums", lacking: "album.read", kind: "album" },
            { tag: "people", lacking: "person.read", kind: "people" },
            { tag: "heart", lacking: "asset.update", kind: "" }
        ];
    }

    // Goes on; the source that needs the right says so and cannot be finished.
    function test_optionalRights(data) {
        const all = Permissions.NEEDED.concat(Permissions.OPTIONAL);
        change("rights=" + all.filter(function(r) { return r !== data.lacking; }).join(","));
        const s = open();
        toPhotos(s);
        compare(item(s, "heartNote").visible, data.kind === "");
        for (const kind of ["recent", "album", "people"]) {
            compare(card(s, kind).note.includes(data.lacking), kind === data.kind);
        }
        verify(item(s, "next").enabled);
        if (data.kind === "") {
            return;
        }
        card(s, data.kind).clicked();
        verify(!item(s, "next").enabled);
        compare(item(s, "chooseNote").text, card(s, data.kind).note);
    }

    function test_rightsAnswers_data() {
        return [{ tag: "none told", rights: "none" }, { tag: "all", rights: "all" }];
    }

    function test_rightsAnswers(data) {
        change("rights=" + data.rights);
        const s = open();
        toPhotos(s);
        compare(s.view._lacking, []);
    }

    // After a restart without a network the address is right and there is no field: nothing to
    // check, and the step asks again as soon as the photos come.
    function test_resumeWhileAway_data() {
        return [{ tag: "no answer", fail: "503" }, { tag: "server error", fail: "500" }];
    }

    function test_resumeWhileAway(data) {
        store("key");
        change("fail=" + data.fail);
        const settings = createTemporaryObject(configs, test,
                                               { serverUrl: server, keyRevision: 1, setupOpen: true });
        const widgetState = createTemporaryObject(states, test, { settings: settings });
        widgetState.feed.firstRetry = 100;
        const entry = createTemporaryObject(entries, test,
                                            { settings: settings, feed: widgetState.feed,
                                              width: 360, height: 300 });
        tryVerify(function() { return findChild(entry, "problem") !== null; });
        const s = { view: entry, settings: settings };
        tryCompare(item(s, "problem"), "visible", true);
        compare(problem(s), "The photo server does not answer. The photos come back by themselves.");

        change("rights=asset.read,asset.view");
        tryCompare(item(s, "problem"), "visible", false);
        tryVerify(function() { return item(s, "heartNote").visible; });
        // Before its settings, which the test drops first.
        entry.destroy();
    }

    // Only the question about the key's rights failed: step 3 asks again by itself, as long as
    // it is on screen.
    function test_asksRightsAgain() {
        store("key");
        change("fail=500");
        const settings = createTemporaryObject(configs, test,
                                               { serverUrl: server, keyRevision: 1, setupOpen: true });
        const entry = createTemporaryObject(entries, test,
                                            { settings: settings, width: 360, height: 300,
                                              feed: createTemporaryObject(quietFeeds, test) });
        tryVerify(function() { return findChild(entry, "problem") !== null; });
        const s = { view: entry, settings: settings };
        tryCompare(item(s, "problem"), "visible", true);

        entry.visible = false;
        change("rights=asset.read,asset.view");
        wait(500);
        const problemLabel = findChild(entry, "problem");
        compare(problemLabel.text, "The photo server does not answer. The photos come back by themselves.");

        entry.visible = true;
        tryCompare(problemLabel, "text", "");
        tryVerify(function() { return item(s, "heartNote").visible; });
        entry.destroy();
    }
}
