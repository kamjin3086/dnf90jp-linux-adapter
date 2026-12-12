#!/usr/bin/env bash
# arad-web.sh — 1.7.6 网页登录版启动器（web/ARADServer.exe）的 Wine 包装
# 用法: arad-web.sh up|down|status|restart
# 运行方式三选一：
#   容器（推荐, Deck）：ARAD_CONTAINER=podman（镜像 dnf90jp-wine-env，见 README）
#   Flatpak Wine      ：WINE_CMD="flatpak run --command=wine org.winehq.Wine"
#   系统 Wine ≥10     ：默认（wine64 在 PATH）
set -u
ARAD_PREFIX=${ARAD_PREFIX:-$HOME/.wine-90jp}
CONTAINER=${ARAD_CONTAINER:-}
IMAGE=${ARAD_IMAGE:-localhost/dnf90jp-wine-env:latest}
SHARED=${ARAD_SHARED:-$HOME/.local/state/arad-web}
WINE=${WINE_CMD:-wine64}
WDIR="$ARAD_PREFIX/drive_c/webver/AradServer/启动器/web"
DBDIR="$ARAD_PREFIX/drive_c/webver/AradServer/数据库"
LOG=${ARAD_WEB_LOG:-/tmp/arad-web.log}

if [ -n "$CONTAINER" ]; then
  # 音频：容器默认没有任何音频设备，wine 在容器里拿不到声卡（游戏无声）。
  # 把宿主 PipeWire/Pulse 的 socket 和 /dev/snd 透进去，wine 走 winepulse / winealsa。
  AUDIO_RUNTIME="/run/user/$(id -u)"
  WRAP=(podman run --rm -i --name arad-web-srv --network=host
        -e DISPLAY -e WINEPREFIX -e WINEDLLOVERRIDES -e WINEDEBUG=+exec
        -e USER="${USER:-arad}" -e HOME="/home/${USER:-arad}"
        -e XDG_RUNTIME_DIR="$AUDIO_RUNTIME"
        -e PULSE_SERVER="unix:${AUDIO_RUNTIME}/pulse/native"
        -w "$WDIR" -v "$HOME:$HOME" -v "$SHARED:/arad-shared"
        -v /tmp/.X11-unix:/tmp/.X11-unix)
  [ -d "$AUDIO_RUNTIME/pulse" ] && WRAP+=(-v "${AUDIO_RUNTIME}/pulse:${AUDIO_RUNTIME}/pulse")
  [ -d /dev/snd ] && WRAP+=(--device /dev/snd)
  [ -d /dev/dri ] && WRAP+=(--device /dev/dri)
  [ -e /dev/ntsync ] && WRAP+=(--device /dev/ntsync)
else
  DISPLAY=${ARAD_DISPLAY:-$DISPLAY}
fi
export WINEPREFIX=$ARAD_PREFIX WINEDEBUG=-all ${DISPLAY:+DISPLAY}
# 默认禁用 wine 的 inetmib1/snmpapi：客户端用 SNMP 枚举网卡取 MAC，wine 自实现的 inetmib1
# 会把“第 0 行无 MAC”当字符串指针交给客户端 → 0xC0000005（客户端启动后 4~6 秒必崩）。
# 禁用后客户端走 GUID 兜底取 MAC。详见 docs/deck-validation.md 与 docs/web-launcher.md。
export WINEDLLOVERRIDES=${WINEDLLOVERRIDES:-mscoree,mshtml=;inetmib1=d;snmpapi=d}

pids(){ for n in "ARADServer.exe" "arad-control.ex" "arad-login.exe" "arad-game.exe" "arad_client_starter" "ARAD.exe"; do pgrep -x "$n" 2>/dev/null || pgrep -f "$n" 2>/dev/null; done | sort -u; }

up(){
  DISPLAY=${ARAD_DISPLAY:-${DISPLAY:-:0}} timeout 3 xdotool getdisplaygeometry >/dev/null 2>&1 || {
    Xvfb $DISPLAY -screen 0 1024x768x24 >/dev/null 2>&1 & sleep 1; }
  if podman ps -q -f name=arad-web-srv 2>/dev/null | grep -q . || \
     pgrep -x ARADServer.exe >/dev/null 2>&1 || pgrep -f "[A]RADServer.exe" | grep -q .; then
    echo "[arad-web] 已在运行"; status; return 0; fi
  cd "$WDIR" || { echo "[arad-web] 找不到 $WDIR"; exit 1; }
  if [ -n "$CONTAINER" ]; then
    mkdir -p "$SHARED"
    setsid nohup "${WRAP[@]}" "$IMAGE" sh -c "mkdir -p \"\$HOME\"; exec wine ARADServer.exe" > "$LOG" 2>&1 < /dev/null &
    # URL 捕获：容器内 ARADServer 用 ShellExecute 开浏览器；+exec 日志里有原始 URL（含 token）。
    # 后台轮询提取并交给宿主浏览器；同时把 URL 打到终端供手动打开。
    ( url=""
      for i in $(seq 1 90); do
        url=$(podman logs arad-web-srv 2>&1 | grep -aoE 'file=L"http://127\.0\.0\.1:[0-9]+/#[a-f0-9]+"' | head -1 | sed -E 's/file=L"(.*)"/\1/')
        [ -n "$url" ] && break
        sleep 2
      done
      if [ -n "$url" ]; then
        echo "[arad-web] 管理页: $url"
        xdg-open "$url" >/dev/null 2>&1 &
      else
        echo "[arad-web] 未自动捕获管理页 URL，请从 $LOG 手动查找"
      fi ) &
  else
    setsid nohup $WINE ARADServer.exe > "$LOG" 2>&1 < /dev/null &
  fi
  echo "[arad-web] 启动中——浏览器会自动打开管理页（token 在 URL 内）。"
  echo "[arad-web] 首次使用流程：确认授权文字 → 选择客户端目录 → 初始化 MOD → 启动服务 → 游戏自动启动。"
}
status(){
  echo "ARADServer: $( { podman ps -q -f name=arad-web-srv 2>/dev/null | grep -q . || pgrep -f '[A]RADServer.exe' >/dev/null; } && echo 运行中 || echo 未运行)"
  echo "login/game : $(ss -ltn 2>/dev/null | grep -cE ':7001 |:10010 ') 个端口在听"
  echo "游戏客户端 : $(pgrep -f '[A]RAD.exe' >/dev/null && echo 运行中 || echo 未运行)"
}
down(){
  [ -n "$CONTAINER" ] && podman stop -t 5 arad-web-srv >/dev/null 2>&1
  pkill -x arad-web-poll 2>/dev/null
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
