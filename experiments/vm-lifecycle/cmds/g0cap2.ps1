pktmon stop 2>&1 | Out-Null
pktmon start --capture -m real-time 2>&1 | Select-Object -First 2
