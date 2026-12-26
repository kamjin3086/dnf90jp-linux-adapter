"""Validated TOML configuration for the vibration host daemon."""

from dataclasses import dataclass, fields
from pathlib import Path
import tomllib

from .protocol import DEFAULT_PORT

_GAIN_RANGE = (0.0, 2.0)
_GAIN_FIELDS = frozenset({"hit_gain", "hurt_gain", "death_gain", "skill_gain"})
_INT_FIELD_BOUNDS = {
    "port": (1, 65535),
    "max_strength": (0, 100),
    "hit_duration_ms": (1, 5000),
    "hurt_duration_ms": (1, 5000),
    "death_duration_ms": (1, 5000),
    "skill_duration_ms": (1, 5000),
    "hit_throttle_ms": (1, 5000),
    "hurt_throttle_ms": (1, 5000),
    "death_throttle_ms": (1, 5000),
    "skill_throttle_ms": (1, 5000),
    "pulse_refresh_ms": (1, 5000),
}


@dataclass(frozen=True)
class VibrationConfig:
    enabled: bool = True
    port: int = DEFAULT_PORT
    device: str = "auto"
    max_strength: int = 100
    hit_gain: float = 0.45
    hurt_gain: float = 0.70
    death_gain: float = 0.65
    skill_gain: float = 0.55
    hit_duration_ms: int = 60
    hurt_duration_ms: int = 120
    death_duration_ms: int = 140
    skill_duration_ms: int = 90
    hit_throttle_ms: int = 35
    hurt_throttle_ms: int = 80
    death_throttle_ms: int = 45
    skill_throttle_ms: int = 60
    pulse_refresh_ms: int = 15


def _checked_bool(name: str, value: object) -> bool:
    if type(value) is not bool:
        raise ValueError(f"{name} must be a boolean, got {value!r}")
    return value


def _checked_int(name: str, value: object) -> int:
    if type(value) is not int:
        raise ValueError(f"{name} must be an integer, got {value!r}")
    low, high = _INT_FIELD_BOUNDS[name]
    if not low <= value <= high:
        raise ValueError(f"{name}={value!r} out of range {low}..{high}")
    return value


def _checked_gain(name: str, value: object) -> float:
    # bool is an int subclass, so reject it explicitly before accepting numbers.
    if type(value) is bool or not isinstance(value, (int, float)):
        raise ValueError(f"{name} must be a number, got {value!r}")
    gain = float(value)
    low, high = _GAIN_RANGE
    if not low <= gain <= high:
        raise ValueError(f"{name}={value!r} out of range {low}..{high}")
    return gain


def _checked_device(value: object) -> str:
    if type(value) is not str or not value.strip():
        raise ValueError(f"device must be a non-empty string, got {value!r}")
    return value


def _parse_vibration_table(table: dict[str, object]) -> VibrationConfig:
    known = {field.name for field in fields(VibrationConfig)}
    unknown = set(table) - known
    if unknown:
        raise ValueError(f"unknown [vibration] keys: {', '.join(sorted(unknown))}")

    values: dict[str, object] = {}
    for key, value in table.items():
        if key == "enabled":
            values[key] = _checked_bool(key, value)
        elif key == "device":
            values[key] = _checked_device(value)
        elif key in _GAIN_FIELDS:
            values[key] = _checked_gain(key, value)
        else:
            values[key] = _checked_int(key, value)
    return VibrationConfig(**values)


def load_config(path: str | Path | None = None) -> VibrationConfig:
    if path is None:
        return VibrationConfig()
    config_path = Path(path)
    try:
        text = config_path.read_text(encoding="utf-8")
    except FileNotFoundError:
        return VibrationConfig()

    document = tomllib.loads(text)
    unexpected = set(document) - {"vibration"}
    if unexpected:
        raise ValueError(f"unknown top-level keys: {', '.join(sorted(unexpected))}")
    table = document.get("vibration", {})
    if not isinstance(table, dict):
        raise ValueError(f"[vibration] must be a table, got {table!r}")
    return _parse_vibration_table(table)
