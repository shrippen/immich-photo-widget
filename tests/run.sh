#!/usr/bin/env bash
# Runs all tests: package checks (Python), then the QML tests against the fake Immich server.
# QMLTESTRUNNER names another runner, e.g. QMLTESTRUNNER=/opt/qt/bin/qmltestrunner tests/run.sh
set -euo pipefail
cd "$(dirname "$0")/.."

RUNNER="${QMLTESTRUNNER:-/usr/lib/qt6/bin/qmltestrunner}"
READY_TRIES=50

python3 -m unittest discover -s tests

# The widget's database of the tests, never the user's.
XDG_DATA_HOME="$(mktemp -d)"
export XDG_DATA_HOME

python3 tests/fake_immich.py &
SERVER=$!
trap 'kill "$SERVER"; rm -rf "$XDG_DATA_HOME"' EXIT

sleep 0.3
if ! kill -0 "$SERVER" 2>/dev/null; then
    echo "The fake server did not start: is port 18283 in use?" >&2
    trap - EXIT
    rm -rf "$XDG_DATA_HOME"
    exit 1
fi

# Wait until the server takes connections.
for ((i = 0; i < READY_TRIES; i++)); do
    if (exec 3<>/dev/tcp/127.0.0.1/18283) 2>/dev/null; then
        break
    fi
    sleep 0.1
done

QT_QPA_PLATFORM="${QT_QPA_PLATFORM:-offscreen}" "$RUNNER" -import tests/stubs -input tests/unit

# East of UTC the day of the computer is not the one of UTC just after midnight.
TZ="LOCAL-14" QT_QPA_PLATFORM="${QT_QPA_PLATFORM:-offscreen}" "$RUNNER" -import tests/stubs \
    -input tests/unit/tst_onThisDay.qml OnThisDay::test_localDay

# Months and times as the system writes them, once for each locale. Qt brings the locales itself,
# the system needs none of them.
for locale in en_US de_DE pl_PL ru_RU ja_JP; do
    env -u LC_ALL -u LC_TIME -u LC_NUMERIC LANG="$locale.UTF-8" LC_CTYPE=C.UTF-8 \
        QT_QPA_PLATFORM="${QT_QPA_PLATFORM:-offscreen}" "$RUNNER" -import tests/stubs -input tests/locales
done

# Right to left, as with an Arabic system.
QT_QPA_PLATFORM="${QT_QPA_PLATFORM:-offscreen}" "$RUNNER" -import tests/stubs -input tests/mirrored -reverse

# The wallpaper shares files with the widget: its tests run against the package laid out.
python3 -B scripts/package-wallpaper.py --stage build/wallpaper
python3 -B tests/wallpaper/expected.py build/expected.js
# English, whatever the language of the computer: the tests name its texts.
env -u LC_ALL LANGUAGE=en LANG=en_US.UTF-8 QT_QPA_PLATFORM="${QT_QPA_PLATFORM:-offscreen}" \
    "$RUNNER" -import tests/stubs -input tests/wallpaper

# The large view opens on the widget's screen: only offscreen can be given two of them.
QT_QPA_PLATFORM="offscreen:configfile=$PWD/tests/screens/two.json" "$RUNNER" -import tests/stubs -input tests/screens
