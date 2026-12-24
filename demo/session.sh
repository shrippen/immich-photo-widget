# Ends a hidden session for demo/shots.sh.

# end_session <pid of setsid>: ends the session and waits until its last process is gone. KWin
# outlives its parent for a moment and still writes into the folder that is deleted next.
end_session() {
    local tries=100
    kill "$1" 2>/dev/null || true
    while pgrep -s "$1" >/dev/null && ((tries-- > 0)); do
        sleep 0.1
    done
    pkill -KILL -s "$1" || true
    wait "$1" 2>/dev/null || true
}
