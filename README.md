# 90JP (DNF 90jp 单机版) Linux / Wine 运行方案

在 Linux（含 Steam Deck）上用 **普通 Wine + 无头守护脚本** 运行 90JP 单机版（1.7.6 解包版）
的技术验证与实现仓库：完整的技术选型、生命周期逆向分析、可运行的启动脚本与运行证据。

**当前状态：链路已跑通。** 一条命令完成 `控制程序 → MOD 选择/构建 → 登录服/游戏服 → 原厂客户端 → 角色选择页（可交互）`；
MOD 就绪后冷启动到全服务运行 **35 秒**，整体内存约 3.3 GB。详见
[deck-integration](docs/deck-integration-20261211.md) 与 [G1 运行日志](docs/evidence/G1-RUNLOG.md)。

## 方案概要

| 组件 | 形态 | 说明 |
|---|---|---|
| 控制面 | 原厂 `arad-control.exe -native=false`（Go，跑在 Wine 里） | 通过其自带 HTTP API 驱动（Bearer token + `X-ARAD-Desktop-Role`） |
| 启动器 | `tools/headless/arad.sh`（bash，Linux 原生） | 替代 WinUI GUI（NativeAOT 在 Wine 下不可用），幂等 up/down/status |
| 服务端 | 原厂 `arad-login.exe` / `arad-game.exe`（Wine） | :7001 / :10010，仅回环 |
| 客户端 | 原厂 `ARAD.exe`（32 位，Wine WoW64）+ starter/bridge 注入链 | 正常登录票据，未绕认证 |
| MOD | 原厂扫描/预检/构建 API | 产出 `Script.mod.pvf`，构建需停服 |

认证、存档身份、MOD 校验全部走原厂机制；唯一代码改动是对**测试副本** `arad-control.exe`
的 7 字节补丁（放宽无头模式下 GUI 桌面握手才可填充的身份预检空值，不动认证与存档），
原文件保持原样，细节见 G1-RUNLOG §4。

## 目录结构

```
docs/                     正式报告
  tech-selection-20261210.md      技术选型（为什么是 Wine+无头控制面）
  launcher-lifecycle-analysis.md  原厂启动器生命周期 E1–E4 全量分析（VM Windows 实测）
  deck-integration-20261211.md    Steam Deck 集成方案与验收数据
  tasks/                          阶段任务书（历史输入）
  evidence/                       逆向/实现证据（G1 日志、冒烟报告、状态档案）
tools/
  headless/arad.sh        ★ 无头启动器（up/down/status/restart）
  wine_dpapi_decrypt.py   native-control.json DPAPI 解密（取 4 个角色 token）
  probes/                 G0/G1 阶段 API 探针脚本（接口考古存档，非生产件）
evidence/shots/           实测截图（选区/频道/角色选择、VM 路线城镇画面）
experiments/              VM 对照实验（Windows GUI 生命周期观测工具与说明）
```

## 快速开始（只需准备 3 样东西）

你要准备的：

1. `1.7.6-服务端.zip`（作者发布包，~239MB）
2. 完整客户端目录（如 `完整客户端-2026-12-03 弓箭手添加`，~19GB）
3. 本仓库 + **Release 里的预制环境包** `90jp-starter-176.tar.zst`（~440MB）：
   已含打好的 `启动器`（含 7 字节补丁后的 arad-control.exe + MOD zip）、构建完成的 `数据库`
   （存档/MOD 缓存/运行方案，空档无角色）、`windows/syswow64` 32 位系统 DLL 集
   （普通 wineboot 不会装齐，32 位客户端必需 ——演练实测踩过的坑）。

步骤（以 Steam Deck 桌面模式为例，任何 Linux 同理）：

```sh
# 0) 装 wine（≥ Staging，含 WoW64）与 xdotool。Deck 推荐 Flatpak “Wine (Staging)”。
#    Flatpak 版命令前缀：flatpak run --command=wine org.winehq.Wine

# 1) 建全新 prefix
export WINEPREFIX=$HOME/.wine-90jp
wineboot -u

# 2) starter 包解开（提供 C:\dnf\启动器、C:\dnf\数据库、C:\windows\syswow64）
tar -I zstd -xf 90jp-starter-176.tar.zst -C "$WINEPREFIX/drive_c"

# 3) 客户端放到固定路径（必须是这个路径，启动器配置里固化了它）
mkdir -p "$WINEPREFIX/drive_c/users/alt/Desktop/Games/dnf-90jp"
cp -a 完整客户端目录 "$WINEPREFIX/drive_c/users/alt/Desktop/Games/dnf-90jp/DNF_JP_90_Full"

# 4) 一条命令启动（首次约 10 分钟内；之后 35 秒到角色选择页，自动推进）
cd 90jp-dnf-linux/tools/headless
ARAD_PREFIX=$HOME/.wine-90jp ./arad.sh up          # Flatpak wine 加：WINE_CMD="flatpak run --command=wine org.winehq.Wine"

./arad.sh status   # 查看运行状态
./arad.sh down     # 干净停止（含存档 checkpoint）
```

首次建议桌面模式用真键鼠完成“创建角色”（XTEST 合成点击不响应该面板）；之后日常直接 `up` 选角进图。

Steam Deck 游戏模式一键启动接法见 [deck-integration](docs/deck-integration-20261211.md) §3。

## 大文件与来源

- 上表三样东西都不入库（体积/版权）。游戏资源属原游戏权利方，1.7.6 解包版由作者分发；
  本仓库只含自研脚本、文档与截图，不含游戏二进制；starter 包为同一作者发布的二进制 + 本地验证环境快照，仅自用分发。
- 存档 = `C:\dnf\数据库\` 整目录（SQLite WAL）；`down` 后 rsync 即可完整备份/迁移（同 prefix 路径）。
- 验证环境：wine-11.21 Staging；Proton 理论可用但实测背书是 Wine Staging。

## 已知限制

- GUI 原生启动器（WinUI 3 NativeAOT）在 Wine 下不可用 → 无头脚本替代（选型报告 §弃用原因）。
- 0 角色账号在客户端"创建角色"面板对 XTEST 合成点击不响应；首次建角建议桌面模式键鼠
  或 scancode 级注入完成一次（VM Windows 路线已验证建角/进城镇/存档持久化闭环）。
- 实验环境为 wine-11.21 Staging；Proton 理论可用但验证背书是 Wine Staging。
