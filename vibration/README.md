# Steam Deck 90JP 手柄震动（vibration）

在 Steam Deck 上为 90JP 1.8.1 提供手柄震动：游戏内 32 位采集 DLL 把 90JP 事件通过 UDP
发到宿主机，宿主机 Python 守护进程做节流/衰减/双马达混合，优先通过 Steam Deck 内置手柄 `/dev/hidraw*`
（interface 2，0xEB rumble feature report）直接驱动本体震动；找不到时回退 evdev `FF_RUMBLE`（外接/虚拟手柄）。不修改游戏/服务端/数据库，
不做按键映射或连发。

> 状态：自动化测试已通过，并已在 Steam Deck（SteamOS 游戏模式、90JP 1.8.1）实机验证可用
> （2026-12-26；记录见 [docs/vibration.md](../docs/vibration.md)）。1.8.1 首次声明确认仍须由用户
> 本人在桌面模式管理页完成。

## 模组来源与版权

- 采集 DLL 源码（`vibration/dll/src/`）衍生自 90JP MOD 包 `手柄震动_90JP.zip` / `DLL源码/`
  的 v3.0.2-hook-stable（包内作者署名 `DfoVibrationJP`，对应 DfoVibration-Sorahk 项目）；
  hook 锚点、签名、长度与事件采集逻辑来自原作者。
- **原采集 DLL、原 90JP MOD 包及 DfoVibration-Sorahk 的版权归原作者所有。**
  本仓库不主张对原作品/派生源码的版权，只做了 Steam Deck / Linux 侧适配与实测：
  UDP 传输层、宿主机 daemon、Steam Deck hidraw / evdev 震动后端、
  `deck/dnf-start.sh` 启停集成、1.8.1 MOD 元数据、文档与测试。
- 本仓库不分发原 Windows 宿主 `DfoVibration-Sorahk.exe`，也不修改原
  `手柄震动_90JP.zip`。若原作者对派生分发有异议，请删除 `vibration/` 下相关派生文件。

## 架构

```
90JP ARAD.exe (Podman Wine 容器内，--network=host)
  └─ DfoVibrationDeck.dll（1.8.1 客户端 MOD/*.zip 加载；复用 90JP v3.0.2 hook 锚点）
        └─ UDP 127.0.0.1:47990（16 字节 <4sBBHII>，magic "V1B\0"）
              └─ 宿主机 vibration/daemon.py（deck 用户运行，不需要 root）
                    ├─ 配置/节流/线性衰减/双马达取最大值混合
                    ├─ Steam Deck hidraw（优先，自动发现 /dev/hidraw* input2）
                    └─ Linux evdev FF_RUMBLE（回退，自动发现 /dev/input/eventN）
```

- 容器挂载里没有 `/dev/input`、`/dev/hidraw`，所以 daemon 必须跑在宿主机；它优先直接驱动 Steam Deck 内置手柄 hidraw，不依赖 Steam Input 虚拟 Xbox 手柄是否存在。
- 原 90JP DLL 使用 Windows 共享内存 `Local\DfoVibrationShm`，无法跨出容器且 Windows 宿主访问不到 Deck 手柄，因此改为 UDP。
- 原 90JP MOD ZIP 不被修改；本 MOD 包是独立的 1.8.1 `MOD/*.zip`，不携带 `.arad.json` sidecar。

## 文件

| 路径 | 说明 |
|---|---|
| `vibration/dist/DfoVibrationDeck.dll` | 预构建 32 位 DLL（42,769 字节，已随仓库提供） |
| `vibration/dist/deck-vibration-0.1.0.zip` | 预构建 1.8.1 客户端 MOD（可直接复制到客户端 `MOD/`） |
| `vibration/dll/src/` | 复用 90JP v3.0.2-hook-stable 源码 + `transport_udp.c/.h`（见 `src/README.md`） |
| `vibration/dll/build.sh` | 32 位 MinGW 构建 `vibration/dist/DfoVibrationDeck.dll` |
| `vibration/dll/pack-mod.sh` | 打包 `vibration/dist/deck-vibration-0.1.0.zip` |
| `vibration/mod/` | 1.8.1 MOD 包元数据（`version.json`、`collector/version.json`） |
| `vibration/protocol.py` | UDP 协议常量与编解码 |
| `vibration/config.py` | TOML 配置加载与校验 |
| `vibration/mapping.py` | 事件 → 脉冲 → 双马达输出 |
| `vibration/steamdeck_hidraw.py` | Steam Deck 内置手柄 hidraw 0xEB rumble 后端（优先） |
| `vibration/evdev_ff.py` | evdev `FF_RUMBLE` 设备发现与回退后端 |
| `vibration/daemon.py` | UDP 守护进程与 CLI |
| `vibration/dnf-vibration.toml.example` | 全部配置字段与默认值示例 |
| `docs/vibration.md` | 设计决策、协议/映射表、Deck 验收步骤与记录占位 |

## 依赖

- 宿主机运行 daemon：**Python 3.11+ 标准库**（`socket`/`struct`/`ctypes`/`fcntl`/`tomllib`/`unittest`），无 pip 依赖；`deck` 用户可读写的 `/dev/hidraw*`（Steam Deck 内置手柄）或 evdev 设备节点。
- 仅重新打包 DLL 时需要：32 位 MinGW-w64 编译器（`i686-w64-mingw32-gcc` 或设置 `I686_GCC`；Fedora 包名 `mingw32-gcc`，Debian/Ubuntu 为 `gcc-mingw-w64-i686`）以及 `zip`/`unzip`。
- 预构建产物已随仓库提供（`vibration/dist/deck-vibration-0.1.0.zip` 与 DLL 体积很小），普通安装无需编译；仅重新生成 DLL/MOD 时才需要 MinGW 与 `zip`/`unzip`。

## 构建（可选，仓库已含预构建产物）

```bash
bash vibration/dll/build.sh && bash vibration/dll/pack-mod.sh
```

产物：

- `vibration/dist/DfoVibrationDeck.dll`：32 位 x86 PE DLL，导入 `KERNEL32.dll`/`WS2_32.dll`，导出 `AradPluginInitializeV1`/`AradPluginShutdownV1`/`VibPluginLoaded`/`VibPluginDeinit`。
- `vibration/dist/deck-vibration-0.1.0.zip`：包含 `version.json`、`collector/version.json`、`collector/DLL/DfoVibrationDeck.dll`；无 `.arad.json`。
- 已构建过 DLL 时可只打包：`VIB_SKIP_BUILD=1 bash vibration/dll/pack-mod.sh`。

## 安装到客户端

1. 停止旧服务（构建/重建只能在服务停止时进行）：`bash deck/dnf-start.sh --stop`。
2. 复制仓库自带的预构建 MOD ZIP 到客户端根目录的 `MOD/`（不是服务端 `启动器/MOD/`；需要重建时再执行注释里的构建命令）：

```bash
# 可选重建：bash vibration/dll/build.sh && bash vibration/dll/pack-mod.sh
cp vibration/dist/deck-vibration-0.1.0.zip \
  "$HOME/.wine-90jp/drive_c/users/deck/Desktop/Games/dnf-90jp/DNF_JP_90_Full/MOD/"
```

3. 桌面模式打开管理页（双击「DNF 90JP(ARAD90) 管理页」，或 `bash deck/dnf-start.sh --web`）：
   - **用户本人**完成 1.8.1 新版免费分享声明确认（本项目不代确认、不绕过）；
   - MOD 页重新扫描，勾选 `手柄震动 (Deck)`；
   - 按页面提示完成升级/重建运行方案（若提示“缺少启动哈希”或“单机资源边界已更新”，先停止服务再按提示构建）；
   - 确认现有 NPK 和小魔女 MOD 没有被改动。

## 运行

```bash
bash deck/dnf-start.sh          # 默认随启动脚本自动启动 daemon；退出/cleanup 自动停止
DNF_VIBRATION=0 bash deck/dnf-start.sh   # 禁用震动守护进程
bash deck/dnf-start.sh --stop   # 手动清场（停 daemon + 服务端），幂等
```

- `deck/dnf-start.sh` 默认 `DNF_VIBRATION=1`，仅字面 `0` 禁用；daemon 不存在、`python3` 缺失、配置错误或找不到设备都只写日志、不阻断游戏。
- 手动排错运行：`python3 vibration/daemon.py --help`。
  - `--config PATH` 指定 TOML；`--port N`、`--device PATH|auto` 覆盖配置（`/dev/hidrawN` 走 Steam Deck hidraw 后端，其余走 evdev）；`--log-file PATH` 写日志；`--dry-run` 不打开设备只验证 UDP/渲染；`--idle-exit SEC` 无事件后自动退出。
- 日志：
  - `/tmp/dnf-start.log`：启动脚本的 daemon 启动/停止行；
  - `/tmp/dnf-vibration.log`：daemon 日志（启动、使用设备、周期 `stats received=... bad=... accepted=... throttled=... output=... last_event=...`、`stopped ...`）；
  - 客户端目录 `aradLog/DfoVibrationDeck.log`：DLL 日志（`========== DfoVibrationDeck v3.0.2-hook-stable UDP fork init ==========`、`udp ok (127.0.0.1:47990) ... udpReady=1`、`[HOOK] stable install result=3 active=1`）。
- 以上日志只含事件类型、计数、输出强度、设备和错误信息，不输出管理页 token。
- pidfile 默认 `/tmp/dnf-vibration.pid`，可用环境变量 `VIB_PIDFILE`、`VIB_LOG` 覆盖。

## 配置

示例见 [`dnf-vibration.toml.example`](dnf-vibration.toml.example)，字段与 `vibration/config.py` 完全一致：

- 只允许 `[vibration]` 表；未知顶层键、未知字段、类型错误或越界（`port` 1..65535、`max_strength` 0..100、gain 0.0..2.0、各 `*_ms` 1..5000、`enabled` 必须是 bool、`device` 必须是非空字符串）都会报错；daemon 记录 `invalid config ...` 并以退出码 2 退出。
- 不传 `--config` 或文件不存在时使用默认配置。
- `device` 必须是非空字符串：`"auto"` 优先发现 Steam Deck hidraw、其次 evdev `FF_RUMBLE`；也可显式指定 `/dev/hidrawN` 或 `/dev/input/eventN`。
- `max_strength` 是主强度百分比（0..100）兼上限：输出 = `min(max_strength, max(0, round(coef * gain * 100 * factor * max_strength / 100)))`。
- 当前 `deck/dnf-start.sh` 固定以默认值启动 daemon（不传 `--config`）；使用自定义配置时请手动运行 `python3 vibration/daemon.py --config ...`（避免和脚本自动启动的 daemon 同时占用 47990 端口）。

## 故障排查

| 现象 | 检查 / 处理 |
|---|---|
| 游戏正常但完全没有震动，`/tmp/dnf-vibration.log` 里有 `no Steam Deck hidraw or FF_RUMBLE device found` 或 `cannot open rumble device` | 内置手柄：确认 `/sys/class/hidraw/hidraw*/device/uevent` 中有 `HID_ID=0003:000028DE:00001205` + `HID_PHYS=.../input2` 且 `/dev/hidrawN` 对 `deck` 可写（本机为 `/dev/hidraw3`），可临时用 `--device /dev/hidrawN` 验证。外接/虚拟手柄：查 `/sys/class/input/event*/device/capabilities/ff` 是否含 `FF_RUMBLE`。找不到设备时 daemon 安静退出（退出码 0），不影响游戏 |
| 设备正常但 `stats received=0`（无 UDP 事件） | 看客户端 `aradLog/DfoVibrationDeck.log`：应有 `========== DfoVibrationDeck v3.0.2-hook-stable UDP fork init ==========`、`udp ok (127.0.0.1:47990) ... udpReady=1`、`[HOOK] stable install result=3 active=1`。若出现 `REFUSE` 或 `patch failed`，记录日志原文并停止验收，不要修改游戏二进制强行绕过；同时确认管理页已勾选 `手柄震动 (Deck)` 且运行方案已重建、47990 未被其它进程占用（`ss -lunp \| grep 47990`） |
| 怀疑 UDP 链路但不确定设备 | 先 `DNF_VIBRATION=0` 避免脚本自动起，再 `python3 vibration/daemon.py --dry-run --log-file /tmp/dnf-vibration-dry.log`，进游戏后看日志是否出现 `received=` 递增 |
| 卡持续震动 | 立即 `bash deck/dnf-start.sh --stop`（脚本先发 SIGTERM，daemon 会停马达并关设备）；或 `kill "$(cat /tmp/dnf-vibration.pid)"`，不要先 `kill -9`（会跳过优雅停止）。确认 `pgrep -af 'vibration/daemon.py'` 为空；仍异常则取消勾选/移除 MOD ZIP，并设 `DNF_VIBRATION=0` |
| daemon 配置报错 | `/tmp/dnf-vibration.log` 出现 `invalid config ...`，daemon 退出码 2；修正 TOML 后重试，游戏本身不受影响 |
| 控制器在 daemon 启动后才连接/切换，日志里没有可用设备或震动无效 | daemon 只在启动时发现一次设备（优先 Steam Deck hidraw，再 evdev FF_RUMBLE），不做热插拔重新发现；连接好手柄后重跑 `bash deck/dnf-start.sh`（或重启 daemon）重新发现 |
| 输出有变化但体感弱 | 检查日志 `output=` 与配置 `max_strength`/各类 `*_gain`；示例默认值偏保守 |

## 回退

任选其一（不会改动原 90JP MOD ZIP、NPK 或小魔女 MOD）：

- 游戏内/管理页取消勾选 `手柄震动 (Deck)`，按提示重建运行方案；
- 从客户端 `MOD/` 移除 `deck-vibration-0.1.0.zip`，管理页重新扫描并重建；
- 启动时设 `DNF_VIBRATION=0`（例如 `DNF_VIBRATION=0 bash deck/dnf-start.sh`，或在 Steam 启动选项加该环境变量）；
- 清场：`bash deck/dnf-start.sh --stop`，确认 `pgrep -af 'vibration/daemon.py'` 为空。

设计与验收细节见 [docs/vibration.md](../docs/vibration.md)。
