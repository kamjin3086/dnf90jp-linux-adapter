#!/usr/bin/env bash
set -u
R=~/Downloads/90jp-dnf/.proton-probe/g2
NC=$R/pfx/drive_c/dnf/数据库/state/launcher/native-control.json
source $R/env.sh
export WINEDEBUG=-all
rm -f /tmp/g0ctrl.log /tmp/ev.txt
cd "$R/pfx/drive_c/dnf/启动器"
nohup timeout 1200 wine64 arad-control.exe -native=false > /tmp/g0ctrl.log 2>&1 &
for i in $(seq 1 30); do EP=$(grep -oE "https://127.0.0.1:[0-9]+" /tmp/g0ctrl.log|head -1); [ -n "${EP:-}" ] && break; sleep 1; done
echo "ENDPOINT=$EP"
D=$(python3 ~/Downloads/90jp-dnf/tools/wine_dpapi_decrypt.py "$NC" 2>/dev/null)
LT=$(echo "$D" | python3 -c "import json,sys;print(json.load(sys.stdin)['launcher'])")
GT=$(echo "$D" | python3 -c "import json,sys;print(json.load(sys.stdin)['gm'])")
LA=(-H "Authorization: Bearer $LT" -H "X-ARAD-Desktop-Role: launcher")
GA=(-H "Authorization: Bearer $GT" -H "X-ARAD-Desktop-Role: gm")
S(){ curl -sk -m 120 "$@"; }
( while :; do curl -skN -m 3600 "$EP/api/v1/ui/presence" "${LA[@]}" >> /tmp/ev.txt; sleep 1; done ) & KA=$!
sleep 2
S -X PUT "$EP/api/v1/client-directory" "${LA[@]}" -H "Content-Type: application/json" -d '{"path":"C:\\Users\\alt\\Desktop\\Games\\dnf-90jp\\DNF_JP_90_Full"}' -o /dev/null -w "dir=%{http_code}\n"
echo "rescan: $(S -X POST "$EP/api/v1/mods/unified/rescan" "${GA[@]}" -H "Content-Type: application/json" -d '{}' | head -c 120)"
echo "preflight: $(S -X POST "$EP/api/v1/mods/unified/preflight" "${LA[@]}" -H "Content-Type: application/json" -d '{}' | head -c 350)"
echo "build: $(S -X POST "$EP/api/v1/mods/unified/build" "${GA[@]}" -H "Content-Type: application/json" -d '{}' | head -c 120)"
for i in $(seq 1 40); do sleep 15; P=$(S "$EP/api/v1/mods/progress" "${LA[@]}"); ST=$(echo "$P" | python3 -c "import json,sys;d=json.load(sys.stdin);print('run',d['running'],'done',d['done'],'err',(d.get('error') or 'NONE')[:40],'pct',d['progress']['overall_percent'],d['progress']['phase'])" 2>/dev/null); echo "t=$((i*15)) $ST"; case "$ST" in run*False*done*True*err*NONE*) break;; esac; done
kill $KA 2>/dev/null
LT2=$LT
echo "start-server: $(curl -sk -m 30 -X POST "$EP/api/v1/actions/start-server" -H "Authorization: Bearer $LT2" -H "X-ARAD-Desktop-Role: launcher" | head -c 200)"
KILL=$(printf 'arad-co')ntrol
for i in $(seq 1 40); do sleep 10; svc=$(pgrep -fc "rad-login" 2>/dev/null || true); echo "t=$((i*10)) login=${svc:-0} ctl=$(pgrep -fc "$KILL" 2>/dev/null || true)"; [ "${svc:-0}" -gt 0 ] && { echo SERVICES-UP; break; }; done
