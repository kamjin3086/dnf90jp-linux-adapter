#!/usr/bin/env bash
# arad.sh — 90JP 1.7.6 单机 Linux/Wine 无头启动器（G2 固化版）
# 用法: arad.sh up|down|status|restart [up]
set -u

# ───── 配置（可用环境变量覆盖）─────
ARAD=${ARAD:-$HOME/Downloads/90jp-dnf/.proton-probe/g2}
PREFIX=${ARAD_PREFIX:-$ARAD/pfx}
WIN_ROOT=${ARAD_WIN_ROOT:-'C:\dnf'}                      # drive_c/dnf
CLIENT_DIR=${ARAD_CLIENT_DIR:-'C:\Users\alt\Desktop\Games\dnf-90jp\DNF_JP_90_Full'}
SERVER_ROOT="$WIN_ROOT\\启动器\\server"
STATE_DIR="$WIN_ROOT\\数据库\\state\\launcher"
WINEDIR="$PREFIX/drive_c/dnf/启动器"
DB_POSIX="$PREFIX/drive_c/dnf/数据库"
NC="$DB_POSIX/state/launcher/native-control.json"
LOG=${ARAD_LOG:-/tmp/arad-ctl.log}
ENVF=${ARAD_ENVF:-/tmp/arad.env}
DISPLAY=${ARAD_DISPLAY:-:79}
export WINEPREFIX=$PREFIX WINEDEBUG=-all DISPLAY
export WINEDLLOVERRIDES=${WINEDLLOVERRIDES:-mscoree,mshtml=}
SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
DPAPI_TOOL=${ARAD_DPAPI_TOOL:-$SCRIPT_DIR/../wine_dpapi_decrypt.py}
# 自定义 wine 命令（如 Deck 上 flatpak wine：WINE_CMD="flatpak run --command=wine org.winehq.Wine"）
WINE=${WINE_CMD:-wine64}

C(){ curl -sk -m "${T:-30}" "$@"; }
log(){ echo "[arad] $*"; }

tokens(){
  local d; d=$(python3 "$DPAPI_TOOL" "$NC" 2>/dev/null) || return 1
  LT=$(echo "$d"|python3 -c "import json,sys;print(json.load(sys.stdin)['launcher'])")
  GT=$(echo "$d"|python3 -c "import json,sys;print(json.load(sys.stdin)['gm'])")
  [ -n "$LT" ] && [ -n "$GT" ] || return 1
}
hdr(){ local t=$1 r=$2; echo "-H"; echo "Authorization: Bearer $t"; echo "-H"; echo "X-ARAD-Desktop-Role: $r"; }
ensure_xvfb(){ pgrep -f "[X]vfb $DISPLAY" >/dev/null || { Xvfb $DISPLAY -screen 0 1024x768x24 >/dev/null 2>&1 & sleep 1; }; }

ctl_pid(){ pgrep -f "[a]rad-control.exe -native" | tail -1; }

start_ctl(){
  if [ -n "$(ctl_pid)" ] && tokens; then
    EP=$(grep -oE "https://127.0.0.1:[0-9]+" "$LOG" 2>/dev/null | head -1)
    curl -sk -m 5 "$EP" -o /dev/null 2>/dev/null && { arm_presence; return 0; }
  fi
  pkill -f "[a]rad-control.exe -native" 2>/dev/null; pkill -f "[u]i/presence" 2>/dev/null; sleep 1
  ( cd "$WINEDIR" && setsid nohup $WINE arad-control.exe -native=false \
      -root "$SERVER_ROOT" -state-dir "$STATE_DIR" > "$LOG" 2>&1 < /dev/null & )
  for i in $(seq 1 40); do
    EP=$(grep -oE "https://127.0.0.1:[0-9]+" "$LOG" | head -1); [ -n "${EP:-}" ] && break; sleep 1
  done
  [ -z "${EP:-}" ] && { log "control 未能启动"; tail -5 "$LOG"; return 1; }
  sleep 2; tokens || return 1
  cat > "$ENVF" <<EOF
export ARAD_EP=$EP
export ARAD_LT=$LT
export ARAD_GT=$GT
EOF
  arm_presence; log "control $EP ok"
}
arm_presence(){
  pkill -f "[u]i/presence" 2>/dev/null; sleep 0.3
  setsid nohup bash -c "while :; do curl -skN -m 3600 '$EP/api/v1/ui/presence' -H 'Authorization: Bearer $LT' -H 'X-ARAD-Desktop-Role: launcher' >/dev/null 2>&1; sleep 1; done" >/dev/null 2>&1 < /dev/null &
}
load_env(){ source "$ENVF"; EP=$ARAD_EP; LT=$ARAD_LT; GT=$ARAD_GT; }
L(){ local m=$1 p=$2 b=${3-}; local tm=${4:-60}; local a=(-sk -m "$tm" "$EP$p" -H "Authorization: Bearer $LT" -H "X-ARAD-Desktop-Role: launcher" -H "Content-Type: application/json"); [ "$m" != GET ] && a+=(-X "$m"); [ -n "$b" ] && [ "$m" != GET ] && a+=(-d "$b"); curl "${a[@]}"; }
G(){ local m=$1 p=$2 b=${3-}; local a=(-sk -m 60 "$EP$p" -H "Authorization: Bearer $GT" -H "X-ARAD-Desktop-Role: gm" -H "Content-Type: application/json"); [ "$m" != GET ] && a+=(-X "$m"); [ -n "$b" ] && [ "$m" != GET ] && a+=(-d "$b"); curl "${a[@]}"; }

sess(){ L GET /api/v1/session '' 10 2>/dev/null; }
client_running(){ sess | python3 -c "import json,sys;print(int(json.load(sys.stdin)['status']['client']['running']))" 2>/dev/null || echo 0; }
services_running(){ sess | python3 -c "import json,sys;d=json.load(sys.stdin)['status'];print(int(d['login']['running'] and d['game']['running']))" 2>/dev/null || echo 0; }

ensure_mods(){
  local rev; rev=$(G POST /api/v1/mods/unified/rescan '{}' | python3 -c "import json,sys;print(json.load(sys.stdin).get('revision',''))" 2>/dev/null)
  [ -z "$rev" ] && { log "rescan 失败"; return 1; }
  local body
  body=$(G GET /api/v1/mods/unified | python3 -c "
import json,sys
d=json.load(sys.stdin)
colls=[{'id':c['id'],'modules':[{'id':m['id'],'selected':bool(m.get('selected'))} for m in c.get('modules',[])]} for c in d['collections']]
print(json.dumps({'revision':d['revision'],'collections':colls}))")
  G PUT /api/v1/mods/unified/selection "$body" >/dev/null
  local pf tr
  pf=$(L POST /api/v1/mods/unified/preflight '{}'); tr=$(echo "$pf" | python3 -c "import json,sys;print(json.load(sys.stdin).get('target_revision',''))" 2>/dev/null)
  if [ -z "$tr" ]; then log "preflight 无 target_revision，按需要构建处理: $(echo $pf|head -c 120)"; fi
  if [ -z "$tr" ] || ! grep -rl "input_key.\{0,3\}$tr" "$DB_POSIX/mod-config/"*/plans/desktop/ >/dev/null 2>&1; then
    log "需要构建 MOD（target=$tr）；确保服务已停止"
    [ "$(services_running)" = 1 ] && { L POST /api/v1/actions/stop-game '{}' >/dev/null; sleep 3; }
    G POST /api/v1/mods/unified/build '{}' >/dev/null
    for i in $(seq 1 120); do
      local st; st=$(L GET /api/v1/mods/progress '' 10)
      if grep -q '"done":true' <<<"$st"; then
        grep -qE '"error":(null|"")' <<<"$st" || { log "MOD build 失败: $(echo "$st" | head -c 200)"; return 1; }
        break
      fi
      sleep 5
    done
    log "MOD build 完成"
  fi
}

advance_client(){
  command -v xdotool >/dev/null || { log "无 xdotool，跳过大厅推进（客户端 5 分钟无操作会自退）"; return 0; }
  local W=""
  for i in $(seq 1 90); do W=$(DISPLAY=$DISPLAY xdotool search --name 阿拉德 2>/dev/null | head -1); [ -n "$W" ] && break; sleep 5; done
  [ -z "$W" ] && { log "未等到游戏窗口"; return 1; }
  log "游戏窗口 $W，推进到角色页"
  sleep 6
  DISPLAY=$DISPLAY xdotool key --window "$W" space   # 选区页→频道页
  sleep 12
  DISPLAY=$DISPLAY xdotool key --window "$W" Return  # 频道页→角色页
  sleep 8
  log "已推进（选区→频道→角色）"
}

up(){
  ensure_xvfb; start_ctl || return 1; load_env
  L PUT /api/v1/client-directory "{\"path\":\"$CLIENT_DIR\"}" >/dev/null
  ensure_mods
  [ "$(services_running)" != 1 ] && { log "start-server…"; L POST /api/v1/actions/start-server '{}' 300 >/dev/null || true; }
  for i in $(seq 1 60); do [ "$(services_running)" = 1 ] && break; sleep 5; done
  [ "$(client_running)" != 1 ] && { log "start-game…"; L POST /api/v1/actions/start-game '{}' 600 | head -c 200; echo; }
  advance_client
  status
}
down(){
  source "$ENVF" 2>/dev/null || true
  EP=${EP:-$(grep ARAD_EP "$ENVF" 2>/dev/null | cut -d= -f2)}
  LT=${LT:-$(grep ARAD_LT "$ENVF" 2>/dev/null | cut -d= -f2)}
  L POST /api/v1/actions/stop-game '{}' 120 >/dev/null 2>&1
  L POST /api/v1/actions/shutdown '{}' 30 >/dev/null 2>&1
  sleep 3
  pkill -f "[a]rad-login|[a]rad-game|[A]RAD.exe|arad_client_starter" 2>/dev/null
  pkill -f "[a]rad-control.exe -native" 2>/dev/null
  pkill -f "[u]i/presence" 2>/dev/null
  sleep 2
  local open; open=$(ss -ltn 2>/dev/null | grep -cE ":7001|:10010|:17681" || true)
  log "已停止（残留监听端口: $open）"
}
status(){
  load_env 2>/dev/null || { log "未运行（无 $ENVF）"; return 1; }
  sess | python3 -c "
import json,sys
try:
    d=json.load(sys.stdin); s=d['status']
    for k in ('login','game','client'):
        v=s.get(k,{})
        print('%-7s running=%s pid=%s %s' % (k, v.get('running'), v.get('pid','-'), v.get('instance_accounts','')))
except Exception as e:
    print('status 解析失败:',e)
"
}

case "${1:-}" in
  up) up;;
  down) down;;
  status) status;;
  restart) down; sleep 2; up;;
  *) echo "usage: $0 up|down|status|restart"; exit 2;;
esac
