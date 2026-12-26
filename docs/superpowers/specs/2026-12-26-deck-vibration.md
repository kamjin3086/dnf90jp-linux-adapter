# Steam Deck 90JP 手柄震动设计文档（2026-12-26）

## 目标

在 Steam Deck（SteamOS + Steam 游戏模式 + Podman Wine 容器）上，为当前 90JP 1.8.1 客户端提供**稳定、可调、低延迟的手柄震动**。不修改游戏本体、服务端、数据库或已有 MOD ZIP；通过 1.8.1 原生客户端 `MOD/*.zip` 的 DLL 插件机制实现。手柄按键映射/连发仍交给 Steam Input，本项目只负责震动。

## 已验证的环境事实

- 本机客户端：`~/.wine-90jp/drive_c/users/deck/Desktop/Games/dnf-90jp/DNF_JP_90_Full/ARAD.exe` = `91,197,440` 字节，匹配 90JP 采集 DLL 两个已知样本之一。
- 游戏运行在 Podman 容器 `arad-web-srv`：`--network=host`，挂载 `$HOME:$HOME`、`/tmp/.X11-unix`、PulseAudio、`/dev/snd`、`/dev/dri`、`/dev/ntsync`；**没有**挂载 `/dev/input`、`/dev/hidraw`、`/dev/uinput`。
- 宿主机游戏模式下存在 Steam Input 虚拟手柄 `/dev/input/event10`（`Microsoft X-Box 360 pad 0`），能力位 `FF=10000 0`（含 `FF_RUMBLE`），ACL 给 `deck` 读写。
- 1.8.1 登录器支持客户端 `MOD/*.zip` 里的 DLL 子模组（`version.json` + 子模组 `version.json` 的 `dll.entry` + `DLL/*.dll`）；无可调参数时允许省略 sidecar `.arad.json`。
- 现有 90JP 采集 DLL 源码（v3.0.2-hook-stable）已定位并实测过 `fontCreate / monsterDeath / seasonShakeBody` 三个 hook，目标地址匹配当前 `ARAD.exe`；原实现通过 Windows 共享内存 `Local\DfoVibrationShm` 发给 Windows 宿主，该共享内存无法跨出容器，且 Windows 宿主无法访问 Deck 手柄，因此不采用原宿主方案。

## 架构

```
90JP ARAD.exe (Podman Wine 容器内)
  └─ 自研采集 DLL (1.8.1 MOD ZIP 加载，复用 90JP hooks)
        └─ UDP 127.0.0.1:47990（容器 --network=host）
              └─ 宿主机 Python 守护进程 (deck 用户)
                    ├─ 配置/节流/衰减/事件→震动混合
                    └─ Linux evdev FF_RUMBLE (/dev/input/eventN, 自动发现)
                          └─ Steam Input 虚拟 Xbox 手柄 → Steam Deck 本体马达
```

- 不依赖 Windows 宿主、不需要 root、不需要改容器启动参数（只用 `--network=host` 现成能力）。
- 集成到 `deck/dnf-start.sh`：启动时拉起 daemon，清理/`--stop` 时停止；daemon 失败不影响游戏启动。
- 默认开启，`DNF_VIBRATION=0` 可禁用。

## 通信协议（DLL ↔ daemon）

- UDP `127.0.0.1:47990`，固定 16 字节小端数据报：`<4sBBHII>`
  - `magic`：`b"V1B\x00"`
  - `type`：事件类型（沿用 90JP `VEV_*` 数值，如 `VEV_FONT=10`、`VEV_TARGET_DIE=2`、`VEV_KILL=21`）
  - `strength`：u8（`VEV_FONT` 时为 a6 位标志，其余 0..100）
  - `count`：u16（聚合数量，0 按 1 处理）
  - `tick`：u32（游戏 `GetTickCount` 毫秒，回绕允许）
  - `seq`：u32（DLL 单调递增序号）
- 无效长度/magic 的报文丢弃并计数，不抛异常退出。
- DLL 无阻塞 `sendto`，发送失败静默降级，不影响游戏。

## 事件映射（MVP）

| 输入事件 | 语义 | 输出脉冲（gain 乘数） | 节流 |
|---|---|---|---:|
| `VEV_FONT` 含 `0x01` | 玩家命中 | 强 0.55 / 弱 1.0，时长 `hit_duration_ms` | `hit_throttle_ms` |
| `VEV_FONT` 含 `0x02` | 玩家受击 | 强 1.0 / 弱 0.55，时长 `hurt_duration_ms` | `hurt_throttle_ms` |
| `VEV_TARGET_DIE`(2) / `VEV_FINAL_KILL`(17) | 怪物/击杀 | 强 0.85 / 弱 0.50，时长 `death_duration_ms` | `death_throttle_ms` |
| `VEV_KILL`(21) / `VEV_CRIT_SHAKE`(25) / `VEV_SKILL_HIT`(24) | 技能/震屏 | 强 0.60 / 弱 0.90，时长 `skill_duration_ms` | `skill_throttle_ms` |
| 其他 | 忽略 | — | — |

- 多脉冲同时活跃时每个马达取**最大值**而非相加；脉冲包络线性衰减到结束；输出先按 `max_strength` 主强度百分比缩放，再按 `max_strength` 限幅到 0..100：`min(max_strength, max(0, round(coef * gain * 100 * factor * max_strength / 100)))`。
- 定时刷新 `pulse_refresh_ms`（默认 15ms）；输出未变化不重复写设备；归零时发送一次停止。
- 首版不实现 `VEV_MOVE` 持续移动震动、不实现按键映射/连发。

## 宿主机 evdev FF

- 设备发现：扫描 `/sys/class/input/event*`，读取 `device/name` 与 `capabilities/ff`，检查 `FF_RUMBLE`（bit 80，`0x50`）并确认 `/dev/input/eventN` 可写；优先名称包含 `X-Box 360 pad` 的设备，否则第一个具备 FF_RUMBLE 的设备。
- 使用 ctypes 调 Linux `EVIOCSFF` 上传 `FF_RUMBLE` 效果（`strong_magnitude`/`weak_magnitude` 0..65535），写 `input_event(EV_FF, effect_id, 1)` 播放；更新强度时重新上传并播放；停止写 value=0；关闭 fd。
- 任何 ioctl/写失败都尝试停止并关闭设备（绝不让马达卡在开启状态），daemon 记录错误并降级为无震动，不崩溃、不阻塞游戏。
- 设备发现只在 daemon 启动时执行一次；找不到设备时记录日志并以退出码 0 退出（集成脚本不报错）。运行中设备失败（ioctl/写失败）时停马达、关闭设备并禁用震动后端，daemon 继续运行；不做热插拔重新发现，设备在 daemon 启动后才接入/切换时需重启 daemon。

## 组件文件

- `vibration/protocol.py`：协议常量、`VibPacket`、`encode_packet`/`decode_packet`。
- `vibration/config.py`：`VibrationConfig` dataclass、TOML 加载校验。
- `vibration/mapping.py`：`HapticEngine` 事件→脉冲→马达输出。
- `vibration/evdev_ff.py`：设备发现、`FFDevice`（ctypes evdev FF_RUMBLE）。
- `vibration/daemon.py`：UDP 接收循环、调度、日志、CLI。
- `vibration/dll/src/`：复用 90JP v3.0.2 hook-stable 源码 + `transport_udp.c/.h`。
- `vibration/dll/build.sh`、`vibration/dll/pack-mod.sh`、`vibration/mod/`：DLL 构建与 1.8.1 MOD ZIP 打包。
- `vibration/dnf-vibration.toml.example`、`vibration/README.md`、`docs/vibration.md`。
- `deck/dnf-start.sh`：新增 `vibration_start`/`vibration_stop` 集成。
- `tests/test_vibration_*.py`、`tests/dnf-start-vibration.sh`。

## 约束

- 宿主工具/测试仅使用 Python 3.11+ 标准库（本机 Python 3.14）；无 pip 依赖。
- DLL 为 32 位 x86 Windows PE，仅链接 `kernel32/user32/ws2_32`；必须继续匹配 90JP `ARAD.exe` 样本，不修改游戏文件。
- MOD ZIP 不携带 `.arad.json` sidecar（避免 1.8.1 sidecar `default` 字段校验问题）；不改原 90JP MOD 文件。
- 首次 1.8.1 使用仍须在桌面模式管理页由用户本人确认声明并完成 MOD 升级/重建；本项目不绕过该流程。
- 日志不得打印管理页 token；震动日志只记录事件类型、计数、输出强度和错误。

## 验收标准

1. `python3 -m unittest discover -s tests -p 'test_vibration_*.py' -v` 全部通过；`bash tests/dnf-start-vibration.sh` 与既有 `tests/dnf-start-fast-retry.sh` 通过。
2. 编译产出 `DfoVibrationDeck.dll`（PE32 x86，导出 `AradPluginInitializeV1`/`AradPluginShutdownV1`/`VibPluginLoaded`/`VibPluginDeinit`）及 `vibration/dist/deck-vibration-0.1.0.zip`（根 `version.json` + `collector/version.json` + `collector/DLL/DfoVibrationDeck.dll`）。
3. 将 ZIP 放入客户端 `MOD/`，1.8.1 管理页可扫描到并勾选；游戏启动后 `aradLog/DfoVibrationDeck.log` 出现 hook 安装成功且 daemon 收到 UDP 事件，实战命中/受击/击杀时 Deck 有明显震动且无卡顿/崩溃。
4. `DNF_VIBRATION=0` 不启动 daemon；daemon 被 kill 或设备不可用时游戏仍正常启动/退出；`bash deck/dnf-start.sh --stop` 后无残留 daemon。
5. 退出/切换游戏后无持续震动（马达不复位/卡住）。

## 回退

- 游戏内不勾选 `手柄震动 (Deck)` 或从 `MOD/` 移除 ZIP；启动脚本设 `DNF_VIBRATION=0`；`bash deck/dnf-start.sh --stop` 清场。
