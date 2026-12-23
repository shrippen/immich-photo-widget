#!/bin/sh
# Keeps the Immich API key in the system's key store (Secret Service, KWallet on KDE).
#
#   IMMICH_KEY=... keystore.sh store <server>    keeps the key from the environment
#   keystore.sh load <server>                    prints the key; exit 1 when there is none
#
# One entry per server, e.g. "https://photos.example.org".

set -eu

SERVICE="io.github.shrippen.immich-photo-widget"
SERVER="${2:?server missing}"

if ! command -v secret-tool >/dev/null 2>&1; then
    echo "secret-tool (libsecret) is not installed" >&2
    exit 127
fi

case "$1" in
    load)
        exec secret-tool lookup service "$SERVICE" server "$SERVER"
        ;;
    store)
        printf %s "${IMMICH_KEY:?key missing}" \
            | secret-tool store --label="Immich Photo Widget ($SERVER)" service "$SERVICE" server "$SERVER"
        ;;
    *)
        echo "usage: $0 {load|store} <server>" >&2
        exit 64
        ;;
esac
