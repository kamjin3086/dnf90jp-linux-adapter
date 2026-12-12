# 网页登录版：方案说明

> 状态：**当前唯一方案**（2026-12-12 起）。部署步骤见根目录 README；Deck 专项见 [deck-deployment.md](deck-deployment.md)。
> 原仓库：<https://github.com/kamjin3086/dnf90jp-linux-adapter>

## 这是什么

服务端作者 mem 于 2026-12-12 发布的 `1.7.6-服务端-网页登录版.zip`：官方退役了桌面 GUI
（新 `arad-control.exe --help` 明示 "browser UI has been retired"），启动器改为
**Go 服务 + 内嵌 Web UI + 系统浏览器**。

它天然适合 Linux/Deck：浏览器握手在 Wine 里通过 `xdg-open` 正常完成，
身份预检由浏览器会话自然满足——**零二进制补丁**，取代了旧的"无头脚本 + 7 字节补丁"路线。

## 架构（实测事实）

```
web/ARADServer.exe（Go 1.26.11，内嵌 Vite SPA）
 ├─ 监听 127.0.0.1:<随机端口>，会话 token 走 URL 片段 #<64hex>
 ├─ 经 winebrowser/xdg-open 自动拉起系统浏览器
 ├─ 以子进程启动并代理 arad-control.exe（纯 HTTP 引擎）
 ├─ 首次使用：页面输入作者指定确认文字（一次性，持久化进数据库）
 ├─ 客户端目录写入数据库；服务运行中禁止更换（409）
 ├─ 启动服务：MOD 初始化/构建 → arad-login :7001 → arad-game :10010
 ├─ 服务就绪后自动带票启动客户端（starter + bridge + ARAD.exe）
 └─ 页面右上角/托盘退出，级联关停全部后台
```

对比旧无头路线的关键差异：

| | 旧无头路线 | 网页登录版 |
|---|---|---|
| 身份预检 | 需 7 字节补丁放宽空值比较 | 浏览器握手天然满足，零补丁 |
| 保活 | 需 presence SSE 常驻脚本 | ARADServer 自管生命周期 |
| MOD/GM/试衣间 | 无 UI，纯 HTTP 手工调 | 浏览器页面全功能（69 MOD/9 包） |
| 存档 | 同 | 同（数据库 SQLite + WAL） |

## 验证记录（双端）

- **VM（Windows 10 22H2 + Edge）**：迁移旧数据库 → MOD 页识别既有方案免构建 →
  启动游戏 → TEST4E4（Lv1 女祭司）进银色村庄，输入响应正常。
- **宿主 Wine（11.21 Staging，全新 prefix + 全新空库，未打补丁）**：
  `wine64 ARADServer.exe` → 自动弹浏览器 → 授权文字确认 → 初始化 69 项 MOD →
  启动服务（热缓存 45s）→ 客户端自动启动 → 推进到角色选择页
  （截图 `evidence/shots/webver-wine-charselect.jpg`）。全程无补丁、无 409。

- **Steam Deck 实机（SteamOS 3.9.5 + wine-env 11.23 容器，全新 prefix/全新客户端）**：
  容器起服务 → 管理页授权/选目录/69 MOD 构建 → 启动服务 → 客户端区服/频道/角色选择 → 建角色进大厅。
  记录与截图：[deck-validation.md](deck-validation.md)，截图 `evidence/shots/deck-20261212-launch.jpg`、`deck-20261212-lobby.jpg`。

## 已知行为与坑（两平台一致）

| 行为 | 说明 |
|---|---|
| 授权确认 | 首次须逐字输入页面提示语，一次性持久化 |
| 换客户端目录 | 必须先停服务，否则 409；弹窗里点"退出"=关停整套后台 |
| 客户端闲置 | 选区页 5 分钟无操作干净自退（exit 0），随时从页面再启动 |
| 取 MAC（SNMP） | 客户端启动时用 SNMP 枚举网卡取 MAC，wine 的 `inetmib1` 会把无效值当指针给客户端，启动后 4~6 s 必崩 `0xC0000005`（与 wine 版本无关，11.0 / 11.23 Staging 均复现）。包装脚本已默认禁用：`WINEDLLOVERRIDES=…;inetmib1=d;snmpapi=d`，客户端改走 GUID 兜底。复现与证据见 [deck-validation.md](deck-validation.md) |
| 32 位运行库 | 早期实测普通 `wineboot` 的 syswow64 不完整（0xc0000135）；后经复测，完整走完的 `wineboot -w`（wine ≥ 10 Staging）生成的 syswow64 已完整（860 文件，关键 DLL 全在位）。若仍遇 0xc0000135，重跑 `wineboot -w` 或检查 Wine 安装完整性 |
| 客户端路径 | 首次使用时在页面里选客户端目录（make-starter.sh 的标准路径：`C:\Users\<用户名>\Desktop\Games\dnf-90jp\DNF_JP_90_Full`）；服务运行中不可改（409） |
| 端口/token | 每次启动随机。本地 Wine：自动 `xdg-open`；容器模式：包装脚本从启动日志捕获 URL 后在宿主打开并打印（细节见 `container/README.md`）；失败时手动从日志找 `http://127.0.0.1:<port>/#<token>` |
| 建角色输入 | 创建面板对合成点击不响应（DirectInput 需 scancode 级注入）；建议桌面模式建一次角色，此后日常不再需要 |
| MOD 构建时机 | 只能在服务未启动时进行（页面有提示）；改 mod 组合要先"停止全部" |
