"""Event-to-haptic mapping engine for the host vibration daemon."""

from dataclasses import dataclass

from .config import VibrationConfig
from .protocol import (
    FONT_FLAG_PLAYER_ATTACK,
    FONT_FLAG_PLAYER_HIT,
    VEV_CRIT_SHAKE,
    VEV_FINAL_KILL,
    VEV_FONT,
    VEV_KILL,
    VEV_SKILL_HIT,
    VEV_TARGET_DIE,
    VibPacket,
)

_DEATH_KINDS = frozenset({VEV_TARGET_DIE, VEV_FINAL_KILL})
_SKILL_KINDS = frozenset({VEV_KILL, VEV_CRIT_SHAKE, VEV_SKILL_HIT})


@dataclass(frozen=True)
class _Pulse:
    start_ms: float
    duration_ms: int
    strong: float
    weak: float


@dataclass(frozen=True)
class _EventRule:
    key: str
    strong_coeff: float
    weak_coeff: float
    gain: float
    duration_ms: int
    throttle_ms: int


class HapticEngine:
    """Turn 90JP events into decaying dual-motor pulses."""

    def __init__(self, config: VibrationConfig):
        self._config = config
        self._pulses: list[_Pulse] = []
        self._last_accepted_ms: dict[str, float] = {}
        self.accepted_count = 0
        self.throttled_count = 0

    def _rules(self, packet: VibPacket) -> list[_EventRule]:
        config = self._config
        rules: list[_EventRule] = []
        if packet.kind == VEV_FONT:
            if packet.strength & FONT_FLAG_PLAYER_ATTACK:
                rules.append(
                    _EventRule(
                        key="hit",
                        strong_coeff=0.55,
                        weak_coeff=1.0,
                        gain=config.hit_gain,
                        duration_ms=config.hit_duration_ms,
                        throttle_ms=config.hit_throttle_ms,
                    )
                )
            if packet.strength & FONT_FLAG_PLAYER_HIT:
                rules.append(
                    _EventRule(
                        key="hurt",
                        strong_coeff=1.0,
                        weak_coeff=0.55,
                        gain=config.hurt_gain,
                        duration_ms=config.hurt_duration_ms,
                        throttle_ms=config.hurt_throttle_ms,
                    )
                )
        elif packet.kind in _DEATH_KINDS:
            rules.append(
                _EventRule(
                    key="death",
                    strong_coeff=0.85,
                    weak_coeff=0.50,
                    gain=config.death_gain,
                    duration_ms=config.death_duration_ms,
                    throttle_ms=config.death_throttle_ms,
                )
            )
        elif packet.kind in _SKILL_KINDS:
            rules.append(
                _EventRule(
                    key="skill",
                    strong_coeff=0.60,
                    weak_coeff=0.90,
                    gain=config.skill_gain,
                    duration_ms=config.skill_duration_ms,
                    throttle_ms=config.skill_throttle_ms,
                )
            )
        return rules

    def on_packet(self, packet: VibPacket, now_ms: float) -> None:
        for rule in self._rules(packet):
            last_ms = self._last_accepted_ms.get(rule.key)
            if last_ms is not None and now_ms - last_ms < rule.throttle_ms:
                self.throttled_count += 1
                continue
            self.accepted_count += 1
            self._last_accepted_ms[rule.key] = now_ms
            self._pulses.append(
                _Pulse(
                    start_ms=now_ms,
                    duration_ms=rule.duration_ms,
                    strong=rule.strong_coeff * rule.gain * 100.0,
                    weak=rule.weak_coeff * rule.gain * 100.0,
                )
            )

    def render(self, now_ms: float) -> tuple[int, int]:
        active: list[_Pulse] = []
        strong_peak = 0.0
        weak_peak = 0.0
        for pulse in self._pulses:
            elapsed_ms = now_ms - pulse.start_ms
            if elapsed_ms >= pulse.duration_ms:
                continue
            active.append(pulse)
            factor = max(0.0, 1.0 - elapsed_ms / pulse.duration_ms)
            strong_peak = max(strong_peak, pulse.strong * factor)
            weak_peak = max(weak_peak, pulse.weak * factor)
        self._pulses = active
        return (self._scale(strong_peak), self._scale(weak_peak))

    def _scale(self, value: float) -> int:
        # max_strength is the master intensity percentage: it scales the
        # 100%-base output and still caps gains above 1.0.
        max_strength = self._config.max_strength
        scaled = value * max_strength / 100.0
        return min(max_strength, max(0, round(scaled)))
