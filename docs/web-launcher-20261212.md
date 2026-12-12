# 网页登录版启动器（2026-12-12 起为唯一方案）

作者 2026-12-12 发布 `1.7.6-服务端-网页登录版.zip`（下称 web 包）：桌面 GUI 官方退役
（新 `arad-control.exe --help` 明示 "browser UI has been retired"），启动器改为
**Go 服务 + 内嵌 Web UI + 系统浏览器**。本方案已双端实测（VM Windows 与宿主 Wine），
**取代无头 arad.sh + 7 字节补丁路线成为唯一选择**（旧路线保留在 `pre-webver` tag 与 `tools/legacy/`）。

## 架构（实测事实）

```
web/ARADServer.exe (Go 1.26.11, 内嵌 Vite SPA 资产)
 ├─ 监听 127.0.0.1:<随机端口>，token 走 URL 片段 #<64hex>
 ├─ 通过 winebrowser/系统默认打开机制拉浏览器（Linux 下即 xdg-open）
 ├─ 以子进程方式启动并代理 arad-control.exe（其桌面 UI 已退役，纯 HTTP 引擎）
 ├─ 授权门：首次需在页面输入作者指定确认文字（一次性，持久化在数据库）
 ├─ 客户端目录固定写入数据库；服务运行中禁止更换（409）
 ├─ 服务：MOD 初始化/构建、arad-login :7001、arad-game :10010（参数同无头路线）
 ├─ 服务就绪后自动带票启动游戏客户端（starter+bridge+ARAD.exe，无需任何补丁）
 └─ 托盘/页面右上角退出（会级联关停全部后台）
```

关键差异 vs 旧无头路线：
- **身份预检不再是问题**：网页握手即桌面握手（`expected` 身份由浏览器会话绑定）→ **零二进制补丁**。
- 无需 presence 保活脚本；服务生命周期由 ARADServer 自己管。
- MOD 管理、GM 工具、试衣间、活动管理、图库全部为浏览器页面（69 MOD/9 包、勾选/顺序/参数、构建、实时运行日志）。

## 验证记录

**VM（Windows 10 22H2 + Edge 158）**：迁移旧 `数据库` 后完整流程 → MOD 页识别既有方案免构建 → 启动游戏 → TEST4E4（Lv1 女祭司）进银色村庄，输入响应正常（DirectInput，需 scancode 级注入）。

**宿主 Wine（wine 11.21 Staging，pfx10 全新 prefix + 全新空库，未打补丁）**：
`wine64 ARADServer.exe` → 自动 xdg-open → 授权文字确认 → 初始化全部 MOD（69 项）→ 启动服务（自动构建；热缓存 45s）→ 客户端自动启动 → 键盘推进 选区→频道→角色选择页（`shots/webver-wine-charselect.jpg`）。全程无补丁、无 presence、无 409。

## 已知行为/坑（两平台一致）

| 行为 | 说明 |
|---|---|
| 授权确认 | 首次须逐字输入页面提示语（"我没有付费购买…"），一次性持久化 |
| 换客户端目录 | 必须停止服务后改，否则 409；改客户端选择弹窗中"退出"=关停整套后台 |
| 客户端闲置 | 选区页 5 分钟无操作干净自退（exit 0），随时从页面再启动 |
| 32 位运行库 | 普通 `wineboot` prefix 的 syswow64 不完整（0xc0000135）；starter 包已含完整 `windows/syswow64` |
| 客户端路径固化 | 数据库里固化 `C:\Users\alt\Desktop\Games\dnf-90jp\DNF_JP_90_Full`（任意用户名 prefix 下建此目录即可）；页面里可改，但 starter 默认按此路径 |
| 网页版端口/token | 每次启动随机；靠自动拉起浏览器传递。若自动打开失败：`xdg-open http://127.0.0.1:<port>/#<token>`，token 可从该次 xdg-open 记录或 `%启动器%` 日志找（starter 环境下可 `ps`/`ss -ltnp` 看 ARADServer 监听端口） |
| 建角色输入 | 创建角色面板仍需真实输入/scancode（同旧结论）；starter 为空档 0 角色，建议桌面模式建一次 |

## 快速使用

见 `README.md` 快速开始（3 步）。包装脚本 `tools/web/arad-web.sh up|down|status` 负责
Wine 起停与存档 checkpoint；日常交互全部在浏览器页面完成。
