# Shared by demo/start.sh and demo/shots.sh: draws the pictures, starts the demo server and makes a
# copy of the widget that is connected to it. The installed widget, its settings and KWallet stay
# untouched.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CACHE="${XDG_CACHE_HOME:-${HOME}/.cache}"
WORK="$(mktemp -d "${TMPDIR:-${CACHE}}/immich-photo-widget-demo-XXXXXX")"
SERVER_PID=""
cleanup() {
    [[ -n "${SERVER_PID}" ]] && kill "${SERVER_PID}" 2>/dev/null
    rm -rf "${WORK}"
}
trap cleanup EXIT

LANG_="${1:-${DEMO_LANG:-de}}"
case "${LANG_}" in de) LOCALE=de_DE.UTF-8 ;; *) LANG_=en; LOCALE=en_GB.UTF-8 ;; esac

PICTURES="${WORK}/pictures"
python3 "${ROOT}/demo/draw_photos.py" "${PICTURES}"
exec {SERVER_OUT}< <(exec python3 "${ROOT}/demo/server.py" "${PICTURES}" "${LANG_}")
SERVER_PID=$!
read -r -t 10 -u "${SERVER_OUT}" _ PORT || { echo "the demo server did not start" >&2; exit 1; }
SERVER="http://127.0.0.1:${PORT}"

PACKAGE="${WORK}/package"
mkdir -p "${PACKAGE}" "${WORK}/config" "${WORK}/data/locale"
cp -r "${ROOT}/metadata.json" "${ROOT}/contents" "${PACKAGE}"
cp "${ROOT}/demo/KeyStore.qml" "${PACKAGE}/contents/ui/"
# Connected from the start: other defaults in place of a stored configuration.
python3 - "${PACKAGE}/contents/config/main.xml" "${SERVER}" <<'PY'
import re, sys
path, server = sys.argv[1:]
text = open(path, encoding="utf-8").read()
for name, value in (("serverUrl", server), ("keyRevision", "1")):
    text, count = re.subn(rf'(<entry name="{name}".*?<default>).*?(</default>)', rf"\g<1>{value}\g<2>", text, flags=re.S)
    assert count == 1, f"main.xml changed: no entry {name}"
open(path, "w", encoding="utf-8").write(text)
PY

# The translations of a widget that is not installed are found in a data folder.
cp -r "${ROOT}/contents/locale/." "${WORK}/data/locale/"
cp -p "${XDG_CONFIG_HOME:-${HOME}/.config}/kdeglobals" "${WORK}/config/" 2>/dev/null || true
export XDG_DATA_DIRS="${WORK}/data:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
export XDG_CONFIG_HOME="${WORK}/config" XDG_DATA_HOME="${WORK}/home" XDG_CACHE_HOME="${WORK}/cache"
export LANGUAGE="${LANG_}" LANG="${LOCALE}" LC_ALL="${LOCALE}"
