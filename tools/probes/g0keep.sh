#!/usr/bin/env bash
set -u
R=~/Downloads/90jp-dnf/.proton-probe/g2
NC=$R/pfx/drive_c/dnf/数据库/state/launcher/native-control.json
cp -al "$R/patchs" "$R/pfx/drive_c/dnf/patchs" 2>/dev/null || cp -a "$R/patchs" "$R/pfx/drive_c/dnf/patchs"
ls "$R/pfx/drive_c/dnf/patchs" | head -3
source $R/env.sh
export WINEDEBUG=-all
rm -f /tmp/g0ctrl.log
cd "$R/pfx/drive_c/dnf/启动器"
nohup timeout 180 wine64 arad-control.exe -native=false > /tmp/g0ctrl.log 2>&1 &
for i in $(seq 1 30); do EP=$(grep -oE "https://127.0.0.1:[0-9]+" /tmp/g0ctrl.log|head -1); [ -n "${EP:-}" ] && break; sleep 1; done
echo "ENDPOINT=$EP"
TOK=$(python3 ~/Downloads/90jp-dnf/tools/wine_dpapi_decrypt.py "$NC" 2>/dev/null | python3 -c "import json,sys;print(json.load(sys.stdin)['launcher'])")
A=(-H "Authorization: Bearer $TOK" -H "X-ARAD-Desktop-Role: launcher")
echo "presence: $(curl -sk -m 5 -X POST "$EP/api/v1/ui/presence" "${A[@]}" -w "%{http_code}" -o /dev/null)"
echo "events hdrs: $(curl -sk -m 5 -D - -o /dev/null "$EP/api/v1/events?after=0" "${A[@]}" -H "Accept: text/event-stream" -H "X-ARAD-Event-Cursor: 0" | head -3 | tr '\n' '|')"
echo "OPEN-LONG events stream in background:"
(curl -skN -m 100 "$EP/api/v1/events?after=0" "${A[@]}" -H "Accept: text/event-stream" > /tmp/ev.txt 2>&1) & EV=$!
for t in 20 40 60 80 100; do sleep 20; echo "t=${t}s alive=$(pgrep -c -f '[a]rad-control.exe' || true) bytes_ev=$(wc -c < /tmp/ev.txt)"; done
head -c 400 /tmp/ev.txt; echo; tail -2 /tmp/g0ctrl.log
