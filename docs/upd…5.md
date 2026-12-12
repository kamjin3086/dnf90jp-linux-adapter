# 1.7.8 升级实测（2026-12-12 夜）

## 结论
1.7.8 web 版在 Wine 11.21 完整跑通到选角色（0/128），且 **1.7.8 启动服务时自动安装/校验客户端运行时**（ARAD.exe、XIGNCODE 本地代理、客户端桥全部自动处理）——比 1.7.6 更省事，无需手动动客户端。starter 已换代：GitHub Release `v1.7.8-web-starter`。

## 升级必过的三道交互门（新环境/跨版本升级才有；全部是"等点击"，不是性能问题）
1. **升级 MOD 配置** 模态框 → 二选一（点「保留并兼容」，秒过）
2. 启动服务时若报「已保存的模组方案缺少启动哈希」→ 弹窗「立即重构」→ 约 1 分钟重建 PVF（本机 Ryzen AI MAX，pvf-mtime 可观测）
3. 首次进游戏报 `单机存档身份已变化` (Conflict) → 首页右下「打开」按钮即完成账号自动绑定，之后 start-client 正常

跨版本覆盖方法（作者官方）：新包只覆盖 `启动器/`，**保留 `数据库/`**；升级前先正常退出。

## 对脚本化/包装器的硬性要求
- **必须有 DISPLAY**：1.7.8 的 web 服务端会开真实窗口（launcher.log 出现 `[desktop] window=attached`）；无显示环境"正在准备独立存档"会**无限挂起**（无 CPU 占用、HTTP 部分接口 403/service_transition）。Deck 游戏模式天然有 gamescope 显示，无影响；若用无头容器跑服务端必须给 Xvfb。
- 判活方法不变：`ss -ltn` 看 7001/10010；遇到 `service_transition` 先想"是不是有模态框没点"。
- 1.7.8 新端点：`/api/v1/standalone/account`（读）、`standalone/account/select`（POST，字段非 account，建议交给 UI 的「打开」按钮处理）。
- 三扇门在稳定环境后不再出现（本库已处理完毕，starter 内数据库带着完成态）。

## 正常启动耗时（1.7.8，稳定库、已重构）
服务 30s（与 1.7.6 基本持平）→ 客户端拉起 +2s → 客户端到选角色 ~75s（Xvfb 无合成器略慢，含大区页）。

## 运维补充（本次踩坑）
- Fedora 主机没有 `xwininfo`/`xwd`（此前"查窗口"的命令都静默失败过）；用 `import -window root` + `xdotool search --pid` 组合可靠。
- 1.7.6→1.7.8 starter 换代：v1.7.6-web-starter 已标 superseded；SHA256 `53c4941e…e82c`。
