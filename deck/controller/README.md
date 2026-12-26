# Steam Deck 键位映射（DNF 90JP）

本目录分享当前正在使用的 Steam Deck 控制器布局源文件：

- 文件：`dnf-steamdeck01.vdf`
- 布局标题：`dnf-steamdeck01`（Steam Deck `controller_neptune` 布局，revision 44）
- 来源：本机 Steam 实际加载的本地布局
  `Steam Controller Configs/872612824/config/dnf 90jp(arad90)/FYZZ42503E96.vdf`
  （Steam 日志确认 AppID `4140091042` 加载的是该文件）

## 唯一需要搭配的游戏内设置

在**游戏内键位设置**中，将快捷指令 **`//IOUT` 绑定到数字键 `7`**。

- 用途：移动物品的快捷指令。
- 这是唯一一个需要搭配本布局修改的游戏设置；**其他游戏键位全部不用动**。
- 本布局的触摸菜单/按键绑定中已包含 `key_press 7`，因此游戏内必须把 `//IOUT` 指到数字 `7` 才能触发移动物品。

## 导入方法

1. 在 Steam 中选中「DNF 90JP(ARAD90)」→ 打开控制器/布局设置，确认启用 Steam Input。
2. 选择「导入布局」（Import Layout），选取本目录的 `dnf-steamdeck01.vdf`。
3. 应用布局后进入游戏，确认游戏内 `//IOUT` 快捷指令已绑定数字 `7`，其余键位保持不变。

高级方式（可选）：把 VDF 复制到当前账号的
`~/.local/share/Steam/steamapps/common/Steam Controller Configs/<accountid>/config/<游戏名>/`
目录并在 Steam 控制器配置中选择；由于目录名包含账号与游戏名，推荐优先使用 Steam UI 导入。

## 说明

- 映射主体与当前本机在用的 `FYZZ42503E96.vdf` 一致；仅清理了本机绝对路径 `url` 和云端 `progenitor` 字段，并补充了可读描述。
- `creator` 保留原 Steam ID 作为作者署名；如希望匿名分享可将其改为空。
