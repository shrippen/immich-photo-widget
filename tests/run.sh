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

# The large view opens on the widget's screen: only offscreen can be given two of them.
QT_QPA_PLATFORM="offscreen:configfile=$PWD/tests/screens/two.json" "$RUNNER" -import tests/stubs -input tests/screens
