#!/usr/bin/env bash
# One QA session (skill qa-personas): a real Plasma desktop that nobody sees, with the widget and
# the wallpaper installed and the photo server of the demo (demo/server.py). Internal, never in a
# package.
#
#   bwrap: no network, no home, own D-Bus, own settings
#     ├─ demo/server.py   http://fotos.lan:2283
#     ├─ ksecretd         an open wallet, as after signing in to Plasma
#     └─ kwin_wayland --virtual ─► plasmashell
#                               └► qa_desk.py ◄─ WORKDIR/qa.sock ◄─ WORKDIR/qa (qactl.py)
#
#   scripts/qa-session.sh start WORKDIR [de|en] [--placed]   starts it in the background, several in
#                                                       parallel; --placed: the widget is on the
#                                                       desktop already, not set up
#   scripts/qa-session.sh stop WORKDIR                  ends it with all its processes
#
# WORKDIR gets the wrapper `qa` (./qa shot, ./qa click X Y, ..., ./qa stop), and keeps the pictures
# (shot-<n>.png), actions.log and log/ after the end. Settings and caches live in memory: Plasma
# syncs thousands of small files at its first start, which takes minutes on a slow disk.
#
# Packs the widget as committed. Needs bwrap, bsdtar, xdotool, Plasma, a GPU's render node (only to
# draw, no screen) and what demo/draw_photos.py needs.
set -euo pipefail
REPO="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"
READY_TRIES=600
MEMORY_BYTES=$((512 * 1024 * 1024))
ID=io.github.shrippen.immich-photo
source "$REPO/demo/session.sh"

usage() {
    sed -n '13,17p' "$0" >&2
    exit 2
}

[[ $# -ge 2 ]] || usage
COMMAND="$1"
WORK="$(realpath -m "$2")"
LANG_="${3:-de}"
PLACED="${4:-}"
[[ "$LANG_" =~ ^(de|en)$ && "$PLACED" =~ ^(--placed)?$ ]] || usage

# The pid of the session in WORKDIR, "" without one: only a process that names this folder.
session_pid() {
    local pid
    pid="$(cat "$WORK/pid" 2>/dev/null)" || return 0
    if [[ "$pid" =~ ^[0-9]+$ ]] && tr '\0' '\n' 2>/dev/null <"/proc/$pid/cmdline" | grep -qxF "$WORK"; then
        echo "$pid"
    fi
}

# A process and all its descendants.
family() {
    local child
    echo "$1"
    for child in $(pgrep -P "$1"); do
        family "$child"
    done
}

stop() {
    local pid inside
    pid="$(session_pid)"
    rm -f "$WORK/pid" "$WORK/ready" "$WORK/qa.sock"
    [[ -n "$pid" ]] || return 0
    mapfile -t inside < <(family "$pid")
    end_session "$pid"
    # The jail is a session of its own and takes a moment longer.
    while ps -p "$(IFS=,; echo "${inside[*]}")" >/dev/null; do
        sleep 0.1
    done
}

# Lays out what the session reads: pictures and both packages.
prepare() {
    rm -rf "$WORK/app" "$WORK/log"
    mkdir -p "$WORK/app/plasmoids/$ID-widget" "$WORK/app/wallpapers/$ID-wallpaper" "$WORK/log"
    python3 "$REPO/demo/draw_photos.py" "$WORK/app/pictures"
    # One session at a time: each packs into the same files in dist/.
    (
        flock 9
        bsdtar -xf "$("$REPO/scripts/package-plasmoid.sh")" -C "$WORK/app/plasmoids/$ID-widget"
        bsdtar -xf "$("$REPO/scripts/package-wallpaper.py")" -C "$WORK/app/wallpapers/$ID-wallpaper"
    ) 9<"$REPO/scripts/qa-session.sh"
    printf '127.0.0.1 localhost fotos.lan\n' >"$WORK/app/hosts"

    cat >"$WORK/qa" <<WRAPPER
#!/usr/bin/env bash
[[ "\${1:-}" != stop ]] || exec "$REPO/scripts/qa-session.sh" stop "$WORK"
exec python3 -B "$REPO/scripts/qactl.py" "$WORK" "\$@"
WRAPPER
    chmod +x "$WORK/qa"
}

# The jail, built up from nothing: programs and a few settings of the system, read only; of the
# user's files only WORKDIR, and of this repository only the demo and the scripts.
jail_args() {
    local entry
    JAIL=(--unshare-user --unshare-ipc --unshare-pid --unshare-net --unshare-uts --die-with-parent
          --new-session --ro-bind /usr /usr --ro-bind /sys /sys --proc /proc --dev /dev
          --tmpfs /tmp --perms 1777 --dir /tmp/.X11-unix --tmpfs /run --tmpfs /var/tmp)
    for entry in bin sbin lib lib64; do
        JAIL+=(--symlink "usr/$(basename "$(readlink -f "/$entry")")" "/$entry")
    done
    for entry in ld.so.cache ld.so.conf ld.so.conf.d fonts passwd group nsswitch.conf localtime \
                 machine-id os-release dbus-1 xdg drirc.d locale.conf glvnd egl; do
        [[ ! -e "/etc/$entry" ]] || JAIL+=(--ro-bind "/etc/$entry" "/etc/$entry")
    done
    for entry in /dev/dri/renderD* /dev/nvidia[0-9]* /dev/nvidiactl /dev/nvidia-modeset; do
        [[ ! -c "$entry" ]] || JAIL+=(--dev-bind "$entry" "$entry")
    done
    # The calendar of the clock would start a whole mail service.
    entry=/usr/share/dbus-1/services/org.freedesktop.Akonadi.Control.service
    [[ ! -e "$entry" ]] || JAIL+=(--ro-bind /dev/null "$entry")

    JAIL+=(--ro-bind "$WORK/app/hosts" /etc/hosts --ro-bind "$REPO/demo" /app/demo
           --ro-bind "$REPO/scripts" /app/scripts --ro-bind "$WORK/app" /app/files
           --size "$MEMORY_BYTES" --tmpfs /home --bind "$WORK" /work --chdir /home)
}

start() {
    local locale=de_DE.UTF-8 tries=$READY_TRIES pid
    [[ "$LANG_" == de ]] || locale=en_GB.UTF-8
    if [[ -n "$(session_pid)" ]]; then
        echo "qa-session: a session already runs in $WORK" >&2
        exit 2
    fi
    mkdir -p "$WORK"
    rm -f "$WORK/ready" "$WORK/qa.sock"
    prepare
    jail_args

    # The jail ends with its parent, the bash whose pid is kept here.
    setsid bash -c '"$@"; exit' qa-session bwrap "${JAIL[@]}" env -i PATH=/usr/bin HOME=/home/user \
        LANG="$locale" LANGUAGE="$LANG_" QA_LANG="$LANG_" QA_TODAY="$(date +%F)" QA_PLACED="$PLACED" \
        bash /app/scripts/qa-desktop.sh >"$WORK/log/session.log" 2>&1 </dev/null &
    pid=$!
    echo "$pid" >"$WORK/pid"

    while [[ ! -e "$WORK/ready" ]]; do
        if ! kill -0 "$pid" 2>/dev/null || ((tries-- == 0)); then
            echo "qa-session: Plasma did not start, see $WORK/log" >&2
            stop
            exit 1
        fi
        sleep 0.1
    done
    echo "$WORK"
}

case "$COMMAND" in
    start) start ;;
    stop) stop ;;
    *) usage ;;
esac
