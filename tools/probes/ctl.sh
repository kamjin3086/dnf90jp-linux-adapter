#!/usr/bin/env bash
# ctl helper: source env, then run curl with launcher/gm role
# usage: ctl.sh <L|G> <METHOD> <path> [json-body]
set -u
source /tmp/aradctl.env
ROLE_HDR="X-ARAD-Desktop-Role: launcher"; TOK=$ARAD_LT
[ "${1:-L}" = "G" ] && { ROLE_HDR="X-ARAD-Desktop-Role: gm"; TOK=$ARAD_GT; }
M=$2; P=$3; B=${4:-}
if [ -n "$B" ]; then
  curl -sk -m 60 -X "$M" "$ARAD_EP$P" -H "Authorization: Bearer $TOK" -H "$ROLE_HDR" -H "Content-Type: application/json" -d "$B"
else
  curl -sk -m 60 -X "$M" "$ARAD_EP$P" -H "Authorization: Bearer $TOK" -H "$ROLE_HDR"
fi
echo
