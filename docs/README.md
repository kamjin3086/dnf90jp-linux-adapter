# 文档索引

> 原仓库：<https://github.com/kamjin3086/dnf90jp-linux-adapter>

## 当前方案

| 文档 | 内容 |
|---|---|
| [web-launcher.md](web-launcher.md) | 网页登录版方案说明：架构、双端验证记录、已知坑 |
| [deck-deployment.md](deck-deployment.md) | Steam Deck 部署、游戏模式一键启动、存档备份、崩溃恢复 |
| [startup-perf-deck.md](startup-perf-deck.md) | Steam Deck 启动耗时实测（1.7.8 分段计时、并行加载日志、1.7.6 主机对照） |
| [../deck/README.md](../deck/README.md) | **启动器用法（推荐先看）**：桌面模式=管理页构建 MOD，游戏模式=一键进游戏 |
| [deck-validation.md](deck-validation.md) | Steam Deck 实机验证记录（wine-env 11.23 容器）：全链路结果、截图、SNMP 取 MAC 崩溃的根因与修复 |
| [version-upgrades.md](version-upgrades.md) | 版本升级备注（实测过的迁移；含 1.8.1 测试版升级步骤、已验证项与尚未确认的选服/Deck 范围） |
| [Steam Deck 键位映射](../deck/controller/README.md) | 当前使用的 Steam Deck 控制器布局 `dnf-steamdeck01.vdf` 与导入说明；需在游戏内将 `//IOUT` 绑定数字 `7` |
| [Steam Deck 本地排错历史笔记](../DECK-LOCAL-NOTES.md) | 2026-12-12 本地部署/排错归档（历史参考，后续问题已修复） |
| [vibration.md](vibration.md) | Steam Deck 手柄震动：设计决策、模组来源与版权、UDP 协议与事件映射、安装/构建、Deck 实机验收记录与回退（2026-12-26 已实测） |

根目录 [README.md](../README.md) 是部署快速上手；以上两篇是深入说明。

## archive/ 历史存档

早期选型与逆向阶段的记录。结论仍有参考价值，但文中路径（`.analysis/`、`.proton-probe/` 等）
是当时的工作区，不在本仓库内；早期"无头 + 补丁"路线已被网页登录版取代。

| 文档 | 内容 |
|---|---|
| archive/tech-selection-20261210.md | 技术选型报告：去壳验证、组件栈、Wine 冒烟结论 |
| archive/launcher-lifecycle-analysis.md | 旧版启动器生命周期：组件职责、状态机、持久化行为 |
| archive/deck-integration-20261211.md | 无头路线的 Deck 集成细节（游戏模式接法思路仍适用） |
| archive/evidence/ | 当时的运行记录：Wine 冒烟、逆向现状、无头链路日志 |
| archive/tasks/ | 当时的任务书两份 |
| ../evidence/shots/ | 各阶段验证截图 |
