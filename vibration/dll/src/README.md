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
