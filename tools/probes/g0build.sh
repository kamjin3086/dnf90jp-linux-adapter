#!/usr/bin/env bash
set -u
R=~/Downloads/90jp-dnf/.proton-probe/g2
NC=$R/pfx/drive_c/dnf/数据库/state/launcher/native-control.json
source $R/env.sh
export WINEDEBUG=-all
rm -f /tmp/g0ctrl.log
cd "$R/pfx/drive_c/dnf/启动器"
nohup timeout 1500 wine64 arad-control.exe -native=false -pvf "C:\\Users\\alt\\Desktop\\Games\\dnf-90jp\\DNF_JP_90_Full\\Script.pvf" > /tmp/g0ctrl.log 2>&1 &
for i in $(seq 1 30); do EP=$(grep -oE "https://127.0.0.1:[0-9]+" /tmp/g0ctrl.log|head -1); [ -n "${EP:-}" ] && break; sleep 1; done
echo "ENDPOINT=$EP"
TOK=$(python3 ~/Downloads/90jp-dnf/tools/wine_dpapi_decrypt.py "$NC" 2>/dev/null | python3 -c "import json,sys;print(json.load(sys.stdin)['launcher'])")
A=(-H "Authorization: Bearer $TOK" -H "X-ARAD-Desktop-Role: launcher")
S(){ curl -sk -m 30 "$@"; }
( while :; do curl -skN -m 3600 "$EP/api/v1/ui/presence" "${A[@]}" >> /tmp/ev.txt; sleep 1; done ) & KA=$!
sleep 2
S -X PUT "$EP/api/v1/client-directory" "${A[@]}" -H "Content-Type: application/json" -d '{"path":"C:\\Users\\alt\\Desktop\\Games\\dnf-90jp\\DNF_JP_90_Full"}' -o /dev/null -w "dir=%{http_code}\n"
for ep in "mods/unified/rescan:POST" "mods/unified/preflight:POST" "mods/unified/prepare:POST" "mods/unified/build:POST" "actions/start-server:POST"; do
  p=${ep%%:*}; m=${ep##*:}
  r=$(S -X $m "$EP/api/v1/$p" "${A[@]}" -H "Content-Type: application/json" -d '{}' | head -c 220)
  echo "$p -> $r"
done
for i in $(seq 1 40); do sleep 10; svc=$(pgrep -c -f "[a]rad-login.exe" 2>/dev/null || echo 0); lgn=$(curl -sk -m 5 "$EP/api/v1/session" "${A[@]}" | python3 -c "import json,sys;d=json.load(sys.stdin);lp=d.get('launch_policy',{});print(int(lp.get('login_running')),int(lp.get('game_running')))" 2>/dev/null || echo x); echo "t=$((i*10)) login/game=$lgn svc=$svc"; [ "${svc:-0}" -gt 0 ] && { echo SERVICES-UP; break; }; done
kill $KA 2>/dev/null
tail -4 /tmp/g0ctrl.log
