#!/usr/bin/env bash
# The inside of a QA session: started by qa-session.sh in its jail, never by hand.
set -euo pipefail
LOG=/work/log
SIZE=(1440 900)
BUS_TRIES=100

if [[ "${1:-}" != --in-kwin ]]; then
    export XDG_RUNTIME_DIR=/home/run XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
    export XDG_CACHE_HOME="$HOME/.cache" XDG_CURRENT_DESKTOP=KDE KDE_FULL_SESSION=true KDE_SESSION_VERSION=6
    export XDG_SESSION_TYPE=wayland QT_FORCE_STDERR_LOGGING=1 QT_LINUX_ACCESSIBILITY_ALWAYS_ON=1
    # No sound.
    export PULSE_SERVER=unix:/nonexistent SDL_AUDIODRIVER=dummy
    mkdir -p "$XDG_CONFIG_HOME" "$XDG_DATA_HOME/plasma" "$XDG_CACHE_HOME"
    mkdir -m 700 "$XDG_RUNTIME_DIR"
    cp -r /app/files/plasmoids /app/files/wallpapers "$XDG_DATA_HOME/plasma/"

    # Plasma as it comes, with a German keyboard, no welcome window, and mouse and keys from
    # xdotool without a question.
    printf '[KDE]\nLookAndFeelPackage=org.kde.breeze.desktop\n' >"$XDG_CONFIG_HOME/kdeglobals"
    printf '[Layout]\nUse=true\nLayoutList=de\n' >"$XDG_CONFIG_HOME/kxkbrc"
    printf '[Xwayland]\nXwaylandEisNoPrompt=true\n' >"$XDG_CONFIG_HOME/kwinrc"
    printf '[General]\nLastSeenVersion=99.0.0\n' >"$XDG_CONFIG_HOME/plasma-welcomerc"
    printf '[Wallet]\nFirst Use=false\nEnabled=true\n' >"$XDG_CONFIG_HOME/kwalletrc"

    export KWIN_WAYLAND_NO_PERMISSION_CHECKS=1 KWIN_SCREENSHOT_NO_PERMISSION_CHECKS=1
    exec dbus-run-session -- kwin_wayland --virtual --width "${SIZE[0]}" --height "${SIZE[1]}" \
        --no-lockscreen --xwayland --exit-with-session "bash /app/scripts/qa-desktop.sh --in-kwin" \
        >"$LOG/kwin.log" 2>&1
fi

export QT_QPA_PLATFORM=wayland

# The accessibility bus and its registry, not by activation: that asks for systemd.
dbus-daemon --config-file=/usr/share/defaults/at-spi2/accessibility.conf --nofork \
    --address="unix:dir=$XDG_RUNTIME_DIR" --print-address=3 3>"$XDG_RUNTIME_DIR/a11y" >"$LOG/a11y.log" 2>&1 &
for ((i = 0; i < BUS_TRIES; i++)); do
    [[ ! -s "$XDG_RUNTIME_DIR/a11y" ]] || break
    sleep 0.1
done
AT_SPI_BUS_ADDRESS="$(head -1 "$XDG_RUNTIME_DIR/a11y")"
export AT_SPI_BUS_ADDRESS
dbus-update-activation-environment --all
/usr/lib/at-spi2-registryd >"$LOG/registry.log" 2>&1 &

kbuildsycoca6 >"$LOG/sycoca.log" 2>&1
plasmashell --no-respawn >"$LOG/plasmashell.log" 2>&1 &
exec python3 -B /app/scripts/qa_desk.py >"$LOG/desk.log" 2>&1
