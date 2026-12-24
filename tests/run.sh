#!/usr/bin/env bash
# Runs all tests: package checks (Python), then the QML tests against the fake Immich server.
# QMLTESTRUNNER names another runner, e.g. QMLTESTRUNNER=/opt/qt/bin/qmltestrunner tests/run.sh
set -euo pipefail
cd "$(dirname "$0")/.."

RUNNER="${QMLTESTRUNNER:-/usr/lib/qt6/bin/qmltestrunner}"
READY_TRIES=50

python3 -m unittest discover -s tests

python3 tests/fake_immich.py &
SERVER=$!
trap 'kill "$SERVER"' EXIT

sleep 0.3
if ! kill -0 "$SERVER" 2>/dev/null; then
    echo "The fake server did not start: is port 18283 in use?" >&2
    trap - EXIT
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

# The large view opens on the widget's screen: only offscreen can be given two of them.
QT_QPA_PLATFORM="offscreen:configfile=$PWD/tests/screens/two.json" "$RUNNER" -import tests/stubs -input tests/screens
