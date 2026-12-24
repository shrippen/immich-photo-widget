import QtQuick
import QtQuick.Templates as T
import QtTest
import "../../contents/ui"

// Every view with Tab and a screen reader: what Tab reaches, what it is called, whether the focus
// is seen and whether messages are told.
AccessCase {
    id: test
    name: "Access"

    // ── The checks ───────────────────────────────────────────────────

    function test_tab_data() {
        return views();
    }

    function test_tab(data) {
        const view = data.build();
        shown(view);
        const list = controls(view);
        verify(list.length > 0, "no control");

        const order = walk(view, list, Qt.Key_Tab, Qt.NoModifier);
        compare(labels(order.slice().sort(byPlace(list))), labels(list), "Tab");

        const back = walk(view, list, Qt.Key_Backtab, Qt.ShiftModifier);
        compare(labels([back[0]].concat(back.slice(1).reverse())), labels(order), "Shift+Tab");
    }

    function byPlace(list) {
        return function(a, b) { return list.indexOf(a) - list.indexOf(b); };
    }

    function test_seen_data() {
        return views();
    }

    function test_seen(data) {
        const view = data.build();
        shown(view);
        const list = controls(view);
        const faults = [];
        list[0].forceActiveFocus(Qt.TabFocusReason);
        for (let i = 0; i < list.length; i++) {
            const control = owner(list, view.Window.activeFocusItem);
            if (control) {
                // Fading in and scrolling take a moment.
                const end = Date.now() + 600;
                while (hiddenBy(control) !== "" && Date.now() < end) {
                    wait(20);
                }
                if (hiddenBy(control) !== "") {
                    faults.push(label(control) + " " + hiddenBy(control));
                }
            }
            keyClick(Qt.Key_Tab);
        }
        compare(faults.join("; "), "");
    }

    function test_names_data() {
        return views();
    }

    function test_names(data) {
        const view = data.build();
        shown(view);
        const nameless = controls(view).filter(function(c) { return said(c) === ""; });
        compare(labels(nameless), "");
    }

    function test_states() {
        const bar = widgetBar();
        const pause = findChild(bar, "pause");
        const before = said(pause);
        bar.actions.togglePause();
        verify(said(pause) !== before, "pause");

        const faults = [];
        const toggle = controls(connection()).find(function(c) {
            return c.text === "How to get the key";
        });
        // Not checkable and checked: a real screen reader gets a button's own, which are unset.
        const open = toggle.Accessible.expanded;
        toggle.clicked();
        if (!toggle.Accessible.expandable || toggle.Accessible.expanded === open) {
            faults.push("open and closed part is told alike");
        }

        const big = large();
        const strip = findChild(big, "strip");
        shown(big);
        const current = controls(strip).find(function(c) { return c.isCurrent; });
        if (!current.Accessible.selectable || !current.Accessible.selected) {
            faults.push("photo on screen is not told as the chosen one");
        }
        if (!said(current).includes("Hamburg")) {
            faults.push("strip: " + said(current));
        }
        const picture = findChild(big, "largePhoto");
        if (!picture.Accessible.name.includes("Hamburg")) {
            faults.push("large photo: " + picture.Accessible.name);
        }
        big.actions.settings.showDateAndPlace = false;
        big.actions.settings.showPeople = false;
        if (picture.Accessible.name === "") {
            faults.push("large photo without words has no name");
        }
        const panel = panelPhoto({ info: feed().info("a") });
        if (!panel.Accessible.name.includes("Hamburg")) {
            faults.push("panel: " + panel.Accessible.name);
        }
        compare(faults.join("; "), "");
    }

    // Without a photo there is no picture to tell of.
    function test_noPicture() {
        const view = large();
        const picture = findChild(view, "largePhoto");
        verify(!picture.Accessible.ignored);

        view.actions.view = null;
        compare(String(picture.source), "");
        verify(picture.Accessible.ignored);
    }

    // Qt tells no name for a password field: it needs a label beside it, or a description.
    function test_passwords() {
        const key = findChild(setup(SetupView.Step.KEY), "key");
        verify(key.Accessible.labelledBy, "setup: no label");
        compare(key.Accessible.labelledBy.text, "Make a key in Immich and paste it here.");

        const fields = controls(connection()).filter(function(c) { return c instanceof T.TextField; });
        compare(fields[1].Accessible.description, "Key");
    }

    // Each right is told once: not again by the text field inside, nor by the hidden gauge.
    function test_rightsOnce() {
        const view = connection();
        const list = findChild(view, "rights");
        const faults = [];
        (function walk(item) {
            if (item.contentItem instanceof TextEdit) {
                if (!item.contentItem.Accessible.ignored) {
                    faults.push("field of " + item.text.split("\n")[0]);
                }
                if (!item.visible && !item.Accessible.ignored) {
                    faults.push("hidden " + item.text.split("\n")[0]);
                }
            }
            for (const child of item.children) {
                walk(child);
            }
        })(list);
        compare(faults.join("; "), "");
    }

    function test_busy_data() {
        return [
            { tag: "tiles", view: "setup albums" }, { tag: "card", view: "connection stored" },
            { tag: "message", view: "message away" }, { tag: "setup", view: "setup address" }
        ];
    }

    // What turns has a name, too.
    function test_busy(data) {
        const view = views().find(function(row) { return row.tag === data.view; }).build();
        let count = 0;
        const nameless = [];
        (function walk(item) {
            if (item instanceof T.BusyIndicator) {
                count++;
                if (item.Accessible.name === "") {
                    nameless.push(String(item));
                }
            }
            for (const child of item.children) {
                walk(child);
            }
        })(view);
        verify(count > 0, "nothing turns here");
        compare(nameless.join(), "");
    }

    // ── The focus is seen ────────────────────────────────────────────

    // Controls whose focus mark the widget or Kante draws; the others are the platform's.
    function drawsOwnFocus(control) {
        return control instanceof TopTile || control instanceof CompactPhoto
               || control.pictureId !== undefined && control.isCurrent !== undefined
               || control.minHeight !== undefined && control.sign !== undefined;
    }

    function luminance(colour) {
        const part = function(c) { return c <= 0.04045 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4); };
        return 0.2126 * part(colour.r) + 0.7152 * part(colour.g) + 0.0722 * part(colour.b);
    }

    // Pixels of the control that differ at least 3:1 between with and without the focus.
    function marked(without, with_, control) {
        const at = control.mapToItem(test, 0, 0);
        let count = 0;
        for (let x = Math.ceil(at.x); x < at.x + control.width - 1; x++) {
            for (let y = Math.ceil(at.y); y < at.y + control.height - 1; y++) {
                const a = luminance(without.pixel(x, y));
                const b = luminance(with_.pixel(x, y));
                if ((Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05) >= 3) {
                    count++;
                }
            }
        }
        return count;
    }

    function test_ring_data() {
        return views().filter(function(row) {
            return ["panel", "large", "setup albums", "photos people", "look"].includes(row.tag);
        });
    }

    function test_ring(data) {
        const view = data.build();
        shown(view);
        const list = controls(view).filter(drawsOwnFocus);
        verify(list.length > 0, "nothing draws its focus");
        const faults = [];
        const faint = [];
        // One of each kind and state is enough.
        const seen = new Set();
        list.forEach(function(control) {
            const kind = String(control).split(/[(_]/)[0] + control.checked + control.isCurrent;
            if (seen.has(kind)) {
                return;
            }
            seen.add(kind);
            control.forceActiveFocus(Qt.TabFocusReason);
            wait(250);
            const focused = grabImage(test);
            test.forceActiveFocus(Qt.TabFocusReason);
            wait(250);
            const plain = grabImage(test);
            // At least a line along the shorter side.
            const count = marked(plain, focused, control);
            if (count < Math.min(control.width, control.height)) {
                const list = control instanceof TopTile && control.checked ? faint : faults;
                list.push(label(control) + ": " + count);
            }
        });
        // Gap in Kante (Kante-Issue 355): the 1 px ring of a chosen tile has the colour of its
        // frame and, on the selection tint, less than 3:1. To go once Kante draws it stronger.
        compare(faults.join("; "), "");
        if (["setup albums", "photos people", "look"].includes(data.tag)) {
            expectFail(data.tag, "Kante: the ring of a chosen tile is too faint");
        }
        compare(faint.join("; "), "");
    }

    // ── Messages are told ────────────────────────────────────────────

    function quiet(item, found = []) {
        if (!item.visible) {
            return found;
        }
        // The note on an unencrypted address is a standing hint, not news.
        const isNews = isCallout(item) && item.objectName !== "plainNote";
        if ((isNews || item.objectName === "listError")
                && (item.Accessible.role !== Accessible.AlertMessage
                    || !item.Accessible.name.includes(item.text))) {
            found.push(item.text);
        }
        for (const child of item.children) {
            quiet(child, found);
        }
        return found;
    }

    function test_told_data() {
        return views().filter(function(row) {
            return ["setup albums", "connection stored", "connection refused"].includes(row.tag);
        }).concat([
            { tag: "list failed", build: function() {
                change("fail=503&path=albums");
                const view = setup(SetupView.Step.PHOTOS, "recent");
                view.settings.contentSource = "album";
                findChild(view, "album").clicked();
                tryVerify(function() {
                    return find(view, function(i) { return i.text === "Try again" && i.visible; });
                });
                return view;
            } }
        ]);
    }

    function test_told(data) {
        const view = data.build();
        shown(view);
        compare(quiet(view).join("; "), "");
    }
}
