# 90JP (DNF 90jp 单机版) Linux / Wine 运行方案

在 Linux（含 Steam Deck）上运行 90JP 单机版（**1.7.6 网页登录版**）的完整方案仓库：
可跑的启动包装、预制环境包、技术选型与逆向分析文档、实测证据。

**当前方案（2026-12-12 起唯一选择）**：作者官方网页版启动器
（`web/ARADServer.exe`：Go 服务 + 内嵌 Web UI + 浏览器管理页）在 Wine 中原样运行，
启动服务、MOD 管理、构建、游戏启动全部走官方流程，**无需任何二进制补丁**。
旧方案（无头脚本 + 7 字节补丁）存档于 `pre-webver` tag。详情见
[web-launcher 分析](docs/web-launcher-20261212.md)。

已实测链路（VM Windows 与宿主 Wine 双端）：
启动器 → 授权确认 → 选择客户端 → MOD 初始化/勾选/构建 → 登录服+游戏服 → 客户端自动启动 →
**角色选择页可交互**（VM 上已验证到进城镇、角色输入响应）。

## 快速开始（3 步）

准备：你的 Wine 环境 + 完整客户端目录 + 本仓库 + Release 预制包
`90jp-web-starter-176.tar.zst`（~440MB，含**未修改的** web 版启动器、已初始化的数据库
（MOD 已构建、空档无角色）、完整 32 位 syswow64 系统 DLL 集；
SHA256 = `f0fed47a18a560d844216703eacc76d4b9e697728ee4e9b68c527d309a3e8a7b`）。

依赖：`wine`（Staging，含 WoW64）、`xdotool`、一个浏览器。Deck 用 Flatpak "Wine (Staging)"
+ `WINE_CMD="flatpak run --command=wine org.winehq.Wine"`。

```sh
# 1) 建 prefix 并解包（starter 自带 32 位系统 DLL，普通 wineboot 装不齐）
export WINEPREFIX=$HOME/.wine-90jp
wineboot -u
tar -I zstd -xf 90jp-web-starter-176.tar.zst -C "$WINEPREFIX/drive_c"

# 2) 客户端放到固定路径（页面里可改；starter 内数据库已固化此路径）
mkdir -p "$WINEPREFIX/drive_c/users/alt/Desktop/Games/dnf-90jp"
cp -a 完整客户端目录 "$WINEPREFIX/drive_c/users/alt/Desktop/Games/dnf-90jp/DNF_JP_90_Full"

# 3) 启动：浏览器会自动打开管理页（token 自动带入）
cd 90jp-dnf-linux/tools/web
ARAD_PREFIX=$HOME/.wine-90jp ./arad-web.sh up
```

页面上的首次流程：**输入授权确认文字 → （若需要）确认客户端目录 → 启动服务 → 游戏自动启动**。
游戏窗口出来后按 空格（选区→频道）、回车（→角色选择）。首次建角色建议桌面模式真键鼠
（创建面板对合成点击不响应，scancode 注入亦可，见 web-launcher 文档"已知行为"）。
`./arad-web.sh down` 干净停止并 checkpoint 存档。

Steam Deck 游戏模式一键接法：[deck-integration](docs/deck-integration-20261211.md)（无头细节仍适用，
服务启动入口换成 arad-web.sh / 浏览器全屏即可）。

## 仓库结构

```
docs/
  web-launcher-20261212.md        ★ 当前方案（网页版）：架构、实测记录、已知坑
  deck-integration-20261211.md    Deck 集成（无头时代细节，多数仍适用）
  tech-selection-20261210.md      技术选型报告（路线由来）
  launcher-lifecycle-analysis.md  原厂启动器生命周期 E1–E4 全量分析
  tasks/  evidence/               阶段任务书与逆向证据（G1 日志等，历史记录）
tools/
  web/arad-web.sh         ★ 网页版 Wine 包装（up/down/status，含存档 checkpoint）
  wine_dpapi_decrypt.py   无头路线遗留：DPAPI token 解密
  legacy/headless/        旧无头启动器 arad.sh（pre-webver 方案，见 legacy/README.md）
  probes/                 G0/G1 时代 API 考古探针（存档）
evidence/shots/           实测截图（含 Wine 下网页版角色选择页）
experiments/              VM 对照实验工具
```

## 大文件与来源

- 游戏资源属原游戏权利方；1.7.6 系列（含网页登录版）由作者分发。本仓库只含自研脚本、
  文档与截图，不含游戏二进制；starter 包为作者发布二进制 + 本地验证环境快照，自用分发。
- 需要自备：`完整客户端-*` 目录（~19GB）。`1.7.6-服务端*.zip` 的启动器内容已包含在
  starter 包内（若你手上有原始 zip，也可不用 starter，首次自行走授权+MOD 初始化，约 10 分钟）。
- 存档 = `webver\AradServer\数据库\` 整目录；`arad-web.sh down` 已 checkpoint，rsync 即完整备份。
- 旧包（普通 1.7.6 服务端）与网页登录版**不可混用数据库/程序**；切换版本按作者说明迁移 `数据库` 目录。

## 已验证环境

- wine 11.21 Staging（宿主 Fedora）/ Windows 10 22H2 + Edge 158（VM 对照）
- 全新 prefix + 全新数据库全冷启动：约 10 分钟（含首次 MOD 构建）；之后服务 45 秒级
