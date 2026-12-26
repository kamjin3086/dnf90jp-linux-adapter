#!/usr/bin/env python3
"""从运行中的 ARADServer 进程内存里取出当前管理页会话 token。

仅本机排错使用；输出包含会话 token，请勿粘贴、提交或外发。
用法: python3 tools/arad-token.py
管理页 URL 另见 ~/DNF90JP-管理页.txt。
"""
import re, subprocess, sys

out = subprocess.run(['pgrep', '-x', 'ARADServer.exe'], capture_output=True, text=True).stdout.split()
if not out:
    print('NO_PROC')
    sys.exit(1)
pid = out[0]
tok = re.compile(rb'[0-9a-f]{64}')
found = []
regions = []
for line in open(f'/proc/{pid}/maps'):
    p = line.split()
    if len(p) < 2 or 'r' not in p[1] or 'w' not in p[1]:
        continue
    a, b = [int(x, 16) for x in p[0].split('-')]
    if b - a <= 200 * 1024 * 1024:
        regions.append((a, b))
with open(f'/proc/{pid}/mem', 'rb', 0) as m:
    for a, b in regions:
        try:
            m.seek(a)
            buf = m.read(b - a)
        except Exception:
            continue
        found += [x.decode() for x in tok.findall(buf)]
seen = []
for t in found:
    if t not in seen:
        seen.append(t)
print(pid, *seen)
