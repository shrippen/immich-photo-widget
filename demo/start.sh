#!/usr/bin/env bash
# Opens the widget in plasmoidviewer with the made-up photos of the demo world.
#   demo/start.sh [de|en]
set -euo pipefail
source "$(dirname "$0")/common.sh"
plasmoidviewer -a "${PACKAGE}" -f planar -s 640x480
