#!/usr/bin/env bash
# Build the DLL and assemble the 1.8.1 MOD ZIP.
# Usage: bash vibration/dll/pack-mod.sh   (VIB_SKIP_BUILD=1 skips build.sh)
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"

DIST="$REPO_ROOT/vibration/dist"
DLL="$DIST/DfoVibrationDeck.dll"
ZIP="$DIST/deck-vibration-0.1.0.zip"
MOD_ROOT="$REPO_ROOT/vibration/mod"

if [ "${VIB_SKIP_BUILD:-0}" != "1" ]; then
    bash "$SCRIPT_DIR/build.sh"
fi
if [ ! -f "$DLL" ]; then
    echo "ERROR: DLL not found: $DLL (run build.sh first)" >&2
    exit 1
fi

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT

mkdir -p "$STAGE/collector/DLL"
cp "$MOD_ROOT/version.json" "$STAGE/version.json"
cp "$MOD_ROOT/collector/version.json" "$STAGE/collector/version.json"
cp "$DLL" "$STAGE/collector/DLL/DfoVibrationDeck.dll"

rm -f "$ZIP"
(cd "$STAGE" && zip -qr "$ZIP" version.json collector/version.json collector/DLL/DfoVibrationDeck.dll)

echo "MOD ZIP: $ZIP"
unzip -l "$ZIP"
