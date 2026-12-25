#!/usr/bin/env bash
# Runs the files of tests/unit side by side: most of their time is waiting.
# Each free job takes the next file. TEST_JOBS=1 tests/unit.sh runs one at a time.
#
#   queue of files -> job 0: copy of the sources, port 18300, fake server + runner
#                  -> job 1: copy of the sources, port 18301, fake server + runner
#                  -> ...
# The tests have the port written into them, hence a copy per job with its own.
set -euo pipefail
cd "$(dirname "$0")/.."

export RUNNER="${QMLTESTRUNNER:-/usr/lib/qt6/bin/qmltestrunner}"
export QT_QPA_PLATFORM="${QT_QPA_PLATFORM:-offscreen}"
export SOURCE_PORT=18283
export FIRST_PORT=18300
export READY_TRIES=50
# A file that hangs ends here, with its output; the longest one takes about a minute.
export FILE_SECONDS=300
JOBS="${TEST_JOBS:-$(nproc)}"

WORK="$(mktemp -d)"
export WORK
trap 'rm -rf "$WORK"' EXIT

for ((job = 0; job < JOBS; job++)); do
    mkdir "$WORK/$job"
    cp -r contents demo tests translate "$WORK/$job"
    grep -rl "$SOURCE_PORT" "$WORK/$job/tests" | xargs sed -i "s/$SOURCE_PORT/$((FIRST_PORT + job))/g"
done

# Ends the processes and waits until they are gone.
stop_all() {
    kill "$@" 2>/dev/null || true
    wait "$@" 2>/dev/null || true
}

# One file with a fresh server and database, in the copy of the job that took it.
# Fails with status 1 alone: xargs would drop the rest of the queue after 255.
run_file() {
    local file="$1" root="$WORK/$SLOT" port=$((FIRST_PORT + SLOT))
    local log="$WORK/${file##*/}.log" status=0 server runner="" i

    : >"$log"

    # A server already there would answer in place of ours.
    if (exec 3<>"/dev/tcp/127.0.0.1/$port") 2>/dev/null; then
        echo "FAILED $file: port $port is in use" | tee -a "$WORK/failed"
        return 1
    fi

    python3 -B "$root/tests/fake_immich.py" >>"$log" 2>&1 &
    server=$!
    # Written in now: at the exit the function's variables are gone. Waits for the server:
    # the next file takes its port. Ctrl+C is not left to the server and runner: a process
    # in the background may not get it.
    trap "stop_all $server" EXIT
    trap 'exit 130' INT TERM

    for ((i = 0; i < READY_TRIES; i++)); do
        if ! kill -0 "$server" 2>/dev/null || (exec 3<>"/dev/tcp/127.0.0.1/$port") 2>/dev/null; then
            break
        fi
        sleep 0.1
    done
    if ! kill -0 "$server" 2>/dev/null || ((i == READY_TRIES)); then
        cat "$log"
        echo "FAILED $file: the fake server did not start" | tee -a "$WORK/failed"
        return 1
    fi

    # The widget's database of the tests, never the user's.
    XDG_DATA_HOME="$(mktemp -d -p "$root")" XDG_CACHE_HOME="$root/cache" \
        timeout "$FILE_SECONDS" "$RUNNER" -import "$root/tests/stubs" -input "$root/$file" >>"$log" 2>&1 &
    runner=$!
    trap "stop_all $server $runner" EXIT
    wait "$runner" || status=$?

    # No totals: the runner ended before its last test.
    if ((status == 0)) && ! grep -q '^Totals:' "$log"; then
        status=1
    fi

    # One file's output at a time.
    flock "$WORK/print" cat "$log"
    if ((status != 0)); then
        echo "FAILED $file: exit status $status" | tee -a "$WORK/failed"
        return 1
    fi
}
export -f run_file stop_all

status=0
printf '%s\n' tests/unit/tst_*.qml |
    xargs -P "$JOBS" -I{} --process-slot-var=SLOT bash -c 'set -euo pipefail; run_file "$1"' _ {} || status=1

awk '/^Totals:/ { passed += $2; failed += $4; skipped += $6 }
     END { printf "Unit totals: %d passed, %d failed, %d skipped\n", passed, failed, skipped }' "$WORK"/*.log

# The failures again, at the end of a long output.
if [[ -f "$WORK/failed" ]]; then
    cat "$WORK/failed" >&2
    grep -h -A2 '^FAIL!\|^QFATAL\|Received signal' "$WORK"/*.log >&2 || true
fi
exit "$status"
