#!/usr/bin/env bash
# Packs the widget into one file to install: dist/<id>-<version>.plasmoid
# Only what Plasma reads goes in: metadata.json, contents, LICENSE.
set -euo pipefail
cd "$(dirname "$0")/.."

field() {
    python3 -c 'import json,sys; print(json.load(open("metadata.json"))["KPlugin"][sys.argv[1]])' "$1"
}
OUT="$PWD/dist/$(field Id)-$(field Version).plasmoid"

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
cp -r metadata.json contents LICENSE "$STAGE"

# The widget asks nobody but the photo server: Kante's search for updates stays out.
KANTE="$STAGE/contents/ui/Kante"
rm "$KANTE/KanteUpdateCheck.qml"
sed -i '/^KanteUpdateCheck /d' "$KANTE/qmldir"
if grep -rl KanteUpdateCheck "$STAGE" >&2; then
    echo "package-plasmoid: still asks for updates (files above)" >&2
    exit 1
fi

mkdir -p dist
rm -f "$OUT"
(cd "$STAGE" && zip -qr "$OUT" metadata.json contents LICENSE)
echo "$OUT"
