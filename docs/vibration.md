# Steam Deck 90JP 手柄震动（vibration）

> 状态：自动化测试已通过，并已在 Steam Deck（SteamOS 游戏模式、90JP 1.8.1）**实机验证可用**（2026-12-26，见[验收记录](#验收记录已实机执行)）。首次 1.8.1 声明确认仍须由用户本人在桌面模式管理页完成。
>
> 设计文档：[docs/superpowers/specs/2026-12-26-deck-vibration.md](superpowers/specs/2026-12-26-deck-vibration.md) ·
> 实现计划：[docs/superpowers/plans/2026-12-26-deck-vibration.md](superpowers/plans/2026-12-26-deck-vibration.md) ·
> 使用说明：[vibration/README.md](../vibration/README.md)

## 目标与范围

在 Steam Deck（SteamOS + Steam 游戏模式 + Podman Wine 容器）上，为当前 90JP 1.8.1 客户端提供稳定、可调、低延迟的手柄震动：

- 游戏内 32 位采集 DLL（复用 90JP v3.0.2-hook-stable 源码）通过 UDP `127.0.0.1:47990` 发送事件；
- 宿主机 Python 守护进程（`deck` 用户，不需要 root）做协议校验、节流、线性衰减、双马达混合，优先通过 Steam Deck 内置手柄的 hidraw feature report（interface 2）直接驱动本体双马达，找不到时回退到 evdev `FF_RUMBLE`（外接/虚拟手柄）；
- 默认随 `deck/dnf-start.sh` 启用，`DNF_VIBRATION=0` 禁用；daemon 或 DLL 失败不能阻断/影响游戏。

不做：按键映射、连发、修改游戏/服务端/数据库、修改原 90JP MOD ZIP、绕过 1.8.1 管理页新版声明确认。首版不实现 `VEV_MOVE` 持续移动震动。

## 模组来源与版权

- 采集 DLL 源码（`vibration/dll/src/`）衍生自 90JP MOD 包 `手柄震动_90JP.zip` / `DLL源码/`
  的 **v3.0.2-hook-stable**（包内作者署名 `DfoVibrationJP`，对应 DfoVibration-Sorahk 项目）；
  hook 锚点、签名、长度与事件采集逻辑来自原作者。
- **原采集 DLL、原 90JP MOD 包及 DfoVibration-Sorahk 的版权归原作者所有。**
  本仓库不主张对原作品/派生源码的版权，仅做 Steam Deck / Linux 侧适配与实测：
  UDP 传输层、宿主机 daemon、Steam Deck hidraw / evdev 震动后端、
  `deck/dnf-start.sh` 启停集成、1.8.1 MOD 元数据、文档与测试。
- 本仓库不分发原 Windows 宿主 `DfoVibration-Sorahk.exe`，也不修改原
  `手柄震动_90JP.zip`；原 Windows MOD 仍由原作者维护。若原作者对派生分发有异议，
  请删除 `vibration/` 下相关派生文件。

## 设计决策

| 决策 | 原因 / 约束 |
|---|---|
| 复用 90JP v3.0.2-hook-stable 采集 DLL，只替换传输层 | 保留已验证的 hook 锚点/签名/长度，匹配当前 `ARAD.exe` 样本（`91,197,440` / `91,209,728` 字节）；不修改游戏文件 |
| DLL → 宿主机走 UDP `127.0.0.1:47990`，不用 Windows 共享内存 | 原 `Local\DfoVibrationShm` 无法跨出 Wine 容器，Windows 宿主也访问不到 Deck 手柄；容器 `--network=host` 可直接访问宿主回环 |
| 守护进程跑在宿主机、以 `deck` 用户运行 | 容器未挂载 `/dev/input`、`/dev/hidraw`、`/dev/uinput`；宿主机 `/dev/hidraw*` 与 evdev 节点对 `deck` 有读写 ACL；无需 root、无需改容器启动参数 |
| 设备自动发现 | `auto` 优先扫描 `/sys/class/hidraw/hidraw*` 中 `HID_ID=0003:000028DE:00001205` 且 `HID_PHYS` 以 `/input2` 结尾的 Steam Deck 内置手柄（`/dev/hidrawN`，feature report `0xEB`）；找不到则扫描 `/sys/class/input/event*`，优先名称含 `X-Box 360 pad` 且具备 `FF_RUMBLE`（bit 80，`0x50`）的可写设备；都不写死编号 |
| 任何设备/IO 错误停马达并安静降级 | `FFDevice` 失败先写停止事件（value=0）再关 fd；`SteamDeckHidrawDevice` 失败发零 rumble 报告再关 fd；daemon 捕获错误后禁用后端继续空闲运行；找不到设备时记录日志并以 0 退出；`SIGTERM` 走优雅停止 |
| `max_strength` 是主强度缩放兼上限 | 任务 3 裁定：`min(max_strength, max(0, round(coef * gain * 100 * factor * max_strength / 100)))`。它按百分比整体缩放，同时限制 `gain > 1` 越界；`0` 静音、`50` 整体减半 |
| 多脉冲每个马达取最大值 | AoE/连击并发时不相加，避免持续长震；每类事件有独立节流，单次循环最多接收 64 个数据报 |
| 配置只用 TOML + 标准库校验 | 仅允许 `[vibration]` 表；未知键/类型/范围错误由 `vibration/config.py` 抛错，daemon 记录 `invalid config` 并退出码 2；缺文件/不传 `--config` 用默认值 |
| MOD 为独立 1.8.1 `MOD/*.zip`，无 `.arad.json` sidecar | 1.8.1 客户端原生支持客户端 `MOD/*.zip` 的 DLL 子模组；无参数时省略 sidecar 规避 `default` 字段校验问题；不改原 90JP MOD ZIP |
| 1.8.1 首次声明必须用户本人确认 | 声明确认、MOD 扫描/勾选与运行方案重建均在桌面模式管理页由用户完成；脚本/文档不代确认，不手改数据库 |
| 日志不输出管理页 token | 启动脚本与 daemon 日志仅记录 pid、路径、事件类型/计数、输出强度和错误信息 |
| 守护进程 `--dry-run` 与 `--device`/`--port`/`--idle-exit` | 方便无设备排错、离线验证 UDP/渲染链路；`deck/dnf-start.sh` 默认以默认配置启动，不传 `--config` |

## 已验证的环境事实（截至 2026-12-26）

- 本机客户端：`~/.wine-90jp/drive_c/users/deck/Desktop/Games/dnf-90jp/DNF_JP_90_Full/ARAD.exe` = `91,197,440` 字节，匹配 90JP 采集 DLL 的两个已知样本之一。
- 容器 `arad-web-srv` 使用 `--network=host`，挂载 `$HOME:$HOME`、`/tmp/.X11-unix`、PulseAudio、`/dev/snd`、`/dev/dri`、`/dev/ntsync`；**没有**挂载 `/dev/input`、`/dev/hidraw`、`/dev/uinput`。
- 宿主机游戏模式/桌面模式下，Steam Deck 内置手柄固定为 `/dev/hidraw*` 中 `HID_ID=0003:000028DE:00001205` 且 `HID_PHYS` 以 `/input2` 结尾的节点（本机为 `/dev/hidraw3`，`deck` 读写 ACL），支持 SDL/hid-steam 同款 `0xEB` rumble feature report。
- 当 Steam Input 布局为键盘/鼠标时可能不存在虚拟 Xbox 手柄 `/dev/input/event10`；若存在且具备 `FF_RUMBLE`（bit 80，如 `10000 0`）则作为 evdev 回退目标。
- 宿主机实测：键盘/鼠标 Steam Input 布局下无 `/dev/input/event10`；daemon 自动发现并选中 `/dev/hidraw3`（`using Steam Deck hidraw device /dev/hidraw3`），0xEB `left/right=30000/15000` 短脉冲 ioctl 成功；用户实机确认游戏内震动正常。
- DLL 构建/打包（Task 6，临时 Fedora 44 容器 + `mingw32-gcc`）：
  - `vibration/dist/DfoVibrationDeck.dll`：PE32 i386，42,769 字节，导入 `KERNEL32.dll`、`WS2_32.dll`，导出 `AradPluginInitializeV1`/`AradPluginShutdownV1`/`VibPluginLoaded`/`VibPluginDeinit`；
  - `vibration/dist/deck-vibration-0.1.0.zip`：3 个条目（`version.json`、`collector/version.json`、`collector/DLL/DfoVibrationDeck.dll`），无 `.arad.json`；
  - `hooks.c`/`hooks.h`/`hooks_asm.s`/`arad_user_plugin.h`/`common/vib_protocol.h` 与 90JP v3.0.2-hook-stable 源码逐字节一致（仅 `dfovib.c` 改传输与日志名）。
- 实机验证（2026-12-26）：Wine 11.23 容器内 `DfoVibrationDeck.dll` 通过 1.8.1 客户端 `MOD/deck-vibration-0.1.0.zip` 加载（bridge 日志 `USER_DLL_LOADED ... arad.deck-vibration.collector`），`aradLog/DfoVibrationDeck.log` 记录 `udp ok (127.0.0.1:47990) pid=600 udpReady=1`、`fontCreate/monsterDeath/seasonShakeBody OK`、`[HOOK] stable install result=3 active=1`，并产生 `KILL/TGTDIE` 事件；daemon 日志记录 `using Steam Deck hidraw device /dev/hidraw3`、`starting on 127.0.0.1:47990`，周期统计最终达到 `received=2705 bad=0 accepted=57 throttled=25`，用户确认游戏内震动正常。
- 自动化测试（2026-12-26，Python 3.14.6）：`python3 -m unittest discover -s tests -p 'test_vibration_*.py' -v` → 54 tests OK；`bash tests/dnf-start-vibration.sh` → 12 项 PASS / `ALL PASS`；`bash tests/dnf-start-fast-retry.sh` → 断言总数 263，失败 0。

## 架构与数据流

```
90JP ARAD.exe (Podman Wine 容器内，--network=host)
  └─ DfoVibrationDeck.dll（1.8.1 客户端 MOD/*.zip 加载；复用 90JP hooks）
        └─ UDP 127.0.0.1:47990（16 字节 <4sBBHII>，magic b"V1B\0"）
              └─ 宿主机 vibration/daemon.py（deck 用户）
                    ├─ vibration/config.py  TOML 校验
                    ├─ vibration/mapping.py 节流/衰减/双马达混合
                    ├─ vibration/steamdeck_hidraw.py（优先：/dev/hidraw* interface 2 feature report）
                    └─ vibration/evdev_ff.py FF_RUMBLE（回退：/dev/input/eventN）
```

- 启动脚本集成：`deck/dnf-start.sh` 在服务端就绪后调用 `vibration_start`，`cleanup`/`--stop` 最先调用 `vibration_stop`；daemon 启动失败/缺脚本/缺 `python3` 只记日志，不阻断游戏。
- daemon 每 `pulse_refresh_ms` 轮询一次，单次最多处理 64 个 UDP 数据报；输出变化才写设备，非零输出按后端 `refresh_interval_ms`（hidraw 40ms）保持刷新，归零发送停止事件。

## 通信协议（DLL ↔ daemon）

固定 UDP `127.0.0.1:47990`，16 字节小端数据报（Python：`struct.Struct("<4sBBHII")`；DLL：`transport_udp.c`，常量在 `transport_udp.h`）：

| 偏移 | 字段 | 类型 | 说明 |
|---|---|---|---|
| 0..3 | `magic` | 4 字节 | `b"V1B\x00"`（`56 31 42 00`） |
| 4 | `kind` / `type` | u8 | 事件类型，沿用 90JP `VEV_*` 数值（核心：`VEV_TARGET_DIE=2`、`VEV_FONT=10`、`VEV_FINAL_KILL=17`、`VEV_KILL=21`、`VEV_SHAKE_SCREEN=22`、`VEV_MOVE=23`、`VEV_SKILL_HIT=24`、`VEV_CRIT_SHAKE=25`；完整常量见 `vibration/protocol.py` 与 `vibration/dll/src/common/vib_protocol.h`） |
| 5 | `strength` | u8 | `VEV_FONT` 时为 a6 位标志（`0x01` 玩家攻击 / `0x02` 玩家受击 / `0x04` 特效 / `0x08` 状态 / `0x10` 特殊 / `0x20` HP / `0x40` 其他）；其余事件 0..100 |
| 6..7 | `count` | u16 LE | 聚合数量；`0` 按 `1` 处理 |
| 8..11 | `tick` | u32 LE | 游戏 `GetTickCount` 毫秒（允许回绕） |
| 12..15 | `seq` | u32 LE | DLL 全局单调递增序号（允许回绕） |

- 无效长度（≠16）、错误 magic、超过接收缓冲（单次 `recvfrom(64)`）的报文丢弃并计入 `bad` 计数，不抛异常退出。
- DLL 使用非阻塞 `sendto`，发送失败静默丢弃，不影响游戏线程。
- Python 侧入口：`encode_packet`/`decode_packet`（`vibration/protocol.py`）；DLL 侧：`vib_udp_open`/`vib_udp_send`/`vib_udp_close`（`transport_udp.c`）。

## 事件映射与输出

事件映射在 `vibration/mapping.py` 的 `HapticEngine`：

| 输入事件 | 条件 | 映射 key | 强/弱马达系数 | 配置增益（默认） | 时长（默认） | 节流（默认） |
|---|---|---|---|---:|---:|---:|
| `VEV_FONT`(10) | `strength & 0x01`（玩家命中） | `hit` | 0.55 / 1.0 | `hit_gain=0.45` | `hit_duration_ms=60` | `hit_throttle_ms=35` |
| `VEV_FONT`(10) | `strength & 0x02`（玩家受击） | `hurt` | 1.0 / 0.55 | `hurt_gain=0.70` | `hurt_duration_ms=120` | `hurt_throttle_ms=80` |
| `VEV_TARGET_DIE`(2)、`VEV_FINAL_KILL`(17) | —（怪物死亡 / 最终击杀） | `death` | 0.85 / 0.50 | `death_gain=0.65` | `death_duration_ms=140` | `death_throttle_ms=45` |
| `VEV_KILL`(21)、`VEV_CRIT_SHAKE`(25)、`VEV_SKILL_HIT`(24) | —（技能 / 震屏） | `skill` | 0.60 / 0.90 | `skill_gain=0.55` | `skill_duration_ms=90` | `skill_throttle_ms=60` |
| 其他（含 `VEV_MOVE`、`VEV_SHAKE_SCREEN`、评分/击杀点/凌空/破甲等） | — | 忽略 | — | — | — | — |

- **当前 DLL 默认发射**：`fontCreate` 低字节六位（按优先级单桶聚合）→ `VEV_FONT`；`monsterDeath` → `VEV_TARGET_DIE`；`seasonShakeBody`（技能/震屏）→ `VEV_KILL`；评分/移动等轮询另发 `VEV_RANKING`/`VEV_KILLPOINT`/`VEV_AERIAL`/`VEV_ARMOR_BREAK`/`VEV_MOVE`（daemon 忽略）。默认只安装 3 个 hook（`[HOOK] stable install result=3 active=1`）；`BOSS`/`CRIT_SHAKE`/`SKILL_HIT`/`SHAKE_SCREEN` 当前未发射，但 daemon 保留对应映射。
- 同一 `VEV_FONT` 报文同时带 `0x01` 和 `0x02` 时，两个规则分别参与独立节流与接受计数。
- 脉冲：接受事件时基值 = `coef * gain * 100`；渲染时 `factor = max(0, 1 - (now - start)/duration)`，`elapsed >= duration` 删除。
- 多脉冲并发：每个马达取活跃脉冲的**最大值**（不求和）；`packet.count` 与 `packet.strength`（除 `VEV_FONT` 标志位外）在 MVP 中不缩放输出。
- 节流：同一 key 两次接受间隔须 `>= throttle_ms`（首次恒接受）；被拒计入 `throttled`。
- 最终输出：`min(max_strength, max(0, round(peak * max_strength / 100)))`；`max_strength` 为主强度百分比兼上限（0..100）。
- 输出未变化不重复写设备；归零时写一次停止事件。

## 配置与文件

- 示例配置：[vibration/dnf-vibration.toml.example](../vibration/dnf-vibration.toml.example)（全部字段、默认值、单位与范围）；加载/校验：[vibration/config.py](../vibration/config.py)。
- 启动脚本环境变量：`DNF_VIBRATION`（默认 `1`，字面 `0` 禁用）、`VIB_PIDFILE`（默认 `/tmp/dnf-vibration.pid`）、`VIB_LOG`（默认 `/tmp/dnf-vibration.log`）。
- 日志：`/tmp/dnf-start.log`（脚本启停行）、`/tmp/dnf-vibration.log`（daemon）、客户端目录 `aradLog/DfoVibrationDeck.log`（DLL）。
- 构建/安装/排错/回退详见 [vibration/README.md](../vibration/README.md)。

## Deck 实机验收步骤

> **必须由用户本人执行一次并记录实际结果。** 尤其第 3 步 1.8.1 新版声明确认只能在桌面模式管理页由用户本人完成；本项目不代确认、不绕过。若 Wine 下 hook 被拒绝，只记录日志原文并停止验收，不修改游戏强行绕过。

1. **停止旧服务**：`bash deck/dnf-start.sh --stop`，确认没有残留服务（`ss -ltn | grep -E ':7001|:10010'` 无输出）。
2. **复制 MOD（仓库已含预构建 ZIP；需要重建时才执行构建脚本）**：
   ```bash
   # 可选重建：bash vibration/dll/build.sh && bash vibration/dll/pack-mod.sh
   cp vibration/dist/deck-vibration-0.1.0.zip \
     "$HOME/.wine-90jp/drive_c/users/deck/Desktop/Games/dnf-90jp/DNF_JP_90_Full/MOD/"
   ```
3. **桌面模式管理页**：打开管理页，由**用户本人**完成 1.8.1 新版免费分享声明确认；在 MOD 页重新扫描，勾选 `手柄震动 (Deck)`，按页面提示完成升级/重建运行方案；确认现有 NPK 和小魔女 MOD 未被改动。
4. **启动游戏并观察日志**：
   - `/tmp/dnf-vibration.log` 出现 daemon 启动（`starting on 127.0.0.1:47990`、`using Steam Deck hidraw device /dev/hidrawN` 或 `using rumble device /dev/input/eventN`）和周期 `stats ... received=... last_event=...`；
   - 客户端 `aradLog/DfoVibrationDeck.log` 出现 `========== DfoVibrationDeck v3.0.2-hook-stable UDP fork init ==========`、`udp ok (127.0.0.1:47990) ... udpReady=1`、`[HOOK] stable install result=3 active=1`（若出现 `REFUSE` / `patch failed` 等 hook 被拒绝的原文，记录并停止验收，不修改游戏强行绕过）。
5. **进入副本实战**：普攻命中、受击、怪物死亡、技能/震屏时手柄有对应震动；无卡顿、无持续长震、退出游戏后震动停止。
6. **降级检查**：`DNF_VIBRATION=0 bash deck/dnf-start.sh` 不启动 daemon；`bash deck/dnf-start.sh --stop` 后 `pgrep -af 'vibration/daemon.py'` 为空；杀掉 daemon（SIGTERM）后再退出游戏无残留震动。
7. **核对验收记录**：下节已按 2026-12-26 实机结果填写；换环境复测时更新该表。

## 验收记录（已实机执行）

### 自动化验证（2026-12-26 已执行，主机 Python 3.14.6）

| 命令 | 结果 |
|---|---|
| `python3 -m unittest discover -s tests -p 'test_vibration_*.py' -v` | `Ran 54 tests ... OK` |
| `bash tests/dnf-start-vibration.sh` | 12 项 PASS，`ALL PASS` |
| `bash tests/dnf-start-fast-retry.sh` | 断言总数 263，失败 0，`PASS: 全部通过` |
| `bash vibration/dll/build.sh && bash vibration/dll/pack-mod.sh`（Task 6，临时 Fedora 容器） | 构建/打包成功：PE32 i386 DLL（42,769 字节）+ 3 条目 MOD ZIP |

### Deck 实机端到端（2026-12-26，已通过）

| 项目 | 实际结果 |
|---|---|
| 执行时间 / 环境 | 2026-12-26；Steam Deck（SteamOS 游戏模式），90JP 1.8.1，Podman Wine 11.23，Steam Input 键盘/鼠标布局 |
| 客户端 `ARAD.exe` 字节数 | `91,197,440` |
| 管理页 1.8.1 声明确认、MOD 扫描、勾选 `手柄震动 (Deck)` 与重建 | 已由用户在桌面模式管理页完成；客户端 bridge 日志出现 `USER_DLL_LOADED index=27 ... arad.deck-vibration.collector\DfoVibrationDeck.dll`，MOD cache 有 `mod-cache/dll/当前方案/arad-extend-dll/arad.deck-vibration.collector` |
| `/tmp/dnf-vibration.log` 关键行 | `using Steam Deck hidraw device /dev/hidraw3`、`starting on 127.0.0.1:47990`；实机统计快照 `received=2705 bad=0 accepted=57 throttled=25 output=0/0 last_event=23/1` |
| `aradLog/DfoVibrationDeck.log` 关键行 | `========== DfoVibrationDeck v3.0.2-hook-stable UDP fork init ==========`、`udp ok (127.0.0.1:47990) pid=600 udpReady=1`、`[HOOK] fontCreate @0x00D84500 OK`、`[HOOK] monsterDeath @0x01E0C570 OK`、`[HOOK] seasonShakeBody @0x01EC95F4 OK`、`[HOOK] stable install result=3 active=1`；`[PERF]` 出现 `emit KILL/TGTDIE` 非零计数 |
| Wine hook 是否成功 | 成功（3 个 hook 均 OK，日志原文 `result=3 active=1`） |
| 首次失败与修复 | Steam Input 键盘/鼠标布局下不存在虚拟 Xbox 手柄 `event10`，daemon 首次启动日志 `WARNING no FF_RUMBLE device found; exiting without vibration`；加入 Steam Deck hidraw `0xEB` feature report 后端后恢复 |
| 实战观察 | 用户实机确认游戏内震动正常；命中/受击/死亡/技能事件均可触发；未见游戏崩溃或持续长震 |
| 降级检查 | 自动化覆盖 `DNF_VIBRATION=0` 不启动 daemon、`--stop`/cleanup 优雅停震、错误路径不阻断游戏；实测 daemon 在找不到设备时安静退出不影响游戏 |
| 结论 | **通过（Steam Deck LCD，游戏模式，hidraw 直驱内置手柄）**；未验证项：外接蓝牙/Xbox 手柄的 evdev 回退、不同 Steam Input 布局下的手感曲线调优 |

## 回退

- 管理页取消勾选 `手柄震动 (Deck)`，按提示重建运行方案；
- 从客户端 `MOD/` 移除 `deck-vibration-0.1.0.zip`，重新扫描并重建；
- 启动时设 `DNF_VIBRATION=0`（例如 `DNF_VIBRATION=0 bash deck/dnf-start.sh`，或在 Steam 启动选项加该环境变量）；
- 清场：`bash deck/dnf-start.sh --stop`（先 SIGTERM 让 daemon 停马达关 fd，超时才 SIGKILL），确认 `pgrep -af 'vibration/daemon.py'` 为空；必要时删除 `/tmp/dnf-vibration.pid`。
- 以上均不会改动原 90JP MOD ZIP、NPK、小魔女 MOD、游戏/服务端/数据库。
