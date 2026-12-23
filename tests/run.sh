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

# Wait until the server takes connections.
for ((i = 0; i < READY_TRIES; i++)); do
    if (exec 3<>/dev/tcp/127.0.0.1/18283) 2>/dev/null; then
        break
    fi
    sleep 0.1
done

QT_QPA_PLATFORM="${QT_QPA_PLATFORM:-offscreen}" "$RUNNER" -input tests/unit
