#!/usr/bin/env bash
# 把桌面快捷方式装到 ~/Desktop（桌面模式双击 → 打开管理页）
set -eu
REPO=$(cd "$(dirname "$0")/.." && pwd)
SRC="$REPO/deck/DNF90JP-管理页.desktop"
DST="$HOME/Desktop/DNF90JP-管理页.desktop"

mkdir -p "$HOME/Desktop"
sed "s#^Exec=.*#Exec=$REPO/deck/dnf-start.sh --web#" "$SRC" >"$DST"
chmod +x "$DST"

# KDE Plasma：标记为可信，双击才直接运行（否则会弹"是否运行"）
if command -v kwriteconfig6 >/dev/null 2>&1; then
    kioclient6 move "$DST" "$DST" >/dev/null 2>&1 || true
fi

echo "已安装: $DST"
echo "（若双击时提示\"不受信任\"，右键 → 属性 → 允许作为程序执行，或点一次\"信任并启动\"）"
