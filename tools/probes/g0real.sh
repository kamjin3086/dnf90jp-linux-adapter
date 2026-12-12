#!/usr/bin/env bash
set -u
R=~/Downloads/90jp-dnf/.proton-probe/g2
NC=$R/pfx/drive_c/dnf/数据库/state/launcher/native-control.json
source $R/env.sh
export WINEDEBUG=-all
rm -f /tmp/g0ctrl.log /tmp/ev.txt
cd "$R/pfx/drive_c/dnf/启动器"
nohup timeout 1200 wine64 arad-control.exe -native=false -root "C:\\dnf\\启动器\\server" -state-dir "C:\\dnf\\数据库\\state\\launcher" > /tmp/g0ctrl.log 2>&1 &
for i in $(seq 1 30); do EP=$(grep -oE "https://127.0.0.1:[0-9]+" /tmp/g0ctrl.log|head -1); [ -n "${EP:-}" ] && break; sleep 1; done
echo "ENDPOINT=$EP"
D=$(python3 ~/Downloads/90jp-dnf/tools/wine_dpapi_decrypt.py "$NC" 2>/dev/null)
LT=$(echo "$D" | python3 -c "import json,sys;print(json.load(sys.stdin)['launcher'])")
GT=$(echo "$D" | python3 -c "import json,sys;print(json.load(sys.stdin)['gm'])")
LA=(-H "Authorization: Bearer $LT" -H "X-ARAD-Desktop-Role: launcher")
GA=(-H "Authorization: Bearer $GT" -H "X-ARAD-Desktop-Role: gm")
( while :; do curl -skN -m 3600 "$EP/api/v1/ui/presence" "${LA[@]}" >> /tmp/ev.txt; sleep 1; done ) & KA=$!
sleep 2
curl -sk -m 15 -X PUT "$EP/api/v1/client-directory" "${LA[@]}" -H "Content-Type: application/json" -d '{"path":"C:\\Users\\alt\\Desktop\\Games\\dnf-90jp\\DNF_JP_90_Full"}' -o /dev/null -w "dir=%{http_code}\n"
curl -sk -m 30 -X POST "$EP/api/v1/mods/unified/rescan" "${GA[@]}" -H "Content-Type: application/json" -d '{}' -o /dev/null -w "rescan=%{http_code}\n"
echo "preflight: $(curl -sk -m 60 -X POST "$EP/api/v1/mods/unified/preflight" "${LA[@]}" -H "Content-Type: application/json" -d '{}' | head -c 200)"
curl -sk -m 60 -X POST "$EP/api/v1/mods/unified/build" "${GA[@]}" -H "Content-Type: application/json" -d '{}' -o /dev/null -w "build=%{http_code}\n"
for i in $(seq 1 30); do sleep 15; P=$(curl -sk -m6 "$EP/api/v1/mods/progress" "${LA[@]}"); ST=$(echo "$P" | python3 -c "import json,sys;d=json.load(sys.stdin);print('err',(d.get('error') or 'NONE')[:30],'pct',d['progress']['overall_percent'],d['progress']['phase'])" 2>/dev/null); echo "b$t $((i*15))s $ST"; case "$ST" in err*NONE*) break;; esac; done
echo "start-server: $(curl -sk -m 30 -X POST "$EP/api/v1/actions/start-server" "${LA[@]}" | head -c 250)"
for i in $(seq 1 45); do sleep 10; svc=$(pgrep -fc "rad-login" 2>/dev/null || true); echo "t=$((i*10)) login=${svc:-0}"; [ "${svc:-0}" -gt 0 ] && { echo SERVICES-UP; break; }; done
kill $KA 2>/dev/null
tail -6 /tmp/g0ctrl.log
