import QtQuick
import org.kde.plasma.plasma5support as P5Support

/**
 * The API key in KWallet, through code/keystore.sh. One DataSource per command: a long-lived
 * one would keep every command, and with it the key, in memory.
 */
QtObject {
    id: store

    readonly property string script: decodeURIComponent(
        Qt.resolvedUrl("../code/keystore.sh").toString().replace("file://", ""))

    readonly property Component job: Component {
        P5Support.DataSource {
            engine: "executable"
        }
    }

    function _quote(text) {
        return "'" + String(text).replace(/'/g, "'\\''") + "'";
    }

    function _run(command, callback) {
        const source = job.createObject(store);
        source.newData.connect(function(name, data) {
            source.disconnectSource(name);
            source.destroy();
            callback(data["exit code"] === 0, String(data["stdout"] || "").trim());
        });
        source.connectSource(command);
    }

    // callback(key), "" when there is none.
    function load(server, callback) {
        _run("sh " + _quote(script) + " load " + _quote(server), function(ok, output) {
            callback(ok ? output : "");
        });
    }

    // callback(true) when the key is stored.
    function save(server, key, callback) {
        _run("IMMICH_KEY=" + _quote(key) + " sh " + _quote(script) + " store " + _quote(server), callback);
    }
}
