"""Синтезує короткі звуки гри в Audio/: python scripts/sounds.py (numpy)."""
import wave
from pathlib import Path
import numpy as np

OUT = Path(__file__).resolve().parent.parent / "Audio"
R = 44100
rng = np.random.default_rng(3)


def t(sec): return np.arange(int(R * sec)) / R
def env(x, decay, attack=0.002): return np.minimum(x / attack, 1) * np.exp(-x / decay)
def noise(x): return rng.uniform(-1, 1, len(x))
def sweep(x, a, b, k): return np.sin(2 * np.pi * np.cumsum(b + (a - b) * np.exp(-x / k)) / R)


def low(s, cut):
    f = np.fft.rfft(s)
    q = np.fft.rfftfreq(len(s), 1 / R)
    return np.fft.irfft(f / (1 + (q / cut) ** 4), len(s))


def high(s, cut): return s - low(s, cut)


def save(name, s, level=0.8):
    s = np.tanh(s * 1.4)
    s = s / np.abs(s).max() * level
    n = min(len(s), 400)
    s[-n:] *= np.linspace(1, 0, n)
    with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(R)
        w.writeframes((s * 32767).astype("<i2").tobytes())


def notes(freqs, gap, length, decay):
    x = t(gap * len(freqs) + length)
    out = np.zeros(len(x))
    for i, f in enumerate(freqs):
        y = t(length)
        tone = sum(np.sign(np.sin(2 * np.pi * f * d * y)) for d in (1, 1.006)) * env(y, decay)
        k = int(i * gap * R)
        out[k:k + len(tone)] += tone
    return low(out, 3800)


x = t(0.24)
save("shot", low(noise(x), 5200) * env(x, 0.035) * 1.3 + sweep(x, 420, 70, 0.03) * env(x, 0.06))
x = t(0.2)
save("shot_enemy", low(noise(x), 3000) * env(x, 0.03) + sweep(x, 300, 90, 0.03) * env(x, 0.045), 0.6)
x = t(0.4)
save("shotgun", low(noise(x), 3400) * env(x, 0.075) * 1.5 + sweep(x, 260, 45, 0.05) * env(x, 0.11))
x = t(0.12)
save("empty", high(noise(x), 2500) * (env(x, 0.006) + np.roll(env(x, 0.006), int(0.045 * R))), 0.45)
x = t(0.3)
save("dash", low(high(noise(x), 500), 4200) * np.sin(np.pi * x / 0.3) ** 2 + 0.25 * sweep(x, 900, 220, 0.12) * env(x, 0.12, 0.03), 0.5)
x = t(0.16)
save("bounce", sweep(x, 520, 150, 0.03) * env(x, 0.045) + 0.3 * high(noise(x), 1500) * env(x, 0.01), 0.55)
x = t(0.45)
crack = sum(np.roll(env(x, 0.02), int(k * R)) for k in (0, 0.03, 0.075))
save("door", low(noise(x), 1900) * crack + sweep(x, 170, 48, 0.05) * env(x, 0.13) * 1.3)
x = t(0.5)
glass = sum(np.sin(2 * np.pi * f * x) * np.roll(env(x, 0.07), int(d * R)) for f, d in
            [(3100, 0), (4300, 0.02), (5200, 0.05), (3700, 0.09), (6100, 0.13)])
save("glass", glass * 0.35 + high(noise(x), 3500) * env(x, 0.06), 0.55)
x = t(0.3)
save("kill", low(noise(x), 1100) * env(x, 0.05) * 1.4 + sweep(x, 210, 40, 0.05) * env(x, 0.1) * 1.4, 0.9)
x = t(0.35)
save("boss_hit", np.sign(sweep(x, 330, 80, 0.06)) * env(x, 0.08) * 0.6 + low(noise(x), 2200) * env(x, 0.05))
x = t(0.7)
save("death", low(np.sign(sweep(x, 380, 38, 0.2)), 1500) * env(x, 0.28) + low(noise(x), 900) * env(x, 0.12))
save("pickup", notes([880, 1320], 0.05, 0.14, 0.05), 0.4)
save("upgrade", notes([440, 554, 659, 880], 0.07, 0.4, 0.14), 0.5)
save("clear", notes([330, 440, 554, 659], 0.09, 0.5, 0.18), 0.5)
save("click", notes([700], 0, 0.07, 0.02), 0.4)
save("no_energy", notes([165, 139], 0.07, 0.14, 0.05), 0.45)
