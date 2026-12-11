# VM-pi 操控通道（2026-12-11 建成）

在 rt3-native Win10 虚拟机里装了一个同模型的 pi 1.9.1，host 通过 HTTP 直接派任务，
省掉键盘/VNC 往返。UI 密集型实验（启动器 GUI、游戏窗口交互）优先走这条通道。

## 拓扑与通道

| 通道 | host 端 | 用途 |
|---|---|---|
| HTTP 命令队列 | putsrv `:8080`（cwd=`uwp/route3-native`），`serve/agent/*` → guest 轮询，结果 PUT 回 `inbox/` | PowerShell 级操作 |
| pi 任务队列 | `serve/piwork/{task.id,task.md}` → guest PIWork 执行 `pi -p`，结果 PUT 回 `inbox/<id>.out` | 模型级任务（computer-use 看屏/点按） |
| VNC | `127.0.0.1:5945`（vncdotool 截屏 OK；**键入无效**，键入走 monitor `keys.py` 或 RDP） | 截图监督 |
| RDP | `127.0.0.1:13390`，xfreerdp 挂 `Xvfb :77`（headless，输入可靠） | 交互兜底、对话框点击 |
| 模型 | guest 访问 host llama-swap：`http://10.0.2.2:8101/v1`（QEMU gw） | VM-pi 大脑（local/Qwen3.8-Flash-Next） |

## guest 端组件

- `C:\Users\alt\EXP\node\` — Node v26.15.0 + npm（zip 版，免管理员；已入 User PATH）
- `C:\Users\alt\EXP\node\pi` — pi 1.9.1（`@earendil-works/pi-coding-agent`）
- `%USERPROFILE%\.pi\agent\models.json` — local provider → `http://10.0.2.2:8101/v1`
- `settings.json` — defaultModel Qwen3.8-Flash-Next，packages：
  `pi-web-access`、`pi-subagents`、`pi-agent-browser-native`、`@injaneity/pi-computer-use`（均已装并验证加载）
- `%LOCALAPPDATA%\Programs\Git` — PortableGit 2.56.1（pi bash 工具）
- `%USERPROFILE%\.pi\agent\helpers\pi-computer-use\windows-bridge.exe` + **app-local `vcruntime140.dll`（关键修复）**
- 计划任务：`LC-Agent`（powershell 命令循环，每 1 分钟 + mutex）、`PIWork`（pi 任务循环）
- VM-pi 工作目录约定：`C:\Users\alt`（pi 的 cwd）；实验数据在 `C:\Games\dnf-90jp\`（桌面 Games\dnf-90jp）

## 用法

```bash
cd .proton-probe/lifecycle
./lc.py run <id> cmds/x.ps1 300      # PowerShell 任务
./lc.py pitask <id> task.md 600      # pi 任务（prompt 见 task.md 写法：要求明确输出格式）
./lc.py shot <name>                   # VNC 截图 → shots/<name>.png
```

已验证：`pitask` cu1 → find_roots(16) + observe_ui 读出 cmd 窗口文本，往返 ~13s。

## 踩坑记录（重要）

- **`C:\Windows\System32\vcruntime140.dll` 是 0 字节（镜像自带损坏）**——所有依赖它的程序报
  “损坏的映像 0xc0000020”。windows-bridge 已用 app-local DLL（取自游戏 `启动器\desktop\`，x64 14.3x）修好；
  **建议后续用管理员权限重装 VC_redist 根治**（`serve/vc_redist.x64.exe` 已在 host）。Node/Git 不受影响。
- guest 键盘：vncdotool `key/type` 不落到会话；用 monitor（`keys.py`）或 RDP xdotool。
  xdotool 语法 `key alt+F4`（+ 号）；先 `xdotool windowfocus` Xvfb 里的 FreeRDP 窗口。
- LC-Agent mutex：一个长任务会阻塞整个 powershell 队列直到完成（pi 任务在独立 PIWork，互不阻塞）。
- 计划任务非管理员（medium IL）：写 System32、MSI 机器级安装需要另行提权。
- VM 时钟约慢/快走时区（+07:00 偏移显示），日志时间戳以 guest 为准即可。
- task.md 里避免反引号/竖线（prompt 经 PowerShell 传 npm 包装脚本会被拆词报 `Unknown option`）；中文目录名在返回日志里乱码（代码页，不影响正确性，改用 bash 8.3 引包或直接英文路径描述）。
- 未装 Chrome：`agent_browser` 需要时再装（`winget` 无，直接下 Chrome/Edge 静默包装）。

## 与生命周期实验的衔接

E1（首启全记录）等 GUI 密集步骤：写 task.md 让 VM-pi 用 computer-use 点“启动器”GUI
（桌面 `Games\dnf-90jp\启动器`），host 侧同时 VNC 截图 + Procmon 快照做旁证。
