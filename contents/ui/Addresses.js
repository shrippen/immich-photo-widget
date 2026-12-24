.pragma library
.import "ErrorKinds.js" as Errors

// Rules for server addresses, on text only: where one is, whether the key may go there and how it
// is shown. They protect the key.

// Asked without a key; a redirect of it shows where the server is now.
var PING_PATH = "server/ping";

// " Photos.Example.org/" -> "https://photos.example.org"; without a scheme Qt looks for a file.
// Scheme and host are written small, as a redirect gives them back.
function cleanUrl(url) {
    const text = url.trim().replace(/\/+$/, "");
    if (text === "") {
        return text;
    }
    const full = text.includes("://") ? text : "https://" + text;
    return full.replace(/^([a-z]+:\/\/)([^\/?#]*)/i, function(all, scheme, authority) {
        const host = authority.lastIndexOf("@") + 1;
        return scheme.toLowerCase() + authority.slice(0, host) + authority.slice(host).toLowerCase();
    });
}

// Where a typed address may be: without a scheme https first, then http, e.g.
// "192.168.1.2:2283" -> ["https://192.168.1.2:2283", "http://192.168.1.2:2283"]
function serverUrls(text) {
    const url = cleanUrl(text);
    return url === "" || text.includes("://") ? [url] : [url, url.replace(/^https:/, "http:")];
}

const HOME_SUFFIX = /\.(local|lan|home|home\.arpa|internal|fritz\.box)$/;
// 10/8, 127/8, 169.254/16, 172.16/12 and 192.168/16
const HOME_IPV4 = /^(10|127|169\.254|172\.(1[6-9]|2\d|3[01])|192\.168)\./;
// loopback, unique local (fc00::/7) and link local (fe80::/10)
const HOME_IPV6 = /^(::1$|f[cd][0-9a-f]{2}:|fe[89ab][0-9a-f]:)/i;

// Whether an address is in one's own network, e.g. "nas:2283", "192.168.1.2" or
// "photos.fritz.box". In doubt it is not: there the key never goes over http by itself.
function isHomeAddress(text) {
    const authority = text.trim().replace(/^[a-z]+:\/\//i, "").split(/[\/?#\\]/)[0];
    const bracketed = authority.match(/^\[([0-9a-f:.]+)\](:\d+)?$/i);
    if (bracketed) {
        return HOME_IPV6.test(bracketed[1]);
    }
    // Plain names only: "nas@example.org" or an encoded dot lead elsewhere than they look.
    const plain = authority.match(/^([a-z0-9_.-]+)(:\d+)?$/i);
    if (!plain) {
        return false;
    }

    const host = plain[1].toLowerCase().replace(/\.$/, "");
    if (/^(\d+\.){3}\d+$/.test(host)) {
        return HOME_IPV4.test(host);
    }
    if (!host.includes(".")) {
        // Not an address written as one number.
        return !/^(\d+|0x[0-9a-f]+)$/.test(host);
    }
    return HOME_SUFFIX.test(host);
}

// Whether a request for https ended at http.
function isDowngrade(asked, answered) {
    return asked.startsWith("https:") && answered.startsWith("http:");
}

// The computer of a URL that Qt has written: "https://user@nas.lan.:2283/photos" -> "nas.lan"
function _hostOf(url) {
    const match = url.match(/^[a-z]+:\/\/(?:[^\/?#]*@)?(\[[^\]]*\]|[^\/?#:]*)/i);
    return match ? match[1].toLowerCase().replace(/\.$/, "") : "";
}

// What may be shown of a new address: a computer and its folders, named in any script. Not what
// reads as something else: space, control and invisible or direction changing characters (\udb40
// starts the invisible "tags"), and the marks of markup and URLs. Letters of other scripts that
// look alike pass: whoever redirects could as well name any other address.
const UNSEEN = "\\s\\x00-\\x1f\\x7f-\\x9f\\u00ad\\u034f\\u061c\\u115f\\u1160\\u17b4\\u17b5\\u180b-\\u180f"
             + "\\u200b-\\u200f\\u2028-\\u202f\\u205f-\\u206f\\u3000\\u3164\\ufe00-\\ufe0f\\ufeff\\uffa0"
             + "\\ufff0-\\uffff\\udb40";
const MARKS = "<>\"'`&%\\\\@?#(){}\\[\\]";
const NAME_PART = "[^/:." + UNSEEN + MARKS + "]+";
// e.g. "nas", "写真.jp" or "[fd00::1]"
const HOST_NAME = new RegExp("^(\\[[0-9a-f:.]+\\]|" + NAME_PART + "(\\." + NAME_PART + ")*)$");
const FOLDERS = new RegExp("^(/[^/" + UNSEEN + MARKS + "]+)*$");
const ADDRESS_LENGTH = 100;
const DEFAULT_PORTS = { http: "80", https: "443" };

// Where the ping ended, as one can type it, "" when it cannot be shown. Without a scheme https is
// meant: "https://me@Nas.lan:443/immich/api/server/ping?a" -> "nas.lan/immich"
function _typedAddress(url) {
    const parts = url.replace(/[?#].*$/, "")
                     .match(/^(https?):\/\/(?:[^\/]*@)?(\[[^\]]*\]|[^\/:]*)(?::(\d+))?(\/.*)$/i);
    const ping = "/api/" + PING_PATH;
    if (!parts || !parts[4].endsWith(ping)) {
        return "";
    }

    const scheme = parts[1].toLowerCase();
    const host = parts[2].toLowerCase().replace(/\.$/, "");
    const folders = parts[4].slice(0, -ping.length).replace(/\/+$/, "");
    if (!HOST_NAME.test(host) || !FOLDERS.test(folders)) {
        return "";
    }

    const port = parts[3] && parts[3] !== DEFAULT_PORTS[scheme] ? ":" + parts[3] : "";
    const address = (scheme === "http" ? "http://" : "") + host + port + folders;
    return address.length <= ADDRESS_LENGTH ? address : "";
}

// Immich answered, but the key may not go there unasked: the error names where, as one types it.
// Unencrypted and away from home it warns. An address that cannot be shown stays "".
function consentError(answered, detail) {
    const address = _typedAddress(answered);
    const isPlain = address.startsWith("http://") && !isHomeAddress(address);
    const kind = isPlain ? Errors.ErrorKind.PLAIN_ONLY : Errors.ErrorKind.MOVED;
    return { kind: kind, detail: detail, address: address };
}

// Where the ping of `asked` ended: {server: the address for the key}, e.g. https where http was
// asked and the server redirects there, so the key never goes unencrypted; or {error} when the key
// must not follow. Qt sends it along with every redirect, also to http and to other computers.
// `answered` is the last URL, "" without one.
function redirectTarget(asked, answered) {
    if (answered === "") {
        return { server: asked };
    }
    if (isDowngrade(asked, answered)) {
        return { error: consentError(answered, "redirected to http") };
    }
    // `answered` is written by Qt: "127.1" comes back as "127.0.0.1", "xn--mller-kva.de" as
    // "müller.de". So Qt writes the asked address the same way before they are compared.
    if (_hostOf(answered) !== _hostOf(String(Qt.resolvedUrl(asked)))) {
        return { error: consentError(answered, "redirected elsewhere") };
    }
    if (!asked.startsWith("http:") || !answered.startsWith("https:")) {
        return { server: asked };
    }

    const path = "/api/" + PING_PATH;
    if (!answered.endsWith(path)) {
        return { error: consentError(answered, "redirected") };
    }
    // As the widget reads it from the settings: it is also the name of the key in the wallet.
    return { server: cleanUrl(answered.slice(0, -path.length)) };
}

// What the ping of `asked` means for connecting: {server: the address to use}, or {error}.
// Where no Immich answers, a redirect says nothing to the user: "only unencrypted" or a new
// address would lead in circles. Either way the key stays here.
function pingResult(asked, answered, isPong) {
    if (!isPong) {
        return { error: { kind: Errors.ErrorKind.UNREACHABLE, detail: "no pong" } };
    }
    const target = redirectTarget(asked, answered);
    return target.error ? { error: target.error } : { server: target.server };
}

// An address as the widget names it: "https://photos.example.org/" -> "photos.example.org"
function shownAddress(url) {
    return url.replace(/^[a-z]+:\/\//i, "").replace(/\/+$/, "");
}
