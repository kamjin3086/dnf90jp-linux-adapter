# 文档索引

按"现在还有没有用"排序。

## 当前方案（网页登录版）

| 文档 | 内容 |
|---|---|
| [web-launcher-20261212.md](web-launcher-20261212.md) | **当前方案完整说明**：架构、VM/Wine 双端验证记录、token 传递原理、已知坑 |
| [deck-integration-20261211.md](deck-integration-20261211.md) | Deck 游戏模式接法、存档备份、崩溃恢复（大部分与启动器无关，仍适用） |

## 历史：早期选型与逆向（结论仍有效，路径已随清理失效）

| 文档 | 内容 |
|---|---|
| [tech-selection-20261210.md](tech-selection-20261210.md) | 技术选型报告：去壳验证、组件栈、Wine 冒烟结论 |
| [launcher-lifecycle-analysis.md](launcher-lifecycle-analysis.md) | 启动器生命周期：各组件职责边界、状态机、持久化行为 |

## 证据存档（当时的操作记录）

| 文档 | 内容 |
|---|---|
| [evidence/SMOKE-REPORT.md](evidence/SMOKE-REPORT.md) | 1.7.6 Wine 冒烟验证（控制程序可无头运行） |
| [evidence/REVERSE-176-STATE.md](evidence/REVERSE-176-STATE.md) | 三组件逆向现状（去壳属实） |
| [evidence/G1-RUNLOG.md](evidence/G1-RUNLOG.md) | 无头链路 + 7 字节补丁推到角色选择页 |
| [tasks/](tasks/) | 当时的任务书（分析、验证各一份） |
| [../evidence/shots/](../evidence/shots/) | 各阶段验证截图 |

> 注：早期文档引用的 `.analysis/`、`.proton-probe/` 工作区已在大整理中清理，
> 相关目录不在本仓库内；文档本身作为结论存档保留。

## 仓库其他目录

- `tools/web/` — 当前方案的唯一脚本（`arad-web.sh`）
- `tools/legacy/` — 已退役的无头编排脚本（回滚用，见 tag `pre-webver`）
- `tools/probes/` — 早期逆向探针脚本
- `experiments/` — WinUI/VM 时代的实验记录（仅存档）
