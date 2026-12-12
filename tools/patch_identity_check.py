#!/usr/bin/env python3
"""对 arad-control.exe 测试副本应用 7 字节补丁（无头身份预检放行）。
原版文件不要动；已打过补丁的文件再跑一次会报 ALREADY。
补丁语义（详见 docs/evidence/G1-RUNLOG.md §4）：
  file 0xA8EB6F: 48 39 CB -> 48 85 C9   (cmp rbx,rcx -> test rcx,rcx)
  file 0xA8EB72: 75 15    -> 74 43      (jne  -> jz  空 expected 直接走 OK 路径)
"""
import sys

ORIG = bytes.fromhex("4839cb7515")
NEW = bytes.fromhex("4885c97443")
OFF = 0xA8EB6F

def main(path: str) -> int:
    with open(path, "r+b") as f:
        f.seek(OFF)
        got = f.read(5)
        if got == ORIG:
            f.seek(OFF); f.write(NEW)
            print("PATCHED")
        elif got == NEW:
            print("ALREADY")
        else:
            print(f"UNEXPECTED bytes at {OFF:#x}: {got.hex()} (期望 {ORIG.hex()} 或 {NEW.hex()})")
            return 1
    return 0

if __name__ == "__main__":
    sys.exit(main(sys.argv[1]))
