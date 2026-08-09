"""Create original, upload-ready Frontline WAV effects without external tools."""

from __future__ import annotations

import math
import random
import struct
import wave
from pathlib import Path


RATE = 44_100
OUT = Path(__file__).resolve().parents[1] / "generated"


def envelope(t: float, length: float, decay: float = 8.0) -> float:
    return max(0.0, 1.0 - t / length) * math.exp(-t * decay)


def write(name: str, length: float, sample) -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    random.seed(4471 + len(name))
    frames = bytearray()
    for index in range(int(RATE * length)):
        t = index / RATE
        value = max(-1.0, min(1.0, sample(t, random.random() * 2 - 1)))
        frames.extend(struct.pack("<h", int(value * 32767)))
    with wave.open(str(OUT / name), "wb") as target:
        target.setnchannels(1)
        target.setsampwidth(2)
        target.setframerate(RATE)
        target.writeframes(frames)


def gunshot(base: float, length: float):
    def sample(t: float, noise: float) -> float:
        e = envelope(t, length, 18)
        crack = noise * e * 0.96
        body = math.sin(math.tau * base * t) * e * 0.30
        return crack + body
    return sample


def metallic(t: float, noise: float) -> float:
    hit = 1.0 if t < 0.025 else 0.0
    ring = math.sin(math.tau * 920 * t) * math.exp(-t * 15) * 0.55
    return noise * hit * 0.5 + ring


def explosion(t: float, noise: float) -> float:
    boom = math.sin(math.tau * (48 - t * 18) * t) * math.exp(-t * 3.2) * 0.60
    blast = noise * math.exp(-t * 4.5) * 0.75
    return boom + blast


def drone(t: float, noise: float) -> float:
    return math.sin(math.tau * 156 * t) * 0.32 * math.exp(-t * 2.0) + noise * 0.06


def footstep(t: float, noise: float) -> float:
    return noise * envelope(t, 0.13, 18) * 0.45 + math.sin(math.tau * 80 * t) * 0.18 * envelope(t, 0.12, 15)


def main() -> None:
    write("weapon_rifle.wav", 0.24, gunshot(92, 0.24))
    write("weapon_pistol.wav", 0.17, gunshot(122, 0.17))
    write("weapon_sniper.wav", 0.48, gunshot(62, 0.48))
    write("weapon_rpg.wav", 0.58, gunshot(44, 0.58))
    write("reload.wav", 0.34, metallic)
    write("impact.wav", 0.16, metallic)
    write("explosion.wav", 1.05, explosion)
    write("c4_place.wav", 0.22, metallic)
    write("mine.wav", 0.24, metallic)
    write("drone.wav", 0.42, drone)
    write("footstep.wav", 0.16, footstep)
    print(f"Generated 11 WAV files in {OUT}")


if __name__ == "__main__":
    main()
