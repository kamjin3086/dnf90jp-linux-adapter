# Steam Deck 90JP 手柄震动 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 在 Steam Deck（SteamOS + Steam 游戏模式 + Podman Wine 容器）上为 90JP 1.8.1 提供通过官方客户端 DLL MOD + 宿主机 Linux evdev FF 实现的手柄震动，默认随 `deck/dnf-start.sh` 启用。

**Architecture:** 游戏内 32 位采集 DLL（复用 90JP v3.0.2 hook-stable 源码，改为 UDP 127.0.0.1:47990 发事件）→ 宿主机 Python 守护进程（协议解析、节流/衰减/马达混合）→ `/dev/input/eventN` 的 `FF_RUMBLE`（Steam Input 虚拟 Xbox 手柄 → Steam Deck 本体马达）。不修改游戏/服务端/数据库，不做按键映射或连发。

**Tech Stack:** Python 3.11+ 标准库（`socket`/`struct`/`ctypes`/`fcntl`/`tomllib`/`unittest`）；x86 MinGW-w64 C/汇编 DLL；Linux evdev force-feedback；Bash。

**Spec:** `docs/superpowers/specs/2026-12-26-deck-vibration.md`

## Global Constraints

- 宿主机工具与测试仅用 Python 3.11+ 标准库，无 pip 依赖。
- 通信固定为 UDP `127.0.0.1:47990`，16 字节小端数据报 `<4sBBHII>`，magic 为 `b"V1B\x00"`；Python 与 DLL 两侧常量必须一致。
- DLL 为 32 位 x86 Windows PE，仅链接 `kernel32`/`user32`/`ws2_32`；保留 90JP `ARAD.exe`（`91,197,440`/`91,209,728` 字节）hook 锚点；不修改游戏文件。
- MOD 包是 1.8.1 客户端 `MOD/*.zip` 格式；不携带 `.arad.json` sidecar；不改原 90JP MOD ZIP。
- 守护进程以 `deck` 用户运行，不需要 root；设备发现不得写死 `/dev/input/eventN` 编号；任何设备/IO 错误必须停掉马达并安静降级，不得影响游戏。
- `deck/dnf-start.sh` 默认启用震动，`DNF_VIBRATION=0` 禁用；daemon 失败不能阻断游戏；`--stop`/cleanup 必须停掉 daemon。
- 首次 1.8.1 使用仍由用户在桌面模式管理页本人确认声明、扫描 MOD、完成升级/重建；本项目不绕过。
- 日志不得输出管理页 token；震动日志仅记录事件类型、计数、输出强度和错误。
- 每个 Task 完成后运行对应测试命令并提交一个独立 commit。

## Review Focus

- **Wine 11.23 容器下 DLL 加载或 inline hook 被拒绝/异常**：游戏必须继续运行不崩溃，DLL 日志写明 `REFUSE/失败`；daemon 收不到事件时应保持空闲、无震动、不报错退出。
- **Steam Input 虚拟手柄缺失/编号变化/拔出**：找不到带 `FF_RUMBLE` 的设备或设备中途消失时，daemon 必须安全停止/重试，不能抛异常崩溃或让马达卡在开启状态。
- **高频多段命中（AoE/连击）**：事件洪泛时必须有每类节流、单次循环有界收包，输出不能变成持续长震；非法/超大 UDP 报文必须丢弃不崩溃。
- **daemon 被杀或异常退出时马达复位**：SIGTERM/异常/ioctl 失败都必须尝试写入停止（value=0）并关闭 fd；不能留下永久震动。
- **配置错误/禁用/缺文件**：`DNF_VIBRATION=0`、缺少 daemon 脚本、TOML 非法时不能让启动脚本失败或卡住；`vibration_stop` 必须幂等，不能误杀非本公司进程。

---

### Task 1: 协议模块与基础包

**Files:**
- Create: `vibration/__init__.py`
- Create: `vibration/protocol.py`
- Test: `tests/test_vibration_protocol.py`

**Interfaces:**
- Consumes: 无
- Produces:
  - `DEFAULT_PORT: int = 47990`
  - `PACKET_SIZE: int = 16`
  - 常量 `VEV_FONT=10`, `VEV_TARGET_DIE=2`, `VEV_KILL=21`, `VEV_RATING=8, VEV_RANKING=11`, `VEV_KILLPOINT=12`, `VEV_CRIT_SHAKE=25`, `VEV_SKILL_HIT=24`, `VEV_SHAKE_SCREEN=22`, `VEV_FINAL_KILL=17`, `VEV_ARMOR_BREAK=19`, `VEV_AERIAL=18`, `VEV_MOVE=23`
  - `FONT_FLAG_PLAYER_ATTACK=0x01`, `FONT_FLAG_PLAYER_HIT=0x02`, `FONT_FLAG_EFFECT=0x04`, `FONT_FLAG_STATE=0x08`, `FONT_FLAG_SPECIAL=0x10`, `FONT_FLAG_HP=0x20`, `FONT_FLAG_OTHER=0x40`
  - `@dataclass(frozen=True) class VibPacket: kind:int; strength:int; count:int; tick:int; seq:int`
  - `encode_packet(packet: VibPacket) -> bytes`
  - `decode_packet(data: bytes) -> VibPacket | None`

- [ ] **Step 1: Write the failing test**

```python
# tests/test_vibration_protocol.py
import struct, sys, unittest
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from vibration.protocol import (
    DEFAULT_PORT, PACKET_SIZE, VEV_FONT, FONT_FLAG_PLAYER_ATTACK,
    VibPacket, encode_packet, decode_packet,
)

class ProtocolTests(unittest.TestCase):
    def test_constants_match_dll_contract(self):
        self.assertEqual(DEFAULT_PORT, 47990)
        self.assertEqual(PACKET_SIZE, 16)
        self.assertEqual(VEV_FONT, 10)
        self.assertEqual(FONT_FLAG_PLAYER_ATTACK, 0x01)

    def test_roundtrip(self):
        p = VibPacket(kind=VEV_FONT, strength=0x01, count=3, tick=1234, seq=7)
        raw = encode_packet(p)
        self.assertEqual(len(raw), PACKET_SIZE)
        self.assertEqual(raw[:4], b"V1B\x00")
        self.assertEqual(decode_packet(raw), p)

    def test_decode_rejects_bad_magic_or_length(self):
        good = encode_packet(VibPacket(10, 1, 1, 1, 1))
        self.assertIsNone(decode_packet(b"XXXX" + good[4:]))
        self.assertIsNone(decode_packet(good[:-1]))
        self.assertIsNone(decode_packet(good + b"\x00"))

    def test_decode_normalizes_zero_count_to_one(self):
        raw = struct.pack("<4sBBHII", b"V1B\x00", 10, 1, 0, 5, 6)
        self.assertEqual(decode_packet(raw).count, 1)

    def test_encode_validates_ranges(self):
        with self.assertRaises(ValueError):
            encode_packet(VibPacket(256, 0, 1, 0, 0))
        with self.assertRaises(ValueError):
            encode_packet(VibPacket(10, 0, 0, 0, 0))

if __name__ == "__main__":
    unittest.main()
```

- [ ] **Step 2: Run test to verify it fails**

Run: `python3 -m unittest discover -s tests -p 'test_vibration_protocol.py' -v`
Expected: FAIL with `ModuleNotFoundError: No module named 'vibration'`

- [ ] **Step 3: Implement `vibration/protocol.py` and empty `vibration/__init__.py`**

`protocol.py` 使用 `struct.Struct("<4sBBHII")` 打包/解包；`encode_packet` 校验 `kind/strength` 在 0..255、`count` 在 1..65535、`tick/seq` 在 0..0xFFFFFFFF，超界抛 `ValueError`；`decode_packet` 对长度 != 16、magic 不符返回 `None`，`count == 0` 归一为 1。`VibPacket` 字段顺序固定为 `(kind, strength, count, tick, seq)`。

- [ ] **Step 4: Run test to verify it passes**

Run: `python3 -m unittest discover -s tests -p 'test_vibration_protocol.py' -v`
Expected: PASS (5 tests)

- [ ] **Step 5: Commit**

```bash
git add vibration/__init__.py vibration/protocol.py tests/test_vibration_protocol.py
git commit -m "feat(vibration): add UDP event protocol between DLL and host daemon"
```

---

### Task 2: 配置加载

**Files:**
- Create: `vibration/config.py`
- Test: `tests/test_vibration_config.py`

**Interfaces:**
- Consumes: `vibration.protocol.DEFAULT_PORT`
- Produces:
  - `@dataclass(frozen=True) class VibrationConfig`，字段与默认值：
    `enabled=True`, `port=DEFAULT_PORT`, `device="auto"`, `max_strength=100`,
    `hit_gain=0.45`, `hurt_gain=0.70`, `death_gain=0.65`, `skill_gain=0.55`,
    `hit_duration_ms=60`, `hurt_duration_ms=120`, `death_duration_ms=140`, `skill_duration_ms=90`,
    `hit_throttle_ms=35`, `hurt_throttle_ms=80`, `death_throttle_ms=45`, `skill_throttle_ms=60`,
    `pulse_refresh_ms=15`
  - `load_config(path: str | Path | None = None) -> VibrationConfig`
  - 可加载 TOML 的 `[vibration]` 表；文件不存在或 `path is None` 返回默认配置；未知键、类型错误、范围错误（`port` 1..65535、`max_strength` 0..100、各 gain 0.0..2.0、各 ms 1..5000、`enabled` 必须 bool）抛 `ValueError`。

- [ ] **Step 1: Write the failing test**

```python
# tests/test_vibration_config.py
import sys, tempfile, unittest
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from vibration.config import VibrationConfig, load_config

class ConfigTests(unittest.TestCase):
    def test_missing_file_returns_defaults(self):
        cfg = load_config(Path("/tmp/definitely-not-there-vib.toml"))
        self.assertEqual(cfg, VibrationConfig())
        self.assertEqual(cfg.port, 47990)

    def test_reads_vibration_table_overrides(self):
        with tempfile.TemporaryDirectory() as d:
            p = Path(d) / "vib.toml"
            p.write_text("[vibration]\nenabled = false\nport = 48000\nhit_gain = 0.8\n", encoding="utf-8")
            cfg = load_config(p)
            self.assertFalse(cfg.enabled)
            self.assertEqual(cfg.port, 48000)
            self.assertEqual(cfg.hit_gain, 0.8)
            self.assertEqual(cfg.hurt_gain, 0.70)

    def test_rejects_unknown_key_and_bad_types(self):
        with tempfile.TemporaryDirectory() as d:
            p = Path(d) / "vib.toml"
            p.write_text("[vibration]\nno_such_key = 1\n", encoding="utf-8")
            with self.assertRaises(ValueError):
                load_config(p)
            p.write_text("[vibration]\nhit_gain = \"loud\"\n", encoding="utf-8")
            with self.assertRaises(ValueError):
                load_config(p)
            p.write_text("[vibration]\nport = 70000\n", encoding="utf-8")
            with self.assertRaises(ValueError):
                load_config(p)
            p.write_text("[vibration]\nenabled = 1\n", encoding="utf-8")
            with self.assertRaises(ValueError):
                load_config(p)

if __name__ == "__main__":
    unittest.main()
```

- [ ] **Step 2: Run test to verify it fails**

Run: `python3 -m unittest discover -s tests -p 'test_vibration_config.py' -v`
Expected: FAIL with `ModuleNotFoundError: No module named 'vibration.config'`

- [ ] **Step 3: Implement `vibration/config.py`**

使用 `tomllib.loads(path.read_text(encoding="utf-8"))`；只接受顶层 `vibration` 表（其他顶层表/键拒绝或仅允许 `vibration`）；对 dataclass 字段逐项校验并构造，禁止用 `bool` 冒充 `int`（用 `type(value) is bool` / `type(value) is int` / `isinstance(value, float|int)` 且非 bool）。

- [ ] **Step 4: Run test to verify it passes**

Run: `python3 -m unittest discover -s tests -p 'test_vibration_config.py' -v`
Expected: PASS (3 tests)

- [ ] **Step 5: Commit**

```bash
git add vibration/config.py tests/test_vibration_config.py
git commit -m "feat(vibration): add validated TOML config loader"
```

---

### Task 3: 事件到震动映射引擎

**Files:**
- Create: `vibration/mapping.py`
- Test: `tests/test_vibration_mapping.py`

**Interfaces:**
- Consumes: `vibration.protocol.*` 常量、`VibPacket`；`vibration.config.VibrationConfig`
- Produces:
  - `class HapticEngine`:
    - `__init__(self, config: VibrationConfig)`
    - `on_packet(self, packet: VibPacket, now_ms: float) -> None`
    - `render(self, now_ms: float) -> tuple[int, int]` 返回 `(strong, weak)`，均为 0..`config.max_strength` 的整数
    - 可观察计数属性 `accepted_count: int`, `throttled_count: int`
  - 语义映射：
    - `VEV_FONT` 含 `FONT_FLAG_PLAYER_ATTACK`：`strong=0.55*gain*100`, `weak=1.0*gain*100`，gain=`hit_gain`，duration=`hit_duration_ms`，throttle=`hit_throttle_ms`
    - `VEV_FONT` 含 `FONT_FLAG_PLAYER_HIT`：`strong=1.0*hurt_gain*100`, `weak=0.55*hurt_gain*100`，duration/hurt_throttle
    - `VEV_TARGET_DIE` 或 `VEV_FINAL_KILL`：`strong=0.85*death_gain*100`, `weak=0.50*death_gain*100`，duration/death_throttle
    - `VEV_KILL`、`VEV_CRIT_SHAKE`、`VEV_SKILL_HIT`：`strong=0.60*skill_gain*100`, `weak=0.90*skill_gain*100`，duration/skill_throttle
    - 其他类型忽略；同一包 `VEV_FONT` 两位都置位时两类独立处理
  - 脉冲包络：`factor=max(0.0, 1.0 - (now_ms-start_ms)/duration_ms)`；同一马达多脉冲取最大值（非求和）；`now_ms >= start_ms + duration_ms` 删除；`value = coef * gain * 100 * factor`，最终 `min(config.max_strength, max(0, round(value * config.max_strength / 100)))`（`max_strength` 为主强度百分比兼上限，任务 3 裁定）；节流判定 `now_ms - last_ms >= throttle_ms`（首次恒接受）；`count` 不影响强度（MVP 固定）。

- [ ] **Step 1: Write the failing test**

```python
# tests/test_vibration_mapping.py
import sys, unittest
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from vibration.config import VibrationConfig
from vibration.mapping import HapticEngine
from vibration.protocol import (
    VibPacket, VEV_FONT, FONT_FLAG_PLAYER_ATTACK, FONT_FLAG_PLAYER_HIT,
    VEV_TARGET_DIE, VEV_KILL,
)

def cfg(**kw):
    base = dict(hit_gain=1.0, hurt_gain=1.0, death_gain=1.0, skill_gain=1.0,
                hit_duration_ms=100, hurt_duration_ms=100,
                death_duration_ms=100, skill_duration_ms=100,
                hit_throttle_ms=0, hurt_throttle_ms=0,
                death_throttle_ms=0, skill_throttle_ms=0)
    base.update(kw)
    return VibrationConfig(**base)

class MappingTests(unittest.TestCase):
    def test_hit_pulse_and_linear_decay(self):
        e = HapticEngine(cfg())
        e.on_packet(VibPacket(VEV_FONT, FONT_FLAG_PLAYER_ATTACK, 1, 0, 1), 0.0)
        self.assertEqual(e.render(0.0), (55, 100))
        self.assertEqual(e.render(50.0), (28, 50))
        self.assertEqual(e.render(100.0), (0, 0))
        self.assertEqual(e.accepted_count, 1)

    def test_hurt_pulse_is_stronger_on_strong_motor(self):
        e = HapticEngine(cfg())
        e.on_packet(VibPacket(VEV_FONT, FONT_FLAG_PLAYER_HIT, 1, 0, 1), 0.0)
        self.assertEqual(e.render(0.0), (100, 55))

    def test_death_and_skill_events(self):
        e = HapticEngine(cfg())
        e.on_packet(VibPacket(VEV_TARGET_DIE, 100, 1, 0, 1), 0.0)
        self.assertEqual(e.render(0.0), (85, 50))
        e2 = HapticEngine(cfg())
        e2.on_packet(VibPacket(VEV_KILL, 1, 1, 0, 1), 0.0)
        self.assertEqual(e2.render(0.0), (60, 90))

    def test_throttle_and_max_not_sum(self):
        c = cfg(hit_throttle_ms=50, hit_duration_ms=100)
        e = HapticEngine(c)
        e.on_packet(VibPacket(VEV_FONT, FONT_FLAG_PLAYER_ATTACK, 1, 0, 1), 0.0)
        e.on_packet(VibPacket(VEV_FONT, FONT_FLAG_PLAYER_ATTACK, 1, 0, 2), 30.0)
        self.assertEqual(e.throttled_count, 1)
        self.assertEqual(e.render(60.0), (22, 40))
        e.on_packet(VibPacket(VEV_FONT, FONT_FLAG_PLAYER_ATTACK, 1, 0, 3), 60.0)
        self.assertEqual(e.render(60.0), (55, 100))
        e2 = HapticEngine(cfg())
        e2.on_packet(VibPacket(VEV_TARGET_DIE, 100, 1, 0, 1), 0.0)
        e2.on_packet(VibPacket(VEV_FONT, FONT_FLAG_PLAYER_ATTACK, 1, 0, 2), 0.0)
        self.assertEqual(e2.render(0.0), (85, 100))  # max, not sum
    def test_unknown_ignored_and_max_strength_clamp(self):
        e = HapticEngine(cfg(max_strength=50))
        e.on_packet(VibPacket(999, 0, 1, 0, 1), 0.0)
        self.assertEqual(e.render(0.0), (0, 0))
        e.on_packet(VibPacket(VEV_FONT, FONT_FLAG_PLAYER_ATTACK, 1, 0, 2), 0.0)
        self.assertEqual(e.render(0.0), (28, 50))

if __name__ == "__main__":
    unittest.main()
```

> 注：`test_throttle_and_max_not_sum` 中 30ms 第二包被节流，60ms 时只有第一包，弱马达 `round(100*0.4)=40`、强马达 `round(55*0.4)=22`；60ms 新包被接受后输出回到峰值 `(55,100)`；不同事件同时活跃时逐马达取最大值。

- [ ] **Step 2: Run test to verify it fails**

Run: `python3 -m unittest discover -s tests -p 'test_vibration_mapping.py' -v`
Expected: FAIL with `ModuleNotFoundError: No module named 'vibration.mapping'`

- [ ] **Step 3: Implement `vibration/mapping.py`**

实现 `_Pulse(start_ms, duration_ms, strong, weak)` 与 `HapticEngine`；`on_packet` 先按事件生成候选 `(kind_key, gain, duration, throttle)`，检查 `now_ms - last[kind_key] >= throttle`，拒绝则 `throttled_count += 1`；接受则 `accepted_count += 1`、记录 last、append 脉冲。`render` 清理过期脉冲并对每个马达取活跃脉冲最大值，先按 `max_strength` 主强度百分比缩放（`value * max_strength / 100`），再截断到 `0..max_strength` 并 `round`。精确断言以 `test_throttle_and_max_not_sum` 为准。

- [ ] **Step 4: Run test to verify it passes**

Run: `python3 -m unittest discover -s tests -p 'test_vibration_mapping.py' -v`
Expected: PASS (5 tests)

- [ ] **Step 5: Commit**

```bash
git add vibration/mapping.py tests/test_vibration_mapping.py
git commit -m "feat(vibration): map 90JP events to decaying dual-motor pulses"
```

---

### Task 4: Linux evdev FF_RUMBLE 后端

**Files:**
- Create: `vibration/evdev_ff.py`
- Test: `tests/test_vibration_evdev_ff.py`

**Interfaces:**
- Consumes: 无（标准库 `ctypes`/`fcntl`/`os`/`struct`/`pathlib`）
- Produces:
  - 常量 `EV_FF=0x15`, `FF_RUMBLE=0x50`, `EVIOCSFF=0x40304580`, `EVIOCRMFF=0x40044581`
  - `parse_ff_capability(text: str) -> bool`：sysfs `capabilities/ff` 文本（如 `"10000 0"`）是否含 bit 80（`FF_RUMBLE`）
  - `find_rumble_device(sys_root: Path = Path("/sys/class/input"), dev_root: Path = Path("/dev/input")) -> str | None`：扫描 `event*`，优先 `device/name` 含 `X-Box 360 pad` 的 FF_RUMBLE 设备，否则第一个可写 FF_RUMBLE 设备；没有返回 `None`
  - `class RumbleDeviceError(RuntimeError)`
  - `class FFDevice`:
    - `__init__(self, path: str)`
    - `set_rumble(self, strong_pct: int, weak_pct: int, duration_ms: int = 120) -> None`：0..100 → 0..65535（`int(round(pct * 65535 / 100))`）；上传/更新 `FF_RUMBLE` 效果并播放；`(0,0)` 发送停止
    - `close(self) -> None`：停止并关闭 fd
  - ioctl 结构布局：`FFEffect` 总大小 48 字节，`type=0x50`、`id=-1`（首次上传后由内核写回 id）、`direction=0`、`trigger=(0,0)`、`replay=(duration_ms,0)`、`u.rumble.strong_magnitude`/`weak_magnitude` 在偏移 16/18；`input_event` 用 `<qqHHi>` 24 字节写 `type=EV_FF, code=effect_id, value=1/0`。

- [ ] **Step 1: Write the failing test**

```python
# tests/test_vibration_evdev_ff.py
import ctypes, struct, sys, tempfile, unittest
from pathlib import Path
from unittest import mock
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import vibration.evdev_ff as ff

class EvdevTests(unittest.TestCase):
    def test_parse_ff_capability(self):
        self.assertTrue(ff.parse_ff_capability("10000 0"))
        self.assertFalse(ff.parse_ff_capability("0 0"))
        self.assertFalse(ff.parse_ff_capability(""))

    def test_find_device_prefers_xbox_and_requires_ff(self):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d); sysr = root/"sys"; devr = root/"dev"
            (devr).mkdir(parents=True)
            def mk(n, name, ffcap, writable=True):
                base = sysr/"input"/f"event{n}"/"device"
                (base/"capabilities").mkdir(parents=True)
                (base/"name").write_text(name)
                (base/"capabilities"/"ff").write_text(ffcap)
                p = devr/f"event{n}"
                p.write_text("")
                return p
            mk(4, "Valve Software Steam Controller", "0 0")
            mk(10, "Microsoft X-Box 360 pad 0", "10000 0")
            self.assertEqual(ff.find_rumble_device(sysr, devr), str(devr/"event10"))
            (sysr/"input"/"event10"/"device"/"capabilities"/"ff").write_text("0 0")
            self.assertIsNone(ff.find_rumble_device(sysr, devr))

    def test_effect_layout_and_upload_play(self):
        self.assertEqual(ctypes.sizeof(ff.FFEffect), 48)
        self.assertEqual(ff.EVIOCSFF, 0x40304580)
        effects = []
        events = []
        def fake_ioctl(fd, req, buf, mutate=False):
            if req == ff.EVIOCSFF:
                data = bytes(buf)
                eff_id = struct.unpack_from("<h", data, 2)[0]
                if eff_id == -1:
                    eff_id = 7
                    if mutate:
                        struct.pack_into("<h", buf, 2, eff_id)
                length = struct.unpack_from("<H", data, 10)[0]
                strong, weak = struct.unpack_from("<HH", data, 16)
                effects.append((eff_id, length, strong, weak))
            return 0
        def fake_write(fd, data):
            events.append(data); return len(data)
        with mock.patch.object(ff.os, "open", return_value=12), \
             mock.patch.object(ff.fcntl, "ioctl", side_effect=fake_ioctl), \
             mock.patch.object(ff.os, "write", side_effect=fake_write), \
             mock.patch.object(ff.os, "close"):
            dev = ff.FFDevice("/dev/input/event10")
            dev.set_rumble(50, 25)
            self.assertEqual(effects[0], (7, 120, 32768, 16384))
            self.assertEqual(len(events[0]), 24)
            self.assertEqual(struct_unpack_ff(events[0]), (ff.EV_FF, 7, 1))
            dev.set_rumble(0, 0)
            self.assertEqual(struct_unpack_ff(events[-1]), (ff.EV_FF, 7, 0))
            dev.close()

def struct_unpack_ff(data):
    import struct
    _, _, typ, code, val = struct.unpack("<qqHHi", data)
    return typ, code, val

if __name__ == "__main__":
    unittest.main()
```

- [ ] **Step 2: Run test to verify it fails**

Run: `python3 -m unittest discover -s tests -p 'test_vibration_evdev_ff.py' -v`
Expected: FAIL with `ModuleNotFoundError: No module named 'vibration.evdev_ff'`

- [ ] **Step 3: Implement `vibration/evdev_ff.py`**

用 `ctypes.Structure`/`Union` 定义 48 字节 `FFEffect`（`type c_uint16, id c_int16, direction c_uint16, trigger c_uint16*2, replay c_uint16*2, pad c_uint16, u` 联合中 `rumble` 与 32 字节 raw），确保 `sizeof == 48` 且 `rumble` 偏移 16。`FFDevice.__init__` 用 `os.open(path, os.O_RDWR | os.O_NONBLOCK)`；`set_rumble` 将 `FFEffect` 序列化为 48 字节 `bytearray`（`replay[0]=duration_ms`，首次 `id=-1`，之后沿用内核回写 id），用 `fcntl.ioctl(fd, EVIOCSFF, buf, True)` 上传并从 `buf[2:4]` 读回 id，随后写 24 字节 `input_event`；`(0,0)` 时只写停止事件；任何 `OSError` 先尝试写停止事件并关闭 fd，再抛 `RumbleDeviceError`。`close` 幂等。`find_rumble_device` 用 `Path` 遍历，读文件异常跳过，检查 `/dev/input/eventN` 存在且 `os.access(path, os.W_OK)`。

- [ ] **Step 4: Run test to verify it passes**

Run: `python3 -m unittest discover -s tests -p 'test_vibration_evdev_ff.py' -v`
Expected: PASS (3 tests)

- [ ] **Step 5: 真机确认（Deck 游戏模式/桌面模式 Steam 运行时）**

Run: `python3 - <<'PY'`（或实现后提供的 `python3 -m vibration.evdev_ff --test-pulse` 入口，若实现该入口）
先确认存在虚拟手柄：`ls /sys/class/input/event*/device/name` / `grep . /sys/class/input/event*/device/capabilities/ff`；用 `ff.DEVICE = ff.find_rumble_device()` 对设备发 `set_rumble(40,20,120)`，应感到一次短震动且 120ms 后停止；若无效，先记录 `event10` 名称和能力位再排查，不要继续后续手感调参。

- [ ] **Step 6: Commit**

```bash
git add vibration/evdev_ff.py tests/test_vibration_evdev_ff.py
git commit -m "feat(vibration): add Linux evdev FF_RUMBLE backend with device discovery"
```

---

### Task 5: 宿主机震动守护进程

**Files:**
- Create: `vibration/daemon.py`
- Test: `tests/test_vibration_daemon.py`

**Interfaces:**
- Consumes: `vibration.protocol.*`, `vibration.config.load_config`, `vibration.mapping.HapticEngine`, `vibration.evdev_ff.find_rumble_device/FFDevice/RumbleDeviceError`
- Produces:
  - `class NullBackend`: `set_rumble(strong:int, weak:int) -> None`（记录 `last` 属性用于 dry-run/测试）
  - `class VibrationDaemon`:
    - `__init__(self, config: VibrationConfig, backend, sock: socket.socket | None = None)`
    - `step(self, now_ms: float) -> tuple[int, int]`：非阻塞读取当前可用 UDP 报文（最多 64 个，每个最多 64 字节），调用 `engine.on_packet`；计算 `strong, weak = engine.render(now_ms)`；与上次输出不同才调用 `backend.set_rumble(strong, weak)`；后端抛 `RumbleDeviceError/OSError` 时记录错误并禁用 backend（之后不再调用）；返回当前输出
    - 统计属性 `received_packets`, `bad_packets`, `backend_errors`
    - `run_forever(self, stop_requested: Callable[[], bool] | None = None) -> None`：`sock.settimeout(config.pulse_refresh_ms / 1000.0)`，循环 `step(time.monotonic()*1000)`，捕获 `KeyboardInterrupt`/`SIGTERM` 并安全停止马达、关闭 backend/socket
  - CLI `main(argv: list[str] | None = None) -> int`：参数 `--config PATH`、`--port N`（覆盖配置）、`--device PATH|auto`（覆盖配置）、`--dry-run`、`--log-file PATH`、`--idle-exit SEC`；绑定 `127.0.0.1:<port>`；找不到设备或设备打开失败时写日志并返回 0（不阻断游戏）；`DNF_VIBRATION=0` 由启动脚本处理，不在 daemon 内重复。

- [ ] **Step 1: Write the failing test**

```python
# tests/test_vibration_daemon.py
import socket, sys, unittest
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from vibration.config import VibrationConfig
from vibration.daemon import VibrationDaemon
from vibration.protocol import encode_packet, VibPacket, VEV_FONT, FONT_FLAG_PLAYER_ATTACK

class FakeBackend:
    def __init__(self): self.calls = []
    def set_rumble(self, strong, weak): self.calls.append((strong, weak))
    def close(self): pass

class DaemonTests(unittest.TestCase):
    def setUp(self):
        self.srv = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        self.srv.bind(("127.0.0.1", 0)); self.srv.setblocking(False)
        self.port = self.srv.getsockname()[1]
        self.cli = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        cfg = VibrationConfig(hit_gain=1.0, hit_duration_ms=100, hit_throttle_ms=0,
                              pulse_refresh_ms=15)
        self.backend = FakeBackend()
        self.daemon = VibrationDaemon(cfg, self.backend, sock=self.srv)
        self.daemon.sock = self.srv
    def tearDown(self):
        self.srv.close(); self.cli.close()
    def test_udp_packet_drives_backend_and_decays(self):
        self.cli.sendto(encode_packet(VibPacket(VEV_FONT, FONT_FLAG_PLAYER_ATTACK, 1, 0, 1)),
                        ("127.0.0.1", self.port))
        self.assertEqual(self.daemon.step(0.0), (55, 100))
        self.assertEqual(self.backend.calls[-1], (55, 100))
        self.assertEqual(self.daemon.step(50.0), (28, 50))
        self.assertEqual(self.daemon.step(100.0), (0, 0))
        self.assertEqual(self.backend.calls[-1], (0, 0))
        self.assertEqual(self.daemon.received_packets, 1)
    def test_bad_packet_ignored_and_no_backend_error(self):
        self.cli.sendto(b"bad", ("127.0.0.1", self.port))
        self.assertEqual(self.daemon.step(0.0), (0, 0))
        self.assertEqual(self.daemon.bad_packets, 1)
    def test_backend_error_disables_backend(self):
        class Bad:
            def set_rumble(self, s, w): raise OSError("ioctl failed")
        self.daemon.backend = Bad()
        self.cli.sendto(encode_packet(VibPacket(VEV_FONT, FONT_FLAG_PLAYER_ATTACK, 1, 0, 1)),
                        ("127.0.0.1", self.port))
        self.assertEqual(self.daemon.step(0.0), (55, 100))
        self.assertEqual(self.daemon.backend_errors, 1)
        self.assertEqual(self.daemon.step(20.0), (44, 80))  # 无 backend 也不崩溃

if __name__ == "__main__":
    unittest.main()
```

- [ ] **Step 2: Run test to verify it fails**

Run: `python3 -m unittest discover -s tests -p 'test_vibration_daemon.py' -v`
Expected: FAIL with `ModuleNotFoundError: No module named 'vibration.daemon'`

- [ ] **Step 3: Implement `vibration/daemon.py`**

实现 `VibrationDaemon.step` 先 `while` 非阻塞 `recvfrom(64)` 最多 64 次；`socket.timeout`/`BlockingIOError` 结束收包；每个数据报 `decode_packet`，无效则 `bad_packets += 1`，有效则 `received_packets += 1` + `engine.on_packet(packet, now_ms)`。后端调用只在 `(strong,weak) != last_output` 时执行；捕获任何 `Exception`（限定 `RumbleDeviceError`, `OSError`）记录日志/计数并设 `self._backend = None`。CLI 用 `argparse`；信号用 `signal.signal(SIGTERM, handler)`；退出前尝试 `backend.set_rumble(0,0)` 和 `backend.close()`；`--log-file` 不存在则创建，写时间戳+关键事件/每 5000ms 统计，不写敏感信息。`--dry-run` 使用 `NullBackend` 无需设备。

- [ ] **Step 4: Run test to verify it passes**

Run: `python3 -m unittest discover -s tests -p 'test_vibration_daemon.py' -v`
Expected: PASS (3 tests)

- [ ] **Step 5: Commit**

```bash
git add vibration/daemon.py tests/test_vibration_daemon.py
git commit -m "feat(vibration): add host UDP daemon with safe backend fallback"
```

---

### Task 6: DLL UDP 采集 MOD 与构建/打包

**Files:**
- Create: `vibration/dll/src/dfovib.c`、`hooks.c`、`hooks.h`、`hooks_asm.s`、`arad_user_plugin.h`、`common/vib_protocol.h`（从本地 `~/Projects/其他资源/（适配ACT手柄震动+映射）DfoVibration-Sorahk_R2.21/90JP-MOD/DLL源码/` 的 v3.0.2 hook-stable 源码复制并保留署名）
- Create: `vibration/dll/src/transport_udp.h`
- Create: `vibration/dll/src/transport_udp.c`
- Create: `vibration/dll/build.sh`
- Create: `vibration/dll/pack-mod.sh`
- Create: `vibration/mod/version.json`
- Create: `vibration/mod/collector/version.json`
- Test: `tests/test_vibration_dll_contract.py`
- Modify: `.gitignore`（追加 `vibration/dist/`）

**Interfaces:**
- Consumes: 协议常量（`VIB_UDP_PORT=47990`、magic `V1B\0`、16 字节包）
- Produces:
  - `vibration/mod/version.json`：`{"schemaVersion":1,"kind":"collection","id":"arad.deck-vibration","name":"手柄震动 (Deck)","version":"0.1.0","moduleOrder":["arad.deck-vibration.collector"]}`
  - `vibration/mod/collector/version.json`：`{"schemaVersion":1,"kind":"mod","id":"arad.deck-vibration.collector","name":"震动事件采集 (Deck)","version":"0.1.0","dll":{"entry":"DfoVibrationDeck.dll"}}`（无 sidecar）
  - `vibration/dll/src/transport_udp.h`：`#define VIB_UDP_PORT 47990`、`#define VIB_PACKET_MAGIC { 'V','1','B',0 }`、`#define VIB_PACKET_SIZE 16`、`int vib_udp_open(void); void vib_udp_send(unsigned type, unsigned strength, unsigned tick, unsigned count); void vib_udp_close(void);`
  - `vibration/dll/build.sh`：`I686_GCC` 可覆盖编译器；产物 `vibration/dist/DfoVibrationDeck.dll`
  - `vibration/dll/pack-mod.sh`：构建后生成 `vibration/dist/deck-vibration-0.1.0.zip`，含根 `version.json`、`collector/version.json`、`collector/DLL/DfoVibrationDeck.dll`

- [ ] **Step 1: Write the failing contract test**

```python
# tests/test_vibration_dll_contract.py
import json, subprocess, sys, unittest
from pathlib import Path
ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from vibration.protocol import DEFAULT_PORT, PACKET_SIZE

class DLLContractTests(unittest.TestCase):
    def test_header_constants_match_python_protocol(self):
        h = (ROOT/"vibration/dll/src/transport_udp.h").read_text(encoding="utf-8")
        self.assertIn(f"#define VIB_UDP_PORT {DEFAULT_PORT}", h)
        self.assertIn(f"#define VIB_PACKET_SIZE {PACKET_SIZE}", h)
        self.assertIn("VIB_PACKET_MAGIC", h)

    def test_mod_metadata(self):
        root = json.loads((ROOT/"vibration/mod/version.json").read_text(encoding="utf-8"))
        sub = json.loads((ROOT/"vibration/mod/collector/version.json").read_text(encoding="utf-8"))
        self.assertEqual(root["kind"], "collection")
        self.assertEqual(root["id"], "arad.deck-vibration")
        self.assertEqual(root["moduleOrder"], ["arad.deck-vibration.collector"])
        self.assertEqual(sub["kind"], "mod")
        self.assertEqual(sub["id"], "arad.deck-vibration.collector")
        self.assertEqual(sub["dll"]["entry"], "DfoVibrationDeck.dll")
        self.assertFalse((ROOT/"vibration/mod/collector/DLL/DfoVibrationDeck.dll.arad.json").exists())

    def test_scripts_syntax(self):
        for rel in ["vibration/dll/build.sh", "vibration/dll/pack-mod.sh"]:
            subprocess.run(["bash", "-n", str(ROOT/rel)], check=True)

if __name__ == "__main__":
    unittest.main()
```

- [ ] **Step 2: Run test to verify it fails**

Run: `python3 -m unittest discover -s tests -p 'test_vibration_dll_contract.py' -v`
Expected: FAIL（缺少 `vibration/dll/src/transport_udp.h` / mod 元数据）

- [ ] **Step 3: 复制源码并实现 UDP 传输与构建/打包**

复制 90JP v3.0.2 hook-stable 源码后做最小改动：

1. `transport_udp.c`：`WSAStartup(MAKEWORD(2,2))`、`socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)`、`sockaddr_in` 指向 `127.0.0.1:VIB_UDP_PORT`；`vib_udp_send` 按 `<4sBBHII>` 小端手动写 16 字节（magic `V1B\0`、type/strength 截断到 u8、count 截断到 u16 且 0→1、tick、全局递增 seq），`sendto` 失败静默；`vib_udp_close` closesocket/WSACleanup。
2. 修改 `dfovib.c`：用 `vib_udp_open`/`vib_udp_close` 替换共享内存创建/映射；`vib_collect(type,strength,tick,count)` 改为调用 `vib_udp_send`；日志文件改到 `aradLog\DfoVibrationDeck.log`（先建目录），保留原有 hook 安装、bootstrap 线程、导出函数和日志语句。删除不再用的 shm/ring 逻辑但不要改动 hooks.c 的锚点和签名。
3. `build.sh`：`set -euo pipefail`；`GCC=${I686_GCC:-i686-w64-mingw32-gcc}`；`command -v "$GCC"` 必须存在否则报错提示；使用 `-m32 -O2 -ffreestanding -fno-builtin -fno-stack-protector -Wall -Wextra -Wno-unused-parameter -nostdlib -Wl,--entry=_DllMain@12 -shared ... -lws2_32 -luser32 -lkernel32` 编译 `dfovib.c hooks.c hooks_asm.s transport_udp.c` 到 `vibration/dist/DfoVibrationDeck.dll`。
4. `pack-mod.sh`：调用 `build.sh`（可设 `VIB_SKIP_BUILD=1` 跳过），创建临时目录复制 `vibration/mod/version.json`、`vibration/mod/collector/version.json`、`vibration/dist/DfoVibrationDeck.dll` 到 `collector/DLL/`，`zip -qr` 生成 `vibration/dist/deck-vibration-0.1.0.zip`，最后 `unzip -l` 校验写出提示。

- [ ] **Step 4: Build and verify DLL + MOD ZIP**

Run:
```bash
# 若本机无 i686-w64-mingw32-gcc，可用容器临时编译：
# podman run --rm -v "$PWD":/src -w /src fedora:44 bash -c 'dnf -y install mingw32-gcc mingw32-binutils && bash /src/vibration/dll/build.sh'
bash vibration/dll/build.sh
bash vibration/dll/pack-mod.sh
file vibration/dist/DfoVibrationDeck.dll        # 期望 PE32 executable (DLL) Intel 80386
objdump -p vibration/dist/DfoVibrationDeck.dll | grep -E 'AradPluginInitializeV1|AradPluginShutdownV1|VibPluginLoaded|VibPluginDeinit'
unzip -l vibration/dist/deck-vibration-0.1.0.zip
```
Expected: DLL 为 PE32 x86 DLL，四个导出存在；ZIP 仅含约定 3 个文件且无 `.arad.json`。

- [ ] **Step 5: Run contract test to verify pass**

Run: `python3 -m unittest discover -s tests -p 'test_vibration_dll_contract.py' -v`
Expected: PASS (3 tests)

- [ ] **Step 6: Commit**

```bash
git add vibration/dll vibration/mod tests/test_vibration_dll_contract.py .gitignore
git commit -m "feat(vibration): fork 90JP collector DLL to UDP transport and 1.8.1 MOD package"
```

---

### Task 7: `deck/dnf-start.sh` 自动启停集成

**Files:**
- Modify: `deck/dnf-start.sh`
- Create: `tests/dnf-start-vibration.sh`
- Test: `tests/dnf-start-vibration.sh`

**Interfaces:**
- Consumes: `vibration/daemon.py`（启动脚本使用 `$REPO/vibration/daemon.py`）
- Produces:
  - `vibration_start()`：`DNF_VIBRATION`（默认 `1`）为 `0` 时写日志并跳过；脚本不存在时写日志跳过；幂等停止旧实例后用 `nohup python3` 启动 daemon（传 `--log-file "${VIB_LOG:-/tmp/dnf-vibration.log}"`），`$!` 写 `${VIB_PIDFILE:-/tmp/dnf-vibration.pid}`，记录日志 `振动守护进程已启动 pid=...`
  - `vibration_stop()`：读 pidfile，仅当内容为纯数字时 `kill`，用 `wait "$pid" 2>/dev/null || true` 收尾后删除 pidfile；无 pidfile/空/非数字也安全返回；幂等
  - `cleanup()` 开头调用 `vibration_stop`
  - `main()` 在 `start_aradserver` 成功后（进入模式分支前）调用 `vibration_start`

- [ ] **Step 1: Write the failing shell test**

```bash
#!/usr/bin/env bash
# tests/dnf-start-vibration.sh
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/repo/vibration"
cat >"$TMP/repo/vibration/daemon.py" <<'PY'
import sys, time
log = sys.argv[sys.argv.index("--log-file")+1] if "--log-file" in sys.argv else "/dev/null"
with open(log, "a", encoding="utf-8") as f:
    f.write("stub-daemon-started\n")
time.sleep(30)
PY
export LOG="$TMP/dnf-start.log"
export VIB_PIDFILE="$TMP/vib.pid"
export VIB_LOG="$TMP/vib.log"
# shellcheck disable=SC1091
source "$ROOT/deck/dnf-start.sh"
REPO="$TMP/repo"
fail(){ echo "FAIL: $*" >&2; exit 1; }
pass(){ echo "PASS: $*"; }

DNF_VIBRATION=0 vibration_start
[ -f "$VIB_PIDFILE" ] && fail "disabled should not create pidfile"
pass "DNF_VIBRATION=0 skips daemon"

vibration_start
[ -f "$VIB_PIDFILE" ] || fail "pidfile missing"
pid1=$(cat "$VIB_PIDFILE")
kill -0 "$pid1" 2>/dev/null || fail "daemon not alive"
grep -q "stub-daemon-started" "$VIB_LOG" || fail "daemon log missing"
pass "vibration_start launches daemon"

vibration_start
pid2=$(cat "$VIB_PIDFILE")
[ "$pid2" != "$pid1" ] || fail "second start should replace old daemon"
sleep 0.2
kill -0 "$pid1" 2>/dev/null && fail "old daemon still alive"
pass "vibration_start is idempotent/replaces old daemon"

vibration_stop
[ ! -f "$VIB_PIDFILE" ] || fail "pidfile not removed"
sleep 0.2
kill -0 "$pid2" 2>/dev/null && fail "daemon still alive after stop"
pass "vibration_stop stops daemon and cleans pidfile"
vibration_stop
pass "vibration_stop is idempotent"
```

- [ ] **Step 2: Run test to verify it fails**

Run: `bash tests/dnf-start-vibration.sh`
Expected: FAIL (`vibration_start: command not found` or pidfile missing)

- [ ] **Step 3: Modify `deck/dnf-start.sh`**

在函数区新增 `vibration_start`/`vibration_stop`（用 `${VIB_PIDFILE:-/tmp/dnf-vibration.pid}`/`${VIB_LOG:-/tmp/dnf-vibration.log}`；启动用 `nohup python3 ... &`，`$!` 记录 pid），在 `cleanup()` 最前面调用 `vibration_stop`，在 `main()` 的 `start_aradserver || { cleanup; exit 1; }` 之后调用 `vibration_start`。保持 `set -u` 兼容，不改变已有快速重试逻辑。

- [ ] **Step 4: Run tests to verify pass**

Run:
```bash
bash -n deck/dnf-start.sh
bash tests/dnf-start-vibration.sh
bash tests/dnf-start-fast-retry.sh
```
Expected: 新测试全部 PASS；既有 fast-retry 测试仍 PASS；`bash -n` 无输出。

- [ ] **Step 5: Commit**

```bash
git add deck/dnf-start.sh tests/dnf-start-vibration.sh
git commit -m "feat(deck): auto start/stop vibration daemon in dnf-start.sh"
```

---

### Task 8: 文档、示例配置与 Deck 验收步骤

**Files:**
- Create: `vibration/dnf-vibration.toml.example`
- Create: `vibration/README.md`
- Create: `docs/vibration.md`
- Modify: `docs/README.md`（索引加一行 `[vibration.md](vibration.md)`）
- Modify: `README.md`（文档索引/说明加震动条目，不承诺未验证效果）
- Modify: `deck/README.md`（环境变量表加 `DNF_VIBRATION` 默认 1、`0` 禁用；说明 1.8.1 首次仍需管理页）

**Interfaces:**
- Consumes: Tasks 1-7 的所有最终路径/命令/日志名
- Produces: 可复制的配置示例、安装/验收/回退文档；不改变代码行为

- [ ] **Step 1: Write the docs/example/config**

`vibration/dnf-vibration.toml.example` 列出 `[vibration]` 全部字段与默认值并写清每项单位/范围。`vibration/README.md` 说明架构、依赖（Python 3.11+ stdlib、DLL 构建所需 MinGW）、构建命令 `bash vibration/dll/build.sh && bash vibration/dll/pack-mod.sh`、安装（复制 `deck-vibration-0.1.0.zip` 到客户端 `MOD/`，桌面模式管理页确认声明→MOD 页扫描→勾选`手柄震动 (Deck)`→按提示重建运行方案）、运行（`bash deck/dnf-start.sh` 自动启动；`DNF_VIBRATION=0` 禁用；日志 `/tmp/dnf-vibration.log` 与 `aradLog/DfoVibrationDeck.log`）、故障排查（无设备/无事件/卡持续震动如何 `kill` + `--stop`）、回退（取消勾选/移除 ZIP/`DNF_VIBRATION=0`）。`docs/vibration.md` 记录设计决策、已验证环境事实、协议表、事件映射表、验收记录占位与回退。

- [ ] **Step 2: Manual Deck end-to-end acceptance（必须实机做一次并记录结果）**

按顺序：
1. 停止旧服务：`bash deck/dnf-start.sh --stop`（确认无 7001/10010）。
2. 构建并复制 MOD：
   `bash vibration/dll/build.sh && bash vibration/dll/pack-mod.sh && cp vibration/dist/deck-vibration-0.1.0.zip "$HOME/.wine-90jp/drive_c/users/deck/Desktop/Games/dnf-90jp/DNF_JP_90_Full/MOD/"`
3. 桌面模式打开管理页：由**用户本人**完成 1.8.1 新版声明确认；MOD 页重新扫描，勾选 `手柄震动 (Deck)`，按页面提示完成升级/重建；确认现有 NPK 和小魔女 MOD 未被改动。
4. 启动游戏并观察：`vibration log` 出现 daemon 启动与 UDP 事件；`aradLog/DfoVibrationDeck.log` 出现 `========== DfoVibrationJP v3.0.2-hook-stable init`、`shm/udp` 类似初始化日志、`[HOOK] stable install result=3 active=3`（若 Wine 下被拒绝则记录原文并停止验收，不修改游戏强行绕过）。
5. 进入副本实战：普攻命中、受击、怪物死亡、技能/震屏时手柄有对应震动，无卡顿、无持续长震、退出游戏后震动停止。
6. 降级检查：`DNF_VIBRATION=0 bash deck/dnf-start.sh` 不启动 daemon；`bash deck/dnf-start.sh --stop` 后 `pgrep -af 'vibration/daemon.py'` 为空；杀掉 daemon 后再退出游戏无残留震动。
7. 把实际结果（时间、日志关键行、观察结论、Wine hook 是否成功）补写到 `docs/vibration.md` 的验收记录。

- [ ] **Step 3: Verify all automated tests**

Run:
```bash
python3 -m unittest discover -s tests -p 'test_vibration_*.py' -v
bash tests/dnf-start-vibration.sh
bash tests/dnf-start-fast-retry.sh
```
Expected: 全部 PASS。

- [ ] **Step 4: Commit**

```bash
git add vibration/dnf-vibration.toml.example vibration/README.md docs/vibration.md docs/README.md README.md deck/README.md
git commit -m "docs(vibration): document Deck vibration build, install, acceptance and rollback"
```

---

## Self-Review

- **Spec coverage:** 目标、已验证环境、架构、UDP 协议、事件映射、evdev FF、组件文件、约束、验收标准、回退均有对应 Task（1-8）。
- **Step scan:** 每个 Task 先写失败测试、运行失败、最小实现、运行通过、提交；手动 Deck 步骤单独列出预期结果，无 “TBD/适当处理”。
- **Type consistency:** `VibPacket(kind,strength,count,tick,seq)`、`HapticEngine.on_packet/render`、`VibrationConfig` 字段、`FFDevice.set_rumble`、`VibrationDaemon.step`、`vibration_start/stop` 名称在相邻 Task 间一致。
- **Review Focus:** 5 个风险点均落到测试：bad packet/无事件（Task1/5）、缺设备（Task4）、后端 ioctl 错误（Task4/5）、节流与高频（Task3/5）、禁用/幂等清理（Task7）。
- **Proportion:** 计划给出接口、精确断言与关键算法，不粘贴完整实现；实现者可按测试驱动补全。
- **执行注意：** Task 4 Step 5 真实震动测试需要 Deck 上 Steam Input 虚拟手柄存在；Task 6 Step 4 首次构建可能需要安装 `i686-w64-mingw32-gcc`/使用临时容器；Task 8 首次 1.8.1 管理页确认必须由用户本人完成。
