#!/usr/bin/env bash
set -u
R=~/Downloads/90jp-dnf/.proton-probe/g2
CDIR=$R/pfx/drive_c/users/alt/Desktop/Games/dnf-90jp/DNF_JP_90_Full
NC=$R/pfx/drive_c/dnf/数据库/state/launcher/native-control.json
# real client via hardlinks (same filesystem)
[ -d $CDIR/patchs ] || { rm -rf "$CDIR"; mkdir -p "$(dirname "$CDIR")"; cp -al "$R/client" "$CDIR"; }
ls "$CDIR" | head -5
source $R/env.sh
export WINEDEBUG=-all
rm -f /tmp/g0ctrl.log
cd "$R/pfx/drive_c/dnf/启动器"
nohup timeout 600 wine64 arad-control.exe -native=false > /tmp/g0ctrl.log 2>&1 &
for i in $(seq 1 30); do EP=$(grep -oE "https://127.0.0.1:[0-9]+" /tmp/g0ctrl.log|head -1); [ -n "${EP:-}" ] && break; sleep 1; done
echo "ENDPOINT=$EP"
TOK=$(python3 ~/Downloads/90jp-dnf/tools/wine_dpapi_decrypt.py "$NC" 2>/dev/null | python3 -c "import json,sys;print(json.load(sys.stdin)['launcher'])")
H=(-H "Authorization: Bearer $TOK" -H "X-ARAD-Desktop-Role: launcher")
S(){ curl -sk -m 15 "$@"; }
# presence keepalive with proper auth
( while true; do curl -sk -m 5 -X POST "$EP/api/v1/ui/presence" -H "Authorization: Bearer $TOK" -H "X-ARAD-Desktop-Role: launcher" -o /tmp/pres.out -w "pres=%{http_code} " >> /tmp/g0ctrl.log 2>&1; sleep 8; done ) & KA=$!
sleep 2
echo "PUT dir: $(S -X PUT "$EP/api/v1/client-directory" "${H[@]}" -H "Content-Type: application/json" -d '{"path":"C:\\Users\\alt\\Desktop\\Games\\dnf-90jp\\DNF_JP_90_Full"}' | head -c 250)"
echo "start-server: $(S -X POST "$EP/api/v1/actions/start-server" "${H[@]}" | head -c 250)"
for i in $(seq 1 24); do sleep 10; ST=$(S "$EP/api/v1/session" "${H[@]}" | python3 -c "import json,sys;d=json.load(sys.stdin);lp=d.get('launch_policy',{});print('login',lp.get('login_running'),'game',lp.get('game_running'))" 2>/dev/null || echo sess-fail); echo "t=$((i*10))s $ST alive=$(pgrep -c -f '[a]rad-control.exe' || true)"; case "$ST" in *"login True"*) break;; esac; done
tail -6 /tmp/g0ctrl.log | grep -aE "READY|服务|start|event" | tail -4
kill $KA 2>/dev/null; echo "pres_last: $(tail -c 120 /tmp/pres.out 2>/dev/null)"
