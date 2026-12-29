.pragma library

// The lines of the system log (Plasma: the journal), e.g. "Immich Photo Widget: server (HTTP 503)".

const NAME = "Immich Photo Widget";

function line(kind, detail) {
    return NAME + ": " + kind + (detail ? " (" + detail + ")" : "");
}

// Writes a line unless it was written less than repeatAfter ms ago. written: when each line was
// written last, e.g. { "…: server (HTTP 500)": 1798000000000 }
function writeOnce(written, text, repeatAfter) {
    const now = Date.now();
    if (text in written && now - written[text] < repeatAfter) {
        return;
    }
    written[text] = now;
    console.warn(text);
}
