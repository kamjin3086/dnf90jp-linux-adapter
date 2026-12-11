#!/usr/bin/env bash
set -u
R=~/Downloads/90jp-dnf/.proton-probe/g2
NC=$R/pfx/drive_c/dnf/数据库/state/launcher/native-control.json
source $R/env.sh
export WINEDEBUG=-all
rm -f /tmp/g0ctrl.log
cd "$R/pfx/drive_c/dnf/启动器"
nohup timeout 260 wine64 arad-control.exe -native=false > /tmp/g0ctrl.log 2>&1 &
for i in $(seq 1 30); do EP=$(grep -oE "https://127.0.0.1:[0-9]+" /tmp/g0ctrl.log|head -1); [ -n "${EP:-}" ] && break; sleep 1; done
echo "ENDPOINT=$EP"
TOK=$(python3 ~/Downloads/90jp-dnf/tools/wine_dpapi_decrypt.py "$NC" 2>/dev/null | python3 -c "import json,sys;print(json.load(sys.stdin)['launcher'])")
H=(-H "Authorization: Bearer $TOK" -H "X-ARAD-Desktop-Role: launcher")
S(){ curl -sk -m 8 "$@"; }
echo "=== full session JSON:"; S "$EP/api/v1/session" "${H[@]}" | python3 -m json.tool | head -50
echo "=== events?after=0:"; S "$EP/api/v1/events?after=0" "${H[@]}" | head -c 300; echo
echo "=== PUT client-directory:"; S -X PUT "$EP/api/v1/client-directory" "${H[@]}" -H "Content-Type: application/json" -d '{"path":"C:\\Users\\alt\\Desktop\\Games\\dnf-90jp\\DNF_JP_90_Full"}' | head -c 200; echo
mkdir -p "$R/pfx/drive_c/users/alt/Desktop/Games/dnf-90jp/DNF_JP_90_Full"
S -X PUT "$EP/api/v1/client-directory" "${H[@]}" -H "Content-Type: application/json" -d '{"path":"C:\\Users\\alt\\Desktop\\Games\\dnf-90jp\\DNF_JP_90_Full"}' | head -c 200; echo
echo "=== POST actions/start-server:"; S -X POST "$EP/api/v1/actions/start-server" "${H[@]}" | head -c 300; echo
for t in 20 40 60 90 120; do sleep 20; echo "--- t=${t}s ctrl_alive=$(pgrep -c -f '[a]rad-control.exe' || echo 0)"; tail -2 /tmp/g0ctrl.log | grep -aoE "\[(shutdown|startup|event)\][^ ]*[^ ]*" | tail -2; done
echo "=== final session:"; S "$EP/api/v1/session" "${H[@]}" | head -c 400; echo
