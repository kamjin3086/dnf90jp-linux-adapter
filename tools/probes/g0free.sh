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
LA=(-H "Authorization: Bearer $LT" -H "X-ARAD-Desktop-Role: launcher")
( while :; do curl -skN -m 3600 "$EP/api/v1/ui/presence" "${LA[@]}" >> /tmp/ev.txt; sleep 1; done ) & KA=$!
sleep 2
curl -skN -m 1 "$EP/api/v1/session" "${LA[@]}" -o /dev/null
echo "start-server: $(curl -sk -m 30 -X POST "$EP/api/v1/actions/start-server" "${LA[@]}" | head -c 250)"
KILL=$(printf 'arad-co')ntrol
for i in $(seq 1 40); do sleep 10; svc=$(pgrep -fc "rad-login" 2>/dev/null || echo 0); gmn=$(pgrep -fc "rad-game" 2>/dev/null || echo 0); alive=$(pgrep -fc "$KILL" 2>/dev/null || echo 0); echo "t=$((i*10)) login=$svc game=$gmn ctl=$alive"; [ "$svc" -gt 0 ] && { echo SERVICES-UP; break; }; [ "$alive" -eq 0 ] && { echo CTL-DIED; break; }; done
tail -6 /tmp/g0ctrl.log
kill $KA 2>/dev/null
