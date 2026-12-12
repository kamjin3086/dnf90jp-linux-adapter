#!/usr/bin/env bash
set -u
R=~/Downloads/90jp-dnf/.proton-probe/g2
NC=$R/pfx/drive_c/dnf/数据库/state/launcher/native-control.json
source $R/env.sh
export WINEDEBUG=-all
rm -f /tmp/g0ctrl.log
cd "$R/pfx/drive_c/dnf/启动器"
nohup timeout 900 wine64 arad-control.exe -native=false -pvf "C:\\Users\\alt\\Desktop\\Games\\dnf-90jp\\DNF_JP_90_Full\\Script.pvf" > /tmp/g0ctrl.log 2>&1 &
for i in $(seq 1 30); do EP=$(grep -oE "https://127.0.0.1:[0-9]+" /tmp/g0ctrl.log|head -1); [ -n "${EP:-}" ] && break; sleep 1; done
echo "ENDPOINT=$EP"
TOK=$(python3 ~/Downloads/90jp-dnf/tools/wine_dpapi_decrypt.py "$NC" 2>/dev/null | python3 -c "import json,sys;print(json.load(sys.stdin)['launcher'])")
A=(-H "Authorization: Bearer $TOK" -H "X-ARAD-Desktop-Role: launcher")
S(){ curl -sk -m 15 "$@"; }
# long-lived presence SSE (auto-reconnect like the GUI)
( while :; do curl -skN -m 3600 "$EP/api/v1/ui/presence" "${A[@]}" >> /tmp/ev.txt; sleep 1; done ) & KA=$!
sleep 3
echo "attached? $(grep -ac "window=attached" /tmp/g0ctrl.log)"
echo "PUT dir: $(S -X PUT "$EP/api/v1/client-directory" "${A[@]}" -H "Content-Type: application/json" -d '{"path":"C:\\Users\\alt\\Desktop\\Games\\dnf-90jp\\DNF_JP_90_Full"}' | head -c 200)"
echo "start-server: $(S -X POST "$EP/api/v1/actions/start-server" "${A[@]}" | head -c 200)"
for i in $(seq 1 30); do sleep 10; ST=$(S "$EP/api/v1/session" "${A[@]}" | python3 -c "import json,sys;d=json.load(sys.stdin);lp=d.get('launch_policy',{});print('login',lp.get('login_running'),'game',lp.get('game_running'),'alive_ctl',d.get('server_online'))" 2>/dev/null || echo sess-fail); echo "t=$((i*10))s $ST ctlproc=$(pgrep -c -f '[a]rad-control.exe' || true) svc=$(pgrep -c -f "[a]rad-login.exe" || echo 0)"; if [ "${svc:-0}" -gt 0 ]; then echo SERVICES-UP; break; fi; done
tail -8 /tmp/g0ctrl.log | grep -aE "READY|启动|event|error" | tail -5
kill $KA 2>/dev/null
