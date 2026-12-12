#!/usr/bin/env bash
set -u
R=~/Downloads/90jp-dnf/.proton-probe/g2
NC=$R/pfx/drive_c/dnf/数据库/state/launcher/native-control.json
source $R/env.sh
export WINEDEBUG=-all
rm -f /tmp/g0ctrl.log /tmp/ev.txt
cd "$R/pfx/drive_c/dnf/启动器"
nohup timeout 1500 wine64 arad-control.exe -native=false -pvf "C:\\Users\\alt\\Desktop\\Games\\dnf-90jp\\DNF_JP_90_Full\\Script.pvf" > /tmp/g0ctrl.log 2>&1 &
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
echo "rescan: $(S -X POST "$EP/api/v1/mods/unified/rescan" "${GA[@]}" -H "Content-Type: application/json" -d '{}' | head -c 300)"
PF=$(S -X POST "$EP/api/v1/mods/unified/preflight" "${LA[@]}" -H "Content-Type: application/json" -d '{}')
echo "preflight: $(echo "$PF" | head -c 400)"
VER=$(echo "$PF" | python3 -c "import json,sys
try:
 d=json.load(sys.stdin)
 print(d.get('target_version') or d.get('version') or d.get('revision') or '')
except: print('')")
echo "VER=$VER"
echo "prepare: $(S -X POST "$EP/api/v1/mods/unified/prepare" "${LA[@]}" -H "Content-Type: application/json" -d "{\"target_version\":\"$VER\"}" | head -c 300)"
echo "build: $(S -X POST "$EP/api/v1/mods/unified/build" "${GA[@]}" -H "Content-Type: application/json" -d '{}' | head -c 300)"
for i in $(seq 1 30); do sleep 20; BS=$(S "$EP/api/v1/mods/progress" "${LA[@]}" | head -c 150); echo "t=$((i*20)) progress: $BS"; case "$BS" in *done*|*ready*|*完成*) break;; esac; done
echo "start-server: $(S -X POST "$EP/api/v1/actions/start-server" "${LA[@]}" | head -c 300)"
for i in $(seq 1 40); do sleep 15; svc=$(pgrep -f "[a]rad-login.exe" 2>/dev/null | wc -l); echo "t=$((i*15)) svc=$svc"; [ "$svc" -gt 0 ] && { echo SERVICES-UP; break; }; done
tail -6 /tmp/g0ctrl.log
