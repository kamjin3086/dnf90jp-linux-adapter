#!/usr/bin/env bash
# Build the 32-bit x86 collector DLL for the 90JP 1.8.1 MOD package.
# Usage: bash vibration/dll/build.sh   (I686_GCC overrides the compiler)
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"

GCC="${I686_GCC:-i686-w64-mingw32-gcc}"
if ! command -v "$GCC" >/dev/null 2>&1; then
    echo "ERROR: 32-bit MinGW compiler not found: $GCC" >&2
    echo "Install mingw32-gcc (Fedora) or mingw-w64-i686-gcc, or set I686_GCC." >&2
    exit 1
fi

SRC="$SCRIPT_DIR/src"
DIST="$REPO_ROOT/vibration/dist"
OUT="$DIST/DfoVibrationDeck.dll"
mkdir -p "$DIST"

echo "Using compiler: $GCC"
"$GCC" -m32 -O2 -ffreestanding -fno-builtin -fno-stack-protector \
    -Wall -Wextra -Wno-unused-parameter -nostdlib \
    -Wl,--entry=_DllMain@12 -shared \
    -o "$OUT" \
    "$SRC/dfovib.c" "$SRC/hooks.c" "$SRC/hooks_asm.s" "$SRC/transport_udp.c" \
    -I"$SRC" -lws2_32 -luser32 -lkernel32

echo "BUILD OK: $OUT"
