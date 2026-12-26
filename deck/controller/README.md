# Steam Deck 键位映射（DNF 90JP）

本目录分享当前正在使用的 Steam Deck 控制器布局源文件：

- 文件：`dnf-steamdeck01.vdf`
- 布局标题：`dnf-steamdeck01`（Steam Deck `controller_neptune` 布局，revision 44）
- 来源：本机 Steam 实际加载的本地布局
  `Steam Controller Configs/872612824/config/dnf 90jp(arad90)/FYZZ42503E96.vdf`
  （Steam 控制器日志确认 AppID `4140091042` 加载的是该文件）

## 唯一需要搭配的游戏内设置

在**游戏内键位设置**中，将快捷指令 **`//IOUT` 绑定到数字键 `7`**。

- 用途：移动物品。
- 这是唯一一个需要搭配本布局修改的游戏设置；**其他游戏键位全部不用动**。
- 本布局的 `fast cmd` 快捷菜单第 12 项（槽位 11）发送数字键 `7`；游戏内把 `//IOUT` 指向 `7` 后即可用该菜单项移动物品。

## 导入方法

1. 在 Steam 中选中「DNF 90JP(ARAD90)」→ 打开控制器/布局设置，确认启用 Steam Input。
2. 选择「导入布局」（Import Layout），选取本目录的 `dnf-steamdeck01.vdf`。
3. 应用布局后进入游戏，确认游戏内 `//IOUT` 快捷指令已绑定数字 `7`，其余键位保持不变。

高级方式（可选）：把 VDF 复制到当前账号的
`~/.local/share/Steam/steamapps/common/Steam Controller Configs/<accountid>/config/<游戏名>/`
目录并在 Steam 控制器配置中选择；由于目录名包含账号与游戏名，推荐优先使用 Steam UI 导入。

## 实际键位映射

> 按键名称按 Steam Input 内部命名标注；布局分为 `Default` 主层和两个动作层。

### Default 主层

| 控制器输入（Steam Input 名称） | 映射结果 | 说明 |
|---|---|---|
| 左摇杆 上/下/左/右（`joystick`） | ↑ / ↓ / ← / → | 方向键 |
| 左摇杆按下（`joystick click`） | `LEFT_SHIFT` | 左 Shift |
| 左摇杆推至边缘 | 进入 `Run` 动作层 | 见下方动作层 |
| 右摇杆 上（`right_joystick dpad_north`） | `Y` | 技能键 |
| 右摇杆 下（`right_joystick dpad_south`） | `1` | 快捷键 |
| 右摇杆 右（`right_joystick dpad_east`） | `LEFT_CONTROL` | 左 Ctrl |
| 右摇杆 左（`right_joystick dpad_west`） | `T` | 快捷键 |
| 右摇杆按下（`right_joystick click`） | `V` | 快捷键 |
| 十字键 上/下/右/左（`dpad`） | ↑ / ↓ / → / ← | 方向键 |
| A / B / X / Y（`button_a/b/x/y`） | `C` / `Z` / `X` / `SPACE` | 连发（repeat_rate） |
| 左肩键 LB（`left_bumper`） | `A` | |
| 右肩键 RB（`right_bumper`） | `S` | |
| L2 `edge`（`left_trigger`） | `D` | 连发（repeat_rate 99） |
| L2 `click`（全按） | 鼠标右键 | |
| R2 `edge`（`right_trigger`） | `F` | 连发（repeat_rate 99） |
| R2 `click`（全按） | 鼠标左键 | |
| 左触控板触摸（`left_trackpad active`） | 打开 `fast cmd` 快捷菜单 | 见下方触摸菜单表 |
| 左触控板非触摸/点击源（`left_trackpad inactive` 方向键组） | 上/下/右/左 = `1` / `3` / `2` / `4` | 对应方向映射 |
| 右触控板移动（`right_trackpad active`） | 鼠标移动 | sensitivity 145 |
| 右触控板按下/双击（`click` / `touch`） | 鼠标左键 | |
| View/Back（`button_escape`） | 短按 `ESCAPE`，长按 `K` | |
| Menu/Start（`button_menu`） | 短按 `I`，长按 `M` | |
| 左背键（`button_back_left`） | `G` | |
| 右背键（`button_back_right`） | `LEFT_ALT` | 左 Alt |
| 左背键 upper（`button_back_left_upper`） | 按住进入 `Extended Skills` 动作层 | 见下方动作层 |
| 右背键 upper（`button_back_right_upper`） | `H` | |

### 左触控板快捷菜单 `fast cmd`（触摸左触控板）

| 槽位 | 按键 | 菜单标签/图标名 | 说明 |
|---:|---|---|---|
| 0 | `1` | 回血药 | |
| 1 | `2` | 消耗品2 | |
| 2 | `3` | 消耗品3 | |
| 3 | `4` | 消耗品4 | |
| 4 | `5` | 消耗品5 | |
| 5 | `6` | 消耗品6 | |
| 6 | `Q` | 物品栏 | |
| 7 | `K` | 技能栏 | |
| 8 | `M` | 角色信息 | |
| 9 | `N` | 地图 | |
| 10 | `CAPSLOCK` | 无文字标签 | |
| 11 | `7` | 无文字标签 | 游戏内需将 `//IOUT` 绑定到数字 `7`（移动物品） |

### 动作层：`Extended Skills`（按住左背键 upper）

| 输入 | 映射结果 |
|---|---|
| A / B / X / Y | `Q` / `E` / `W` / `R` |
| 右触控板点击（`click`，Soft_Press） | 鼠标右键 |

### 动作层：`Run`（左摇杆推至边缘）

| 输入 | 映射结果 |
|---|---|
| 左摇杆 右 / 左（`dpad_east` / `dpad_west`，Start_Press） | `RIGHT_ARROW` / `LEFT_ARROW` |

## 说明

- 映射主体与当前 Steam Deck 实际加载的布局一致；发布副本仅清理了本机绝对路径与云端来源字段，并将描述改为可读文本。
- 布局中的菜单标签、图标文件名与按键绑定均保持原样，未改变实际按键行为。
