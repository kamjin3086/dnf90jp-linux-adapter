#!/usr/bin/env bash
# G1 full chain headless (patched control): client-dir -> rescan -> selection -> preflight/prepare -> build -> start-server -> start-game
set -u
R=~/Downloads/90jp-dnf/.proton-probe/g2
NC=$R/pfx/drive_c/dnf/数据库/state/launcher/native-control.json
source $R/env.sh
export WINEDEBUG=-all DISPLAY=${DISPLAY:-:79}
set -a; source /tmp/aradctl.env; set +a
EP=$ARAD_EP; LT=$ARAD_LT; GT=$ARAD_GT
LA=(-H "Authorization: Bearer $LT" -H "X-ARAD-Desktop-Role: launcher" -H "Content-Type: application/json")
GA=(-H "Authorization: Bearer $GT" -H "X-ARAD-Desktop-Role: gm" -H "Content-Type: application/json")
S(){ curl -sk -m "$1"; shift; curl -sk -m "$1" "$@"; }
C(){ curl -sk -m 60 "$@"; }
RS=$(C -X POST "$EP/api/v1/mods/unified/rescan" "${GA[@]}" -d '{}')
REV=$(echo "$RS" | python3 -c "import json,sys;print(json.load(sys.stdin).get('revision',''))")
echo "rescan rev=$REV"
# re-apply saved selection (2 modules)
SEL=$(cat /tmp/rescan_sel.json 2>/dev/null)
if [ -n "$SEL" ]; then
  echo "selection-put: $(C -X PUT "$EP/api/v1/mods/unified/selection" "${GA[@]}" -d "$SEL" | head -c 120)"
fi
PF=$(C -X POST "$EP/api/v1/mods/unified/preflight" "${LA[@]}" -d '{}')
echo "preflight: $(echo "$PF" | head -c 150)"
TR=$(echo "$PF" | python3 -c "import json,sys;d=json.load(sys.stdin);print(d.get('target_revision') or d.get('target') or '')" 2>/dev/null || true)
echo "prepare: $(C -X POST "$EP/api/v1/mods/unified/prepare" "${LA[@]}" -d "{\"expected_revision\":\"$REV\",\"target_revision\":\"$TR\"}" | head -c 200)"
BL=$(C -X POST "$EP/api/v1/mods/unified/build" "${GA[@]}" -d '{}')
echo "build: ${BL:0:200}"
for i in $(seq 1 60); do P=$(C "$EP/api/v1/mods/progress" "${GA[@]}" | head -c 200); echo "$P" | grep -qE '"(done|complete)' && { echo "build done"; break; }; PH=$(echo "$P" | python3 -c "import json,sys;print(json.load(sys.stdin).get('phase',''))" 2>/dev/null || true); [ "$PH" = "NONE" ] && break; sleep 5; done
echo "start-server: $(C -X POST "$EP/api/v1/actions/start-server" "${LA[@]}" -d '{}' | head -c 200)"
sleep 5
echo "start-game: $(C -X POST "$EP/api/v1/actions/start-game" "${LA[@]}" -d '{}' | head -c 300)"
