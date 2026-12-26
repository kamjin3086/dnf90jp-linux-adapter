"""UDP event protocol between the 32-bit collector DLL and the Linux host daemon."""

from dataclasses import dataclass
import struct

DEFAULT_PORT = 47990
PACKET_SIZE = 16

_MAGIC = b"V1B\x00"
_STRUCT = struct.Struct("<4sBBHII")

# Event types, mirrored from 90JP VEV_* constants.
VEV_TARGET_DIE = 2
VEV_RATING = 8
VEV_FONT = 10
VEV_RANKING = 11
VEV_KILLPOINT = 12
VEV_FINAL_KILL = 17
VEV_AERIAL = 18
VEV_ARMOR_BREAK = 19
VEV_KILL = 21
VEV_SHAKE_SCREEN = 22
VEV_MOVE = 23
VEV_SKILL_HIT = 24
VEV_CRIT_SHAKE = 25

# VEV_FONT strength bit flags (a6 flags in the client).
FONT_FLAG_PLAYER_ATTACK = 0x01
FONT_FLAG_PLAYER_HIT = 0x02
FONT_FLAG_EFFECT = 0x04
FONT_FLAG_STATE = 0x08
FONT_FLAG_SPECIAL = 0x10
FONT_FLAG_HP = 0x20
FONT_FLAG_OTHER = 0x40

_U8_MAX = 0xFF
_U16_MAX = 0xFFFF
_U32_MAX = 0xFFFFFFFF


@dataclass(frozen=True)
class VibPacket:
    kind: int
    strength: int
    count: int
    tick: int
    seq: int


def _check_range(field_name: str, value: int, low: int, high: int) -> None:
    if not low <= value <= high:
        raise ValueError(f"{field_name}={value!r} out of range {low}..{high}")


def encode_packet(packet: VibPacket) -> bytes:
    _check_range("kind", packet.kind, 0, _U8_MAX)
    _check_range("strength", packet.strength, 0, _U8_MAX)
    _check_range("count", packet.count, 1, _U16_MAX)
    _check_range("tick", packet.tick, 0, _U32_MAX)
    _check_range("seq", packet.seq, 0, _U32_MAX)
    return _STRUCT.pack(
        _MAGIC,
        packet.kind,
        packet.strength,
        packet.count,
        packet.tick,
        packet.seq,
    )


def decode_packet(data: bytes) -> VibPacket | None:
    if len(data) != PACKET_SIZE:
        return None
    magic, kind, strength, count, tick, seq = _STRUCT.unpack(data)
    if magic != _MAGIC:
        return None
    return VibPacket(
        kind=kind,
        strength=strength,
        count=count or 1,
        tick=tick,
        seq=seq,
    )
