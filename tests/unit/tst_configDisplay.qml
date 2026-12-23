import QtQuick
import QtQuick.Controls as QQC2
import QtTest

TestCase {
    id: test
    name: "ConfigDisplay"
    when: windowShown
    width: 400
    height: 800
    visible: true

    function i18n(text, value) {
        return text.replace("%1", value);
    }

    // The page as shipped, without the row labels: only Kirigami itself can attach those.
    function openPage(props) {
        const request = new XMLHttpRequest();
        request.open("GET", "http://127.0.0.1:18283/v4/api/source?file=configDisplay.qml");
        request.send();
        tryCompare(request, "readyState", XMLHttpRequest.DONE);

        const code = request.responseText.replace(/Kirigami\.FormData\.\w+:[^\n}]*/g, "");
        const page = createTemporaryQmlObject(code, test,
                                              String(Qt.resolvedUrl("../../contents/ui/page.qml")));
        for (const key in props) {
            page[key] = props[key];
        }
        page.width = width;
        page.height = height;
        return page;
    }

    // All items below item, without the rows inside the lists.
    function findAll(item, accepts, found = []) {
        if (accepts(item)) {
            found.push(item);
        }
        if (item instanceof ListView) {
            return found;
        }
        for (const child of item.children) {
            findAll(child, accepts, found);
        }
        return found;
    }

    // What the line above the list says is chosen.
    function summary(page) {
        return findAll(page, function(i) {
            return i instanceof QQC2.Label && i.visible && i.elide === Text.ElideRight;
        })[0].text;
    }

    // Puts rows into the visible list, as "Load" does, and returns the way to click one.
    function fill(page, idRole, nameRole, names) {
        const list = findAll(page, function(i) { return i instanceof ListView; })
            [idRole === "aId" ? 0 : 1];
        names.forEach(function(name, row) {
            list.model.append({ [idRole]: "id" + row, [nameRole]: name });
        });
        tryCompare(list, "count", names.length);

        return function(name) {
            list.forceLayout();
            list.itemAtIndex(names.indexOf(name)).clicked();
        };
    }

    function test_commaInName_data() {
        return [
            { tag: "album", source: "album", idRole: "aId", nameRole: "aName", cfg: "cfg_albumName" },
            { tag: "person", source: "people", idRole: "pId", nameRole: "pName", cfg: "cfg_personName" },
        ];
    }

    function test_commaInName(data) {
        const page = openPage({ cfg_contentSource: data.source });
        const click = fill(page, data.idRole, data.nameRole, ["Oslo, 2024", "Rome"]);

        click("Oslo, 2024");
        compare(summary(page), "Oslo, 2024");

        click("Rome");
        click("Oslo, 2024");
        compare(summary(page), "Rome");
        compare(page[data.cfg], ["Rome"]);
    }
}
