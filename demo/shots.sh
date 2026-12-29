#!/usr/bin/env bash
# Screenshots for the landing page, for demo/tools/screenshots.py in shrippen.github.io: takes the
# shots of demo/shots.json unseen (offscreen) and writes $SHOT_DIR/<name>.png.
#   demo/shots.sh [de|en]      SHOT_TIMEOUT=300: more seconds on a busy computer
set -euo pipefail
OUT="${SHOT_DIR:-$(cd "$(dirname "$0")/.." && pwd)/dist/shots}"
source "$(dirname "$0")/common.sh"
source "$(dirname "$0")/session.sh"
mkdir -p "${OUT}"

UI="${PACKAGE}/contents/ui"
cp "${ROOT}/demo/DemoShots.qml" "${ROOT}/wallpaper/contents/ui/WallpaperPhotos.qml" "${UI}/"
python3 - "${ROOT}/demo/shots.json" "${UI}" "${OUT}" "${SERVER}" "${PICTURES}/wallpaper.png" <<'PY'
import json, pathlib, sys
shots, ui, folder, server, wallpaper = sys.argv[1:]
plan = {"shots": json.loads(pathlib.Path(shots).read_text())["shots"], "folder": folder, "server": server,
        "wallpaper": "file://" + wallpaper, "scale": 2}
pathlib.Path(ui, "DemoPlan.js").write_text(".pragma library\nvar plan = " + json.dumps(plan) + ";\n")
main = pathlib.Path(ui, "main.qml")
text = main.read_text(encoding="utf-8")
end = text.rindex("}")
main.write_text(text[:end] + "\n    DemoShots {}\n}\n", encoding="utf-8")
PY

# A KWin of its own without a screen, on a D-Bus of its own: only with OpenGL the photos get their
# round corners, which Qt's "offscreen" does not have.
LOG="${WORK}/viewer.log"
mkdir -m 700 "${WORK}/run"
XDG_RUNTIME_DIR="${WORK}/run" QT_QPA_PLATFORMTHEME=kde QT_LOGGING_TO_CONSOLE=1 QT_FORCE_STDERR_LOGGING=1 \
    setsid timeout --kill-after=3 "${SHOT_TIMEOUT:-90}" dbus-run-session -- \
    kwin_wayland --virtual --width 1920 --height 1200 --no-lockscreen --exit-with-session \
    "env QT_QPA_PLATFORM=wayland plasmoidviewer -a ${PACKAGE} -f planar -s 640x480" >"${LOG}" 2>&1 &
SESSION=$!

# KWin stays when the viewer is gone: ended from here, once the last picture is saved.
while kill -0 "${SESSION}" 2>/dev/null && ! grep -qE "DEMO_SHOTS_DONE|DEMO_SHOT_FAILED" "${LOG}"; do
    sleep 0.5
done
end_session "${SESSION}"
grep -o "DEMO_SHOT.*" "${LOG}" || true
if ! grep -q "DEMO_SHOTS_DONE" "${LOG}"; then
    echo "The screenshots did not finish:" >&2
    tail -40 "${LOG}" >&2
    exit 1
fi
