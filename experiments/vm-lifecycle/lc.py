#!/usr/bin/env python3
"""lc.py — host-side driver for the lifecycle VM agent (HTTP + VNC).

pitask <id> <md> [t]    dispatch prompt to VM pi, wait result
run  <id> <psfile> [timeout]  enqueue command, wait for inbox/<id>.log, print it
shot <name>                   VNC screenshot -> lifecycle/shots/<name>.png
raw  <id> <ps-text>           inline one-liner (file written to /tmp)
unlock                        type resume password + enter via VNC
key  <vncdotool args...>      pass-through to vncdotool
"""
import os, shutil, subprocess, sys, time

BASE = "/home/kamjin/Downloads/90jp-dnf/.proton-probe/uwp/route3-native"
LIFE = "/home/kamjin/Downloads/90jp-dnf/.proton-probe/lifecycle"
VNC = "127.0.0.1::5945"
VDT = os.path.expanduser("~/.local/bin/vncdotool")


def run_cmd(cmd_id, text, timeout=300):
    open(f"{BASE}/serve/agent/cmd.ps1", "w", encoding="utf-8-sig").write(text)
    open(f"{BASE}/serve/agent/cmd.id", "w").write(cmd_id)
    t0 = time.time()
    while time.time() - t0 < timeout:
        p = f"{BASE}/inbox/{cmd_id}.log"
        if os.path.exists(p) and time.time() - os.path.getmtime(p) > 2:
            shutil.move(p, f"{LIFE}/logs/{cmd_id}.log")
            print(open(f"{LIFE}/logs/{cmd_id}.log", encoding="utf-8", errors="replace").read())
            return 0
        time.sleep(2)
    print(f"TIMEOUT waiting for {cmd_id}", file=sys.stderr)
    return 1


def vnc(*args):
    subprocess.run([VDT, "-s", VNC, *[str(a) for a in args]], check=True)


def mon(*toks):
    subprocess.run(["python3", "keys.py", *toks], cwd=BASE, check=True)


os.makedirs(f"{LIFE}/logs", exist_ok=True)
cmd = sys.argv[1]
if cmd in ("run", "raw"):
    if cmd == "raw":
        f = "/tmp/lc_raw.ps1"; open(f, "w", encoding="utf-8").write(sys.argv[3] + "\n")
        sys.exit(run_cmd(sys.argv[2], open(f, encoding="utf-8").read()))
    sys.exit(run_cmd(sys.argv[2], open(sys.argv[3], encoding="utf-8-sig").read(),
                     int(sys.argv[4]) if len(sys.argv) > 4 else 300))
elif cmd == "pitask":
    tid, mdfile = sys.argv[2], sys.argv[3]
    to = int(sys.argv[4]) if len(sys.argv) > 4 else 600
    open(f"{BASE}/serve/piwork/task.md","w",encoding="utf-8-sig").write(open(mdfile,encoding="utf-8").read())
    open(f"{BASE}/serve/piwork/task.id","w").write(tid)
    t0=time.time()
    while time.time()-t0 < to:
        f=f"{BASE}/inbox/{tid}.out"
        if os.path.exists(f) and time.time()-os.path.getmtime(f) > 2:
            print(open(f,encoding="utf-8",errors="replace").read())
            open(f"{LIFE}/logs/{tid}.out","w").write(open(f,encoding="utf-8",errors="replace").read())
            os.remove(f); sys.exit(0)
        time.sleep(5)
    print("TIMEOUT pi task", tid, file=sys.stderr); sys.exit(1)
elif cmd == "shot":
    vnc("sleep", "0.2", "capture", f"{LIFE}/shots/{sys.argv[2]}.png")
elif cmd == "unlock":
    mon("key:ret")
    time.sleep(1)
    mon("text:123456", "key:ret")
elif cmd == "key":
    vnc(*sys.argv[2:])
elif cmd == "runline":
    mon("key:rwin", "key:r"); time.sleep(1.5)
    for part in sys.argv[2].split("&"):
        mon(*["text:"+part, "key:ret"]); time.sleep(1.5)
else:
    print(__doc__); sys.exit(2)
