#!/usr/bin/env bash
# start (or reuse) headless arad-control + presence keepalive; export env to /tmp/aradctl.env
set -u
R=~/Downloads/90jp-dnf/.proton-probe/g2
NC=$R/pfx/drive_c/dnf/数据库/state/launcher/native-control.json
source $R/env.sh
export WINEDEBUG=-all
export DISPLAY=${DISPLAY:-:79}
pgrep -f "wine-preloader.*[a]rad-control|wine64-preloader.*[a]rad-control" >/dev/null 2>&1 || {
  cd "$R/pfx/drive_c/dnf/启动器"
  ARAD_SQLITE_EXPECTED_DATABASE_ID="${ARAD_SQLITE_EXPECTED_DATABASE_ID:-}" nohup timeout 3600 wine64 arad-control.exe -native=false -root "C:\\dnf\\启动器\\server" -state-dir "C:\\dnf\\数据库\\state\\launcher" > /tmp/g0ctrl.log 2>&1 &
}
for i in $(seq 1 40); do EP=$(grep -oE "https://127.0.0.1:[0-9]+" /tmp/g0ctrl.log 2>/dev/null | head -1); [ -n "${EP:-}" ] && break; sleep 1; done
[ -z "${EP:-}" ] && { echo "NO-ENDPOINT"; tail -5 /tmp/g0ctrl.log; exit 1; }
# re-arm env: if control restarted, port/token refresh
D=$(python3 ~/Downloads/90jp-dnf/tools/wine_dpapi_decrypt.py "$NC" 2>/dev/null)
LT=$(echo "$D" | python3 -c "import json,sys;print(json.load(sys.stdin)['launcher'])")
GT=$(echo "$D" | python3 -c "import json,sys;print(json.load(sys.stdin)['gm'])")
pkill -f "[u]i/presence" 2>/dev/null; sleep 0.3
( nohup bash -c "while :; do curl -skN -m 3600 '$EP/api/v1/ui/presence' -H 'Authorization: Bearer $LT' -H 'X-ARAD-Desktop-Role: launcher' >/dev/null 2>&1; sleep 1; done" >/dev/null 2>&1 & )
cat > /tmp/aradctl.env <<EOF
export ARAD_EP=$EP
export ARAD_LT=$LT
export ARAD_GT=$GT
EOF
echo "EP=$EP ok"
