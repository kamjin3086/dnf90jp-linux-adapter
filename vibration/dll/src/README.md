# DfoVibrationDeck DLL source

Fork of the 90JP v3.0.2-hook-stable collector (`DfoVibrationJP`), which in
turn derives its architecture from 90US `dfovib.c`.

- `dfovib.c`, `hooks.c`, `hooks.h`, `hooks_asm.s`, `arad_user_plugin.h`,
  `common/vib_protocol.h`: copied from the local 90JP MOD `DLL源码/`
  (v3.0.2-hook-stable). Hook anchor addresses, signatures, and hook lengths
  are unchanged; only the output transport and log file name differ in
  `dfovib.c`.
- `transport_udp.c` / `transport_udp.h`: replaces the Windows shared-memory
  ring (`Local\DfoVibrationShm`) with non-blocking UDP datagrams to
  `127.0.0.1:47990` (16 bytes, `<4sBBHII>`, magic `V1B\0`, mirroring
  `vibration/protocol.py`).

Build: `bash vibration/dll/build.sh` (needs `i686-w64-mingw32-gcc` or
`I686_GCC`). Package: `bash vibration/dll/pack-mod.sh` writes
`vibration/dist/deck-vibration-0.1.0.zip`.

## 来源与版权

- 原 90JP 采集 DLL 源码（`dfovib.c`、`hooks.c`、`hooks.h`、`hooks_asm.s`、
  `arad_user_plugin.h`、`common/vib_protocol.h`）来自
  `手柄震动_90JP.zip` / `DLL源码/` 的 **v3.0.2-hook-stable**（作者署名
  `DfoVibrationJP`，对应 DfoVibration-Sorahk 项目）。
- **原采集 DLL、原 90JP MOD 包及 DfoVibration-Sorahk 的版权归原作者所有。**
  本仓库不主张对原作品或派生源码的版权，仅做 Steam Deck/Linux 侧适配与实测：
  UDP 传输层、宿主机 daemon（`vibration/*.py`）、Steam Deck hidraw / evdev
  震动后端、`deck/dnf-start.sh` 启停集成、1.8.1 MOD 元数据、文档与测试。
- 本仓库不分发原 Windows 宿主 `DfoVibration-Sorahk.exe`，也不修改原
  `手柄震动_90JP.zip`。若原作者对派生分发有异议，请删除 `vibration/` 下相关派生文件。
