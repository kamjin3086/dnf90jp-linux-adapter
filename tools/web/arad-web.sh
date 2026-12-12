#!/usr/bin/env bash
# arad-web.sh — 1.7.6 网页登录版启动器（web/ARADServer.exe）的 Wine 包装
# 用法: arad-web.sh up|down|status
set -u
ARAD_PREFIX=${ARAD_PREFIX:-$HOME/.wine-90jp}
WINE=${WINE_CMD:-wine64}                       # Deck Flatpak: WINE_CMD="flatpak run --command=wine org.winehq.Wine"
DISPLAY=${ARAD_DISPLAY:-$DISPLAY}
WDIR="$ARAD_PREFIX/drive_c/webver/AradServer/启动器/web"
DBDIR="$ARAD_PREFIX/drive_c/webver/AradServer/数据库"
LOG=${ARAD_WEB_LOG:-/tmp/arad-web.log}
export WINEPREFIX=$ARAD_PREFIX WINEDEBUG=-all DISPLAY
export WINEDLLOVERRIDES=${WINEDLLOVERRIDES:-mscoree,mshtml=}

pids(){ for n in "ARADServer.exe" "arad-control.ex" "arad-login.exe" "arad-game.exe" "arad_client_starter" "ARAD.exe"; do pgrep -x "$n" 2>/dev/null || pgrep -f "$n" 2>/dev/null; done | sort -u; }

up(){
  DISPLAY=$DISPLAY timeout 3 xdotool getdisplaygeometry >/dev/null 2>&1 || {
    Xvfb $DISPLAY -screen 0 1024x768x24 >/dev/null 2>&1 & sleep 1; }
  if pgrep -x ARADServer.exe >/dev/null 2>&1 || pgrep -f "[A]RADServer.exe" | grep -q .; then
    echo "[arad-web] 已在运行"; status; return 0; fi
  cd "$WDIR" || { echo "[arad-web] 找不到 $WDIR"; exit 1; }
  setsid nohup $WINE ARADServer.exe > "$LOG" 2>&1 < /dev/null &
  echo "[arad-web] 启动中——浏览器会自动打开管理页（token 在 URL 内）。"
  echo "[arad-web] 首次使用流程：确认授权文字 → 选择客户端目录 → 初始化 MOD → 启动服务 → 游戏自动启动。"
}
status(){
  echo "ARADServer: $(pgrep -f '[A]RADServer.exe' >/dev/null && echo 运行中 || echo 未运行)"
  echo "login/game : $(ss -ltn 2>/dev/null | grep -cE ':7001 |:10010 ') 个端口在听"
  echo "游戏客户端 : $(pgrep -f '[A]RAD.exe' >/dev/null && echo 运行中 || echo 未运行)"
}
down(){
  for p in $(pids); do kill "$p" 2>/dev/null; done
  sleep 3
  for p in $(pids); do kill -9 "$p" 2>/dev/null; done
  python3 - "$DBDIR/arad.sqlite3" <<'EOF'
import sqlite3,sys
try:
    c=sqlite3.connect(sys.argv[1]); c.execute("PRAGMA wal_checkpoint(TRUNCATE)"); c.close()
    print("[arad-web] 存档已 checkpoint")
except Exception as e:
    print("[arad-web] checkpoint 跳过:", e)
EOF
  echo "[arad-web] 已停止"
}
case "${1:-}" in
  up) up;; down) down;; status) status;; restart) down; sleep 2; up;;
  *) echo "usage: $0 up|down|status|restart"; exit 2;;
esac
