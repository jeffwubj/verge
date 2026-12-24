#!/usr/bin/env python3
"""Deterministic original sound effects and adaptive multi-layer music for Verge.

Generates clean, warm, musical 44.1 kHz SFX cues and 3 distinct stereo tracks
(`run`, `daringescape`, `machrunner`), each with:
  - `<track>-title.m4a`: spacious, mellow title-screen arrangement
  - `<track>-l0.m4a` .. `<track>-l3.m4a`: 4 phase-locked adaptive gameplay stems
    (Layer 0 base, Layer 1 groove, Layer 2 drive, Layer 3 climax)
  - `<track>.m4a`: full gameplay master mix (exact sum of l0..l3)

Every sample is synthesized from band-limited oscillators, warm FM/Rhodes voices,
and seeded filtered noise. Loop tempos match `SynthAudioEngine.tempo(for:isTitle:)`,
and delay/reverb tails wrap seamlessly around the loop boundary.

Usage:
  python3 scripts/generate_audio.py --out /tmp/verge-audio
  python3 scripts/generate_audio.py --install   # writes .caf/.m4a into Assets/
"""

from __future__ import annotations

import argparse
import math
import subprocess
import tempfile
import wave
from pathlib import Path

import numpy as np
from scipy.signal import butter, fftconvolve, sosfilt

SR = 44_100

# Nominal tempos matched identically in SynthAudioEngine.tempo(for:isTitle:).
TRACKS = {
    "run": {
        "title_bpm": 80.0,
        "game_bpm": 160.0,
        "title_bars": 8,
        "game_bars": 16,
        "root": 50,  # D3
        "scale": [0, 2, 3, 5, 7, 9, 10],  # D Dorian
        "style": "dnb",
        # 8 chords (1 bar each on title, 2 bars each on 16-bar gameplay)
        "chords": [
            [0, 3, 7, 10, 14],      # Dm9
            [-4, 0, 3, 7, 10],      # Bbmaj9 (via relative colour)
            [-2, 2, 5, 7, 12],      # C6/9
            [-5, -2, 2, 5, 9],      # Am7
            [0, 3, 7, 10, 14],      # Dm9
            [3, 7, 10, 14, 17],     # Fmaj9
            [5, 8, 12, 15, 19],     # Gm9 (warm modal touch)
            [7, 10, 12, 14, 19],    # A7sus4
        ],
        "bass_roots": [0, -4, -2, -5, 0, 3, 5, 7],
        "seed": 101,
    },
    "daringescape": {
        "title_bpm": 96.0,
        "game_bpm": 118.0,
        "title_bars": 8,
        "game_bars": 16,
        "root": 45,  # A2
        "scale": [0, 2, 3, 5, 7, 8, 10],  # A natural minor
        "style": "funk",
        "chords": [
            [0, 3, 7, 10, 14],      # Am9
            [-4, 0, 3, 7, 12],      # Fmaj7
            [5, 8, 12, 15, 19],     # Dm9
            [7, 10, 14, 17, 19],    # Em7
            [0, 3, 7, 10, 14],      # Am9
            [-4, 0, 3, 7, 12],      # Fmaj7
            [-2, 2, 5, 10, 14],     # G9
            [7, 12, 14, 17, 19],    # E7sus4
        ],
        "bass_roots": [0, -4, 5, 7, 0, -4, -2, 7],
        "seed": 202,
    },
    "machrunner": {
        "title_bpm": 100.0,
        "game_bpm": 128.0,
        "title_bars": 8,
        "game_bars": 16,
        "root": 40,  # E2
        "scale": [0, 2, 3, 5, 7, 9, 10],  # E Dorian
        "style": "electro",
        "chords": [
            [0, 3, 7, 10, 14],      # Em9
            [-4, 0, 3, 7, 11],      # Cmaj7
            [3, 7, 10, 14, 19],     # Gmaj9
            [-2, 2, 5, 9, 12],      # D6/9
            [0, 3, 7, 10, 14],      # Em9
            [-4, 0, 3, 7, 11],      # Cmaj7
            [5, 8, 12, 15, 19],     # Am9
            [7, 12, 14, 17, 19],    # B7sus4
        ],
        "bass_roots": [0, -4, 3, -2, 0, -4, 5, 7],
        "seed": 303,
    },
}


def midi_hz(note: float) -> float:
    return 440.0 * (2.0 ** ((note - 69.0) / 12.0))


def samples_per_beat(bpm: float) -> int:
    return int(round(60.0 / bpm * SR))


def butter_filter(x: np.ndarray, cutoff: float, kind: str, order: int = 2) -> np.ndarray:
    cutoff = float(np.clip(cutoff, 20.0, SR * 0.45))
    sos = butter(order, cutoff, btype=kind, fs=SR, output="sos")
    if x.ndim == 1:
        return sosfilt(sos, x)
    return np.stack([sosfilt(sos, x[:, c]) for c in range(x.shape[1])], axis=1)


def bandpass(x: np.ndarray, low: float, high: float, order: int = 2) -> np.ndarray:
    lo = float(np.clip(low, 20.0, SR * 0.42))
    hi = float(np.clip(high, lo + 20.0, SR * 0.46))
    sos = butter(order, [lo, hi], btype="bandpass", fs=SR, output="sos")
    if x.ndim == 1:
        return sosfilt(sos, x)
    return np.stack([sosfilt(sos, x[:, c]) for c in range(x.shape[1])], axis=1)


def env_adsr(n: int, attack: float, decay: float, sustain: float, release: float) -> np.ndarray:
    a = min(n, max(1, int(attack * SR)))
    d = min(n - a, max(0, int(decay * SR)))
    r = min(n - a - d, max(1, int(release * SR)))
    s = max(0, n - a - d - r)
    parts = [
        np.linspace(0.0, 1.0, a, endpoint=False),
        np.linspace(1.0, sustain, d, endpoint=False) if d else np.zeros(0),
        np.full(s, sustain),
        np.linspace(sustain, 0.0, r),
    ]
    env = np.concatenate(parts)
    if len(env) < n:
        env = np.pad(env, (0, n - len(env)))
    return env[:n]


def exp_env(n: int, decay: float, attack: float = 0.001) -> np.ndarray:
    t = np.arange(n) / SR
    att = np.minimum(1.0, t / max(attack, 1e-4))
    return att * np.exp(-t / max(decay, 1e-4))


def noise(n: int, seed: int) -> np.ndarray:
    return np.random.default_rng(seed).uniform(-1.0, 1.0, n)


def soft_clip(x: np.ndarray, drive: float = 1.15) -> np.ndarray:
    return np.tanh(x * drive) / math.tanh(drive)


def fade_edges(x: np.ndarray, ms: float = 2.5) -> np.ndarray:
    n = min(len(x) // 3, max(1, int(SR * ms / 1000.0)))
    ramp = np.linspace(0.0, 1.0, n)
    y = np.array(x, copy=True)
    y[:n] *= ramp
    y[-n:] *= ramp[::-1]
    return y


def normalize_peak(x: np.ndarray, peak: float) -> np.ndarray:
    m = float(np.max(np.abs(x))) if x.size else 0.0
    if m < 1e-9:
        return x
    return x * (peak / m)


def write_wav(path: Path, samples: np.ndarray, channels: int) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    pcm = (np.clip(samples, -1.0, 1.0) * 32767.0).astype(np.int16)
    with wave.open(str(path), "wb") as wav:
        wav.setnchannels(channels)
        wav.setsampwidth(2)
        wav.setframerate(SR)
        wav.writeframes(pcm.tobytes() if channels == 1 else pcm.reshape(-1, channels).tobytes())


def place(buf: np.ndarray, start: int, sig: np.ndarray) -> None:
    n = len(buf)
    if n == 0 or len(sig) == 0:
        return
    idx = (start + np.arange(len(sig))) % n
    if buf.ndim == 1:
        np.add.at(buf, idx, sig)
    else:
        np.add.at(buf[:, 0], idx, sig[:, 0])
        np.add.at(buf[:, 1], idx, sig[:, 1])


def pan(mono: np.ndarray, pos: float) -> np.ndarray:
    pos = float(np.clip(pos, -1.0, 1.0))
    left = math.cos((pos + 1.0) * math.pi / 4.0)
    right = math.sin((pos + 1.0) * math.pi / 4.0)
    return np.stack([mono * left, mono * right], axis=1)


def wrap_convolve(x: np.ndarray, ir: np.ndarray) -> np.ndarray:
    """Convolve a loop with an impulse, wrapping the reverb tail seamlessly to frame 0."""
    if x.ndim == 1:
        wet = fftconvolve(x, ir, mode="full")
        out = wet[: len(x)].copy()
        tail = wet[len(x) :]
        if len(tail) > 0:
            # Wrap even if tail exceeds loop length (unlikely, but safe).
            idx = np.arange(len(tail)) % len(out)
            np.add.at(out, idx, tail)
        return out
    return np.stack([wrap_convolve(x[:, c], ir) for c in range(x.shape[1])], axis=1)


def stereo_room_ir(seconds: float, seed: int, decay: float, cutoff: float = 3800.0) -> tuple[np.ndarray, np.ndarray]:
    n = int(seconds * SR)
    ir_l = noise(n, seed) * exp_env(n, decay, attack=0.008)
    ir_r = noise(n, seed + 17) * exp_env(n, decay * 1.04, attack=0.011)
    ir_l = butter_filter(ir_l, cutoff, "low")
    ir_r = butter_filter(ir_r, cutoff, "low")
    ir_l = butter_filter(ir_l, 140.0, "high")
    ir_r = butter_filter(ir_r, 140.0, "high")
    ir_l /= max(np.max(np.abs(ir_l)), 1e-6)
    ir_r /= max(np.max(np.abs(ir_r)), 1e-6)
    return ir_l * 0.28, ir_r * 0.28


def wrap_stereo_reverb(x: np.ndarray, seconds: float, seed: int, decay: float, mix: float) -> np.ndarray:
    ir_l, ir_r = stereo_room_ir(seconds, seed, decay)
    wet_l = wrap_convolve(x[:, 0] * 0.8 + x[:, 1] * 0.2, ir_l)
    wet_r = wrap_convolve(x[:, 1] * 0.8 + x[:, 0] * 0.2, ir_r)
    wet = np.stack([wet_l, wet_r], axis=1)
    return x * (1.0 - mix * 0.25) + wet * mix


def wrap_ping_pong_delay(x: np.ndarray, offset: int, feedback: float = 0.28, wet: float = 0.24) -> np.ndarray:
    t1 = np.zeros_like(x)
    t1[:, 0] = np.roll(x[:, 1], offset)
    t1[:, 1] = np.roll(x[:, 0], offset)
    t2 = np.zeros_like(x)
    t2[:, 0] = np.roll(x[:, 0], offset * 2)
    t2[:, 1] = np.roll(x[:, 1], offset * 2)
    delayed = butter_filter(t1 + t2 * feedback, 3400.0, "low")
    return x + delayed * wet


# ---------------------------------------------------------------------------
# Sound effects (cohesive, warm, studio-balanced)
# ---------------------------------------------------------------------------

def cue_jump(seed: int, start_hz: float, end_hz: float) -> np.ndarray:
    n = int(SR * 0.14)
    t = np.arange(n) / SR
    progress = t / max(t[-1], 1e-6)
    freq = start_hz * (end_hz / start_hz) ** (progress ** 0.72)
    phase = 2.0 * math.pi * np.cumsum(freq) / SR
    body = np.sin(phase) * exp_env(n, 0.055, attack=0.003)
    warm = 0.24 * np.sin(2.0 * phase) * exp_env(n, 0.028, attack=0.003)
    air = bandpass(noise(n, seed), 1100.0, 3800.0) * exp_env(n, 0.022, attack=0.002) * 0.22
    y = soft_clip(body * 0.8 + warm + air, 1.1)
    y = butter_filter(y, 130.0, "high")
    y = butter_filter(y, 4800.0, "low")
    return fade_edges(normalize_peak(y, 0.76), ms=2.0)


def cue_foot(seed: int, metal: bool) -> np.ndarray:
    n = int(SR * (0.075 if metal else 0.062))
    t = np.arange(n) / SR
    base_hz = (155.0 if metal else 118.0) + (seed % 5) * 6.0
    freq = base_hz * (1.0 + 0.35 * np.exp(-t / 0.008))
    phase = 2.0 * math.pi * np.cumsum(freq) / SR
    thump = np.sin(phase) * exp_env(n, 0.016, attack=0.001)
    grit = bandpass(noise(n, seed), 320.0 if not metal else 1100.0, 2400.0 if not metal else 4600.0)
    grit *= exp_env(n, 0.011, attack=0.001) * (0.45 if metal else 0.58)
    y = thump * (0.55 if metal else 0.72) + grit
    if metal:
        ring_hz = 1120.0 + (seed % 7) * 42.0
        y += np.sin(2.0 * math.pi * ring_hz * t) * exp_env(n, 0.024, attack=0.001) * 0.16
        y += np.sin(2.0 * math.pi * (ring_hz * 2.13) * t) * exp_env(n, 0.014, attack=0.001) * 0.07
    y = butter_filter(y, 70.0, "high")
    y = butter_filter(y, 5400.0, "low")
    return fade_edges(normalize_peak(soft_clip(y, 1.05), 0.52), ms=1.5)


def cue_impact(seed: int, dur: float, low_hz: float, bright_hz: float, peak: float) -> np.ndarray:
    n = int(SR * dur)
    t = np.arange(n) / SR
    freq = low_hz * (0.55 + 0.9 * np.exp(-t / 0.025))
    phase = 2.0 * math.pi * np.cumsum(freq) / SR
    body = (np.sin(phase) + 0.28 * np.sin(2.0 * phase)) * exp_env(n, dur * 0.26, attack=0.001)
    debris = bandpass(noise(n, seed), 220.0, bright_hz) * exp_env(n, dur * 0.14, attack=0.001)
    snap = bandpass(noise(n, seed + 9), 1800.0, 4800.0) * exp_env(n, 0.007, attack=0.001) * 0.30
    y = soft_clip(body * 0.82 + debris * 0.42 + snap, 1.2)
    y = butter_filter(y, 42.0, "high")
    y = butter_filter(y, 5600.0, "low")
    return fade_edges(normalize_peak(y, peak), ms=2.5)


def cue_glass(seed: int) -> np.ndarray:
    n = int(SR * 0.34)
    rng = np.random.default_rng(seed)
    y = np.zeros(n)
    crack_len = int(0.025 * SR)
    crack = bandpass(noise(crack_len, seed), 2400.0, 6800.0) * exp_env(crack_len, 0.008, attack=0.001)
    y[:crack_len] += crack * 0.55
    # Musical crystal shimmer partials (smoothly rolled off above 6.5 kHz so it never screeches).
    for i in range(12):
        start = int(rng.uniform(0.0, 0.075 if i < 6 else 0.16) * SR)
        length = n - start
        if length <= 16:
            continue
        freq = float(rng.uniform(1900.0, 5600.0))
        t = np.arange(length) / SR
        partial = np.sin(2.0 * math.pi * freq * t) * exp_env(length, float(rng.uniform(0.028, 0.075)), attack=0.001)
        y[start:] += partial * float(rng.uniform(0.06, 0.14))
    sparkle = bandpass(noise(n, seed + 4), 2200.0, 6200.0) * exp_env(n, 0.055, attack=0.002) * 0.24
    y = butter_filter(soft_clip(y + sparkle, 1.05), 6800.0, "low")
    return fade_edges(normalize_peak(y, 0.70), ms=3.0)


def cue_flap(seed: int) -> np.ndarray:
    n = int(SR * 0.14)
    whoosh = bandpass(noise(n, seed), 320.0, 1750.0 + (seed % 4) * 90.0)
    shape = np.sin(np.linspace(0.0, math.pi, n)) ** 1.35
    return fade_edges(normalize_peak(whoosh * shape, 0.48), ms=2.0)


def cue_whoosh(dur: float, seed: int, rising: bool, peak: float) -> np.ndarray:
    n = int(SR * dur)
    raw = noise(n, seed)
    chunks = 10
    y = np.zeros(n)
    for i in range(chunks):
        a = i * n // chunks
        b = (i + 1) * n // chunks
        frac = i / max(chunks - 1, 1)
        cutoff = (480.0 + 2100.0 * frac) if rising else (2500.0 - 1900.0 * frac)
        piece = bandpass(raw[a:b], 200.0, cutoff)
        y[a:b] = piece
    y = butter_filter(y, 3200.0, "low")
    shape = np.sin(np.linspace(0.0, math.pi, n)) ** 1.15
    return fade_edges(normalize_peak(soft_clip(y * shape, 1.05), peak), ms=4.0)


def cue_rumble(dur: float, seed: int, hz: float, peak: float) -> np.ndarray:
    n = int(SR * dur)
    t = np.arange(n) / SR
    freq = hz * np.exp(-t * 2.0) + hz * 0.42
    phase = 2.0 * math.pi * np.cumsum(freq) / SR
    body = np.sin(phase) * exp_env(n, dur * 0.40, attack=0.003)
    body += 0.30 * np.sin(phase * 0.5) * exp_env(n, dur * 0.52, attack=0.005)
    roar = butter_filter(noise(n, seed), 680.0, "low") * exp_env(n, dur * 0.28, attack=0.004)
    crack = bandpass(noise(n, seed + 2), 1400.0, 3800.0) * exp_env(n, 0.025, attack=0.001) * 0.22
    y = soft_clip(body * 0.88 + roar * 0.50 + crack, 1.2)
    y = butter_filter(y, 30.0, "high")
    y = butter_filter(y, 4200.0, "low")
    return fade_edges(normalize_peak(y, peak), ms=6.0)


def render_sfx() -> dict[str, np.ndarray]:
    cues = {
        "jump1": cue_jump(11, 270.0, 500.0),
        "jump2": cue_jump(12, 295.0, 545.0),
        "jump3": cue_jump(13, 320.0, 590.0),
        "tumble": cue_impact(21, 0.26, 125.0, 1100.0, 0.76),
        "wall": cue_impact(22, 0.18, 92.0, 880.0, 0.80),
        "glass1": cue_glass(31),
        "glass2": cue_glass(37),
        "obstacle1": cue_impact(41, 0.16, 175.0, 2100.0, 0.70),
        "obstacle2": cue_impact(42, 0.15, 198.0, 2300.0, 0.68),
        "obstacle3": cue_impact(43, 0.17, 158.0, 1950.0, 0.70),
        "flap1": cue_flap(51),
        "flap2": cue_flap(52),
        "flap3": cue_flap(53),
        "bomb_pre": cue_whoosh(0.42, 61, True, 0.66),
        "bomb_launch": cue_whoosh(0.36, 62, True, 0.72),
        "bomb_explode": cue_rumble(0.54, 63, 70.0, 0.84),
        "bomb_hit": cue_impact(64, 0.24, 82.0, 1150.0, 0.78),
        "crumble": cue_rumble(0.38, 71, 90.0, 0.74),
        "giant_leg": cue_rumble(0.36, 81, 56.0, 0.80),
        "giant_leg_release": cue_rumble(0.48, 82, 48.0, 0.78),
        "flyby": cue_whoosh(0.34, 91, False, 0.64),
    }
    for i, name in enumerate(["foot1", "foot2", "foot3", "foot4"], start=1):
        cues[name] = cue_foot(100 + i, metal=False)
    for i, name in enumerate(["footc1", "footc2", "footc3", "footc4"], start=1):
        cues[name] = cue_foot(200 + i, metal=True)
    return cues


# ---------------------------------------------------------------------------
# Musical Instruments (warm, lush, zero harsh buzz)
# ---------------------------------------------------------------------------

def kick_voice(punch: float = 1.0, soft: bool = False) -> np.ndarray:
    n = int(SR * 0.24)
    t = np.arange(n) / SR
    start_hz = 108.0 if soft else 142.0
    end_hz = 44.0 if soft else 46.0
    freq = end_hz + (start_hz - end_hz) * np.exp(-t / 0.026)
    phase = 2.0 * math.pi * np.cumsum(freq) / SR
    body = np.sin(phase) * np.exp(-t / (0.095 if soft else 0.082)) * np.minimum(1.0, t / 0.002)
    click = bandpass(noise(n, 7), 1600.0, 4200.0) * np.exp(-t / 0.005) * (0.06 if soft else 0.16)
    y = soft_clip((body + click) * (0.85 if soft else 1.05 * punch), 1.25)
    return butter_filter(y, 32.0, "high")


def snare_clap_voice(seed: int, style: str) -> np.ndarray:
    n = int(SR * 0.19)
    t = np.arange(n) / SR
    tone_hz = 205.0 if style == "dnb" else 185.0
    freq = tone_hz * (1.0 + 0.35 * np.exp(-t / 0.012))
    phase = 2.0 * math.pi * np.cumsum(freq) / SR
    body = np.sin(phase) * np.exp(-t / 0.036) * (0.42 if style == "dnb" else 0.34)
    # Multi-tap micro-burst clap + crisp snare wires.
    raw = noise(n, seed)
    wires = bandpass(raw, 1400.0, 7400.0) * exp_env(n, 0.052 if style == "dnb" else 0.064, attack=0.001)
    clap = np.zeros(n)
    for delay_ms, gain in [(0.0, 0.4), (9.0, 0.55), (19.0, 0.7)]:
        d = int(delay_ms * SR / 1000.0)
        if d < n:
            clap[d:] += bandpass(noise(n - d, seed + d), 1100.0, 4800.0) * exp_env(n - d, 0.022, attack=0.001) * gain
    y = body + wires * 0.58 + clap * (0.22 if style == "dnb" else 0.38)
    return soft_clip(y, 1.15) * 0.85


def hat_voice(seed: int, open_: bool, soft: bool = False) -> np.ndarray:
    dur = 0.17 if open_ else 0.052
    n = int(SR * dur)
    y = bandpass(noise(n, seed), 5800.0 if soft else 6800.0, 11800.0 if soft else 13500.0)
    decay = 0.062 if open_ else (0.018 if soft else 0.014)
    y *= exp_env(n, decay, attack=0.001)
    return y * (0.24 if open_ else (0.14 if soft else 0.19))


def shaker_voice(seed: int) -> np.ndarray:
    n = int(SR * 0.065)
    y = bandpass(noise(n, seed), 4800.0, 10500.0)
    shape = np.sin(np.linspace(0.0, math.pi, n)) ** 1.6
    return y * shape * 0.12


def rhodes_note(freq: float, n: int, velocity: float = 0.8, warm: bool = True) -> np.ndarray:
    """Warm FM electric piano (Rhodes-like): silky bell tine attack settling into pure warm tone."""
    t = np.arange(n) / SR
    # Modulator at 1x for body warmth + gentle 7x/3x tine click that decays quickly.
    mod1 = np.sin(2.0 * math.pi * freq * t) * (0.55 * np.exp(-t / 0.42) + 0.12)
    tine = np.sin(2.0 * math.pi * (freq * 3.0) * t) * 0.32 * np.exp(-t / 0.055)
    carrier = np.sin(2.0 * math.pi * freq * t + mod1 * (0.75 if warm else 1.05) + tine * 0.45)
    # Soft stereo-friendly chorus overtone
    carrier += 0.14 * np.sin(2.0 * math.pi * (freq * 2.0015) * t) * np.exp(-t / 0.25)
    env = env_adsr(n, 0.007, 0.18, 0.52, min(0.28, n / SR * 0.35))
    y = carrier * env * velocity
    return butter_filter(y, 3200.0 if warm else 4400.0, "low")


def warm_pad_chord(freqs: list[float], n: int, cutoff: float = 1350.0) -> np.ndarray:
    """Silky stereo detuned pad with warm triangle+sine harmonics (never buzzy)."""
    t = np.arange(n) / SR
    l = np.zeros(n)
    r = np.zeros(n)
    for i, f in enumerate(freqs):
        lfo = 0.0012 * np.sin(2.0 * math.pi * (0.35 + i * 0.11) * t + i)
        p_l = 2.0 * math.pi * f * (1.0 - 0.0022) * np.cumsum(1.0 + lfo) / SR
        p_r = 2.0 * math.pi * f * (1.0 + 0.0022) * np.cumsum(1.0 - lfo) / SR
        sig_l = np.sin(p_l) + 0.22 * np.sin(2.0 * p_l) + 0.09 * np.sin(3.0 * p_l)
        sig_r = np.sin(p_r) + 0.22 * np.sin(2.0 * p_r) + 0.09 * np.sin(3.0 * p_r)
        l += sig_l
        r += sig_r
    pad = np.stack([l, r], axis=1) / max(len(freqs), 1)
    pad = butter_filter(pad, cutoff, "low")
    env = env_adsr(n, min(0.32, n / SR * 0.22), 0.25, 0.78, min(0.45, n / SR * 0.28))
    return pad * env[:, None] * 0.32


def sub_bass_note(freq: float, n: int, glide_from: float | None = None) -> np.ndarray:
    t = np.arange(n) / SR
    if glide_from is not None:
        f = freq + (glide_from - freq) * np.exp(-t / 0.035)
        phase = 2.0 * math.pi * np.cumsum(f) / SR
    else:
        phase = 2.0 * math.pi * freq * t
    # Pure sub + gentle 2nd harmonic so phone speakers hear the bassline clearly.
    y = np.sin(phase) + 0.26 * np.sin(2.0 * phase) + 0.07 * np.sin(3.0 * phase)
    env = env_adsr(n, 0.008, 0.08, 0.72, min(0.10, n / SR * 0.3))
    return butter_filter(soft_clip(y * env, 1.08), 320.0, "low") * 0.56


def drive_bass_note(freq: float, n: int, bright: float = 0.5) -> np.ndarray:
    """Warm filtered analog-synth bass pluck with smooth envelope (zero harsh saw buzz)."""
    t = np.arange(n) / SR
    phase = 2.0 * math.pi * freq * t
    # Band-limited warm wave (first 6 harmonics rolled off smoothly).
    y = (
        1.00 * np.sin(phase)
        + 0.52 * np.sin(2.0 * phase)
        + 0.28 * np.sin(3.0 * phase)
        + 0.14 * np.sin(4.0 * phase)
        + 0.07 * np.sin(5.0 * phase)
    )
    y = butter_filter(y, 420.0 + 520.0 * bright, "low")
    y = butter_filter(y, 75.0, "high")  # Leave lowest sub clean for Layer 0 sub-bass!
    env = env_adsr(n, 0.004, 0.09, 0.36, min(0.08, n / SR * 0.35))
    return soft_clip(y * env, 1.12) * 0.36


def pluck_note(freq: float, n: int, bright: float = 0.6) -> np.ndarray:
    """Crisp, warm melodic pluck (marimba-synth hybrid) for arpeggios and leads."""
    t = np.arange(n) / SR
    # Smooth FM pluck index decays quickly for a crisp glassy attack and warm body.
    idx = (0.9 + 0.8 * bright) * np.exp(-t / 0.055)
    mod = np.sin(2.0 * math.pi * (freq * 2.0) * t)
    y = np.sin(2.0 * math.pi * freq * t + idx * mod)
    y += 0.16 * np.sin(2.0 * math.pi * (freq * 3.0) * t) * np.exp(-t / 0.035)
    env = exp_env(n, min(0.24, n / SR * 0.65), attack=0.003)
    y = butter_filter(y * env, 2400.0 + 2600.0 * bright, "low")
    return y * 0.32


def lead_bell_note(freq: float, n: int, velocity: float = 0.85) -> np.ndarray:
    """Expressive singing melodic synth-bell lead with gentle vibrato."""
    t = np.arange(n) / SR
    vib = 1.0 + 0.0035 * np.sin(2.0 * math.pi * 5.0 * t) * np.minimum(1.0, t / 0.18)
    phase = 2.0 * math.pi * freq * np.cumsum(vib) / SR
    mod = np.sin(2.0 * phase) * (0.65 * np.exp(-t / 0.09) + 0.15)
    y = np.sin(phase + mod) + 0.18 * np.sin(2.0 * phase) * np.exp(-t / 0.14)
    env = env_adsr(n, 0.012, 0.14, 0.50, min(0.18, n / SR * 0.42))
    y = butter_filter(y * env, 3800.0, "low")
    return y * velocity * 0.30


def sidechain_envelope(frames: int, spb: int, kick_beats: list[float], depth: float = 0.42, release_s: float = 0.14) -> np.ndarray:
    duck = np.ones(frames)
    span = min(int(release_s * SR), frames)
    curve = 1.0 - depth * (1.0 - np.linspace(0.0, 1.0, span)) ** 1.6
    for kb in kick_beats:
        start = int(round(kb * spb)) % frames
        idx = (start + np.arange(span)) % frames
        duck[idx] = np.minimum(duck[idx], curve)
    return duck


# ---------------------------------------------------------------------------
# Track Rendering: Title + 4 Adaptive Gameplay Stems
# ---------------------------------------------------------------------------

def render_title_track(spec: dict) -> np.ndarray:
    """Spacious, warm, mellow title-screen groove — completely distinct from gameplay."""
    bpm = spec["title_bpm"]
    bars = spec["title_bars"]
    spb = samples_per_beat(bpm)
    beats = bars * 4
    frames = spb * beats
    root = spec["root"]
    chords = spec["chords"]
    bass_roots = spec["bass_roots"]
    seed = spec["seed"] + 500
    style = spec["style"]

    mix = np.zeros((frames, 2))
    soft_kick = kick_voice(punch=0.75, soft=True)

    # Melodic ambient bell motif per bar (pentatonic-friendly chord extensions).
    title_melody = [
        [(0.0, 4), (2.5, 3)],
        [(0.5, 2), (3.0, 4)],
        [(0.0, 3), (2.0, 2)],
        [(1.0, 4), (2.5, 1)],
        [(0.0, 4), (2.5, 3)],
        [(0.5, 4), (2.5, 2)],
        [(0.0, 3), (2.0, 4)],
        [(0.5, 2), (2.5, 0)],
    ]

    kick_beats: list[float] = []
    for bar in range(bars):
        bar_start = bar * 4 * spb
        chord = chords[bar % len(chords)]
        bass_midi = root + bass_roots[bar % len(bass_roots)] - 12

        # Lush warm pad across the whole bar.
        pad_freqs = [midi_hz(root + 12 + iv) for iv in chord[:4]]
        place(mix, bar_start, warm_pad_chord(pad_freqs, spb * 4, cutoff=1150.0) * 0.95)

        # Warm Rhodes arpeggiated roll on beat 1 and soft response on beat 3.
        for idx_n, iv in enumerate(chord[:4]):
            note_hz = midi_hz(root + 12 + iv)
            strum = int(idx_n * 0.022 * SR)
            rh = rhodes_note(note_hz, int(spb * 2.4), velocity=0.45, warm=True)
            place(mix, bar_start + strum, pan(rh, -0.35 + idx_n * 0.22))
        # Gentle Rhodes swell on beat 3
        rh2 = rhodes_note(midi_hz(root + 12 + chord[3]), int(spb * 1.6), velocity=0.32, warm=True)
        place(mix, bar_start + spb * 2, pan(rh2, 0.30))

        # Deep warm sub-bass (half-notes).
        sub1 = sub_bass_note(midi_hz(bass_midi), int(spb * 2.1))
        place(mix, bar_start, pan(sub1 * 0.78, 0.0))
        sub2 = sub_bass_note(midi_hz(bass_midi), int(spb * 1.8))
        place(mix, bar_start + spb * 2, pan(sub2 * 0.62, 0.0))

        # Minimal warm pulse: soft heartbeat kick on beat 1 (and gentle beat 3).
        place(mix, bar_start, pan(soft_kick * 0.52, 0.0))
        kick_beats.append(bar * 4.0)
        if style != "dnb":
            place(mix, bar_start + spb * 2, pan(soft_kick * 0.34, 0.0))
            kick_beats.append(bar * 4.0 + 2.0)

        # Soft brushed hi-hat off-beats.
        for step in range(4):
            h = hat_voice(seed + bar * 8 + step, open_=False, soft=True)
            place(mix, bar_start + step * spb + spb // 2, pan(h * 0.55, -0.25 if step % 2 == 0 else 0.25))

        # Delicate ambient Rhodes/bell melody floating on top.
        for beat_off, chord_idx in title_melody[bar % len(title_melody)]:
            iv = chord[chord_idx % len(chord)]
            hz = midi_hz(root + 24 + iv)
            pos = bar_start + int(round(beat_off * spb))
            bell = pluck_note(hz, int(spb * 1.2), bright=0.35)
            place(mix, pos, pan(bell * 0.52, 0.24 if bar % 2 == 0 else -0.24))

    # Gentle sidechain breathing + stereo ping-pong delay + lush warm room reverb.
    duck = sidechain_envelope(frames, spb, kick_beats, depth=0.22, release_s=0.18)
    mix *= duck[:, None]
    mix = wrap_ping_pong_delay(mix, int(spb * 0.75), feedback=0.32, wet=0.26)
    mix = wrap_stereo_reverb(mix, 0.85, seed + 33, decay=0.32, mix=0.34)
    mix = butter_filter(mix, 36.0, "high")
    mix = butter_filter(mix, 9500.0, "low")  # Cozy warm ceiling on menu!
    mix = soft_clip(mix, 1.04)

    rms = float(np.sqrt(np.mean(mix ** 2)))
    if rms > 1e-6:
        mix *= 0.115 / rms
    peak = float(np.max(np.abs(mix)))
    if peak > 0.82:
        mix *= 0.82 / peak
    return mix


def render_gameplay_stems(spec: dict) -> tuple[list[np.ndarray], np.ndarray]:
    """Renders 4 phase-locked stereo gameplay stems + their normalized full mix."""
    bpm = spec["game_bpm"]
    bars = spec["game_bars"]
    spb = samples_per_beat(bpm)
    beats = bars * 4
    frames = spb * beats
    root = spec["root"]
    chords = spec["chords"]
    bass_roots = spec["bass_roots"]
    seed = spec["seed"]
    style = spec["style"]

    # 4 stems: L0 Base, L1 Groove, L2 Drive, L3 Climax
    l0 = np.zeros((frames, 2))
    l1 = np.zeros((frames, 2))
    l2 = np.zeros((frames, 2))
    l3 = np.zeros((frames, 2))

    kick = kick_voice(punch=1.05, soft=False)
    snare = snare_clap_voice(seed + 11, style)

    # Track kick positions for crisp sidechain pumping on harmonic stems.
    kick_beats: list[float] = []

    # Distinct melodic hooks per style (16-bar form: A section bars 0..7, B section bars 8..15).
    if style == "dnb":
        # 160 BPM liquid DnB: 2 bars per chord -> spacious singable phrases!
        lead_phrases = [
            [(0.0, 4, 1.5), (2.5, 3, 1.5), (4.0, 2, 2.0)],
            [(0.5, 4, 1.5), (2.0, 3, 1.0), (3.5, 1, 2.0)],
            [(0.0, 3, 1.5), (2.5, 4, 1.5), (4.5, 2, 1.5)],
            [(0.0, 4, 1.0), (1.5, 3, 1.0), (3.0, 2, 2.5)],
            # B-section: slightly brighter & more active
            [(0.0, 4, 1.0), (1.5, 3, 1.0), (2.5, 4, 1.5), (5.0, 2, 1.5)],
            [(0.0, 4, 1.5), (2.0, 3, 1.0), (3.5, 4, 1.5), (5.5, 1, 1.5)],
            [(0.0, 3, 1.0), (1.5, 4, 1.5), (3.5, 2, 1.5), (5.5, 3, 1.5)],
            [(0.0, 4, 1.5), (2.0, 2, 1.5), (4.0, 1, 2.0)],
        ]
    elif style == "funk":
        # 118 BPM French-house / synth-funk: bouncy call-and-response per bar.
        lead_phrases = [
            [(0.5, 4, 0.75), (1.5, 3, 0.75), (2.5, 2, 1.0)],
            [(0.0, 3, 0.75), (1.5, 4, 1.25)],
            [(0.5, 4, 0.75), (1.5, 2, 0.75), (2.5, 3, 1.0)],
            [(0.0, 2, 1.0), (2.0, 1, 1.0)],
        ]
    else:
        # 128 BPM melodic electro: soaring heroic hook.
        lead_phrases = [
            [(0.0, 4, 1.0), (1.5, 3, 0.75), (2.5, 4, 1.25)],
            [(0.5, 2, 0.75), (1.5, 3, 0.75), (2.5, 1, 1.25)],
            [(0.0, 4, 0.75), (1.0, 3, 0.75), (2.0, 2, 1.25)],
            [(0.5, 3, 0.75), (1.5, 4, 1.0), (3.0, 2, 0.75)],
        ]

    for bar in range(bars):
        bar_start = bar * 4 * spb
        chord_idx = (bar // 2) % len(chords) if style == "dnb" else (bar % len(chords))
        chord = chords[chord_idx]
        bass_midi = root + bass_roots[chord_idx] - 12
        is_b_section = bar >= 8

        # ---- LAYER 0: Base (Kick, Sub-Bass, Warm Rhodes + Pad) ----
        if style == "dnb":
            # Classic liquid-DnB two-step kick: beat 0 and beat 2.5 (plus subtle bar-2 syncopation).
            place(l0, bar_start, pan(kick * 0.92, 0.0))
            place(l0, bar_start + int(2.5 * spb), pan(kick * 0.84, 0.0))
            kick_beats.extend([bar * 4.0, bar * 4.0 + 2.5])
            if bar % 2 == 1:
                place(l0, bar_start + int(3.75 * spb), pan(kick * 0.55, 0.0))
                kick_beats.append(bar * 4.0 + 3.75)
        else:
            # Tight four-on-the-floor kick.
            for beat in range(4):
                place(l0, bar_start + beat * spb, pan(kick * 0.90, 0.0))
                kick_beats.append(bar * 4.0 + beat)

        # Warm chord pads & Rhodes foundation.
        pad_freqs = [midi_hz(root + 12 + iv) for iv in chord[:4]]
        if style != "dnb" or bar % 2 == 0:
            pad_len = spb * (8 if style == "dnb" else 4)
            place(l0, bar_start, warm_pad_chord(pad_freqs, pad_len, cutoff=1450.0) * 0.78)
            for idx_n, iv in enumerate(chord[:4]):
                rh = rhodes_note(midi_hz(root + 12 + iv), int(spb * (3.6 if style == "dnb" else 2.2)), velocity=0.42, warm=True)
                place(l0, bar_start + int(idx_n * 0.012 * SR), pan(rh, -0.32 + idx_n * 0.21))
        if style == "funk":
            # Funky off-beat Rhodes comping on beat 2.5.
            for idx_n, iv in enumerate(chord[1:4]):
                rh = rhodes_note(midi_hz(root + 12 + iv), int(spb * 0.65), velocity=0.36, warm=False)
                place(l0, bar_start + int(2.5 * spb), pan(rh, -0.25 + idx_n * 0.25))

        # Deep warm sub-bass.
        if style == "dnb":
            place(l0, bar_start, pan(sub_bass_note(midi_hz(bass_midi), int(spb * 2.4)), 0.0))
            place(l0, bar_start + int(2.5 * spb), pan(sub_bass_note(midi_hz(bass_midi), int(spb * 1.45)), 0.0))
        else:
            place(l0, bar_start, pan(sub_bass_note(midi_hz(bass_midi), int(spb * 1.9)), 0.0))
            place(l0, bar_start + spb * 2, pan(sub_bass_note(midi_hz(bass_midi), int(spb * 1.9)), 0.0))

        # ---- LAYER 1: Groove (Snare/Clap, Hats, Shaker, Turnaround Fills) ----
        if style == "dnb":
            # Crisp snare on beat 1 (beat 2 in 1-indexed) and beat 3 (beat 4)
            place(l1, bar_start + spb, pan(snare * 0.78, 0.05))
            place(l1, bar_start + spb * 3, pan(snare * 0.80, -0.05))
            # Soft ghost snare on 1.75 & 2.25 for authentic liquid breakbeat pocket!
            place(l1, bar_start + int(1.75 * spb), pan(snare * 0.22, -0.15))
            place(l1, bar_start + int(2.25 * spb), pan(snare * 0.18, 0.15))
            for step in range(8):
                pos = bar_start + step * (spb // 2)
                vel = 0.72 if step % 2 == 0 else 0.44
                place(l1, pos, pan(hat_voice(seed + bar * 16 + step, open_=False) * vel, -0.32 if step % 2 == 0 else 0.28))
            for step in range(4):
                place(l1, bar_start + step * spb + spb // 2, pan(shaker_voice(seed + 400 + bar * 4 + step), 0.38))
        else:
            # Snare/clap on beats 2 & 4
            place(l1, bar_start + spb, pan(snare * 0.72, 0.06))
            place(l1, bar_start + spb * 3, pan(snare * 0.75, -0.06))
            for beat in range(4):
                # Crisp off-beat open/semi-open hat + subtle 16th closed groove
                place(l1, bar_start + beat * spb + spb // 2, pan(hat_voice(seed + bar * 8 + beat, open_=True) * 0.72, 0.34))
                place(l1, bar_start + beat * spb + spb // 4, pan(hat_voice(seed + 100 + bar * 8 + beat, open_=False) * 0.42, -0.28))
                place(l1, bar_start + beat * spb + (3 * spb) // 4, pan(hat_voice(seed + 200 + bar * 8 + beat, open_=False) * 0.48, -0.22))
                place(l1, bar_start + beat * spb, pan(shaker_voice(seed + 500 + bar * 4 + beat), 0.22))
            if bar in (7, 15):
                # Clean musical fill into next 8-bar section.
                place(l1, bar_start + int(3.25 * spb), pan(snare * 0.38, -0.18))
                place(l1, bar_start + int(3.50 * spb), pan(snare * 0.48, 0.18))
                place(l1, bar_start + int(3.75 * spb), pan(snare * 0.56, 0.0))

        # ---- LAYER 2: Drive (Energetic Bassline + Stereo Pluck Arpeggio) ----
        if style == "dnb":
            # Rolling warm bass accents + sparkling 8th-note pentatonic pluck arp.
            bass_steps = [(0.0, 0, 0.9), (1.5, 0, 0.7), (2.5, 7, 0.85), (3.5, 12, 0.75)]
            for b_off, semi, vel in bass_steps:
                b = drive_bass_note(midi_hz(bass_midi + 12 + semi), int(spb * 0.75), bright=0.45)
                place(l2, bar_start + int(b_off * spb), pan(b * vel, -0.06))
            arp_order = [0, 2, 3, 4, 2, 3, 4, 1]
            for step in range(8):
                iv = chord[arp_order[step] % len(chord)]
                hz = midi_hz(root + 24 + iv)
                p = pluck_note(hz, int(spb * 0.52), bright=0.55 if not is_b_section else 0.72)
                vel = 0.65 if step % 2 == 0 else 0.42
                place(l2, bar_start + step * (spb // 2), pan(p * vel, -0.42 if step % 2 == 0 else 0.42))
        elif style == "funk":
            # Funky octave slap-bass groove + sparkling 16th pluck arp.
            bass_steps = [
                (0.0, 0, 0.95), (0.75, 12, 0.75), (1.5, 0, 0.85),
                (2.0, 7, 0.78), (2.5, 12, 0.88), (3.25, 10, 0.70), (3.5, 12, 0.82),
            ]
            for b_off, semi, vel in bass_steps:
                b = drive_bass_note(midi_hz(bass_midi + 12 + semi), int(spb * 0.44), bright=0.62)
                place(l2, bar_start + int(b_off * spb), pan(b * vel, -0.05))
            arp_order = [0, 1, 2, 3, 4, 3, 2, 1]
            for step in range(8):
                if step in (1, 5):
                    continue  # Leave funky breathing room!
                iv = chord[arp_order[step] % len(chord)]
                hz = midi_hz(root + 24 + iv)
                p = pluck_note(hz, int(spb * 0.45), bright=0.65)
                place(l2, bar_start + step * (spb // 2), pan(p * 0.62, -0.45 if step % 2 == 0 else 0.45))
        else:
            # Electro: rolling 8th-note pulse bass + cascading 16th-note bright arp.
            for step in range(8):
                semi = 12 if step % 2 == 1 else 0
                if step == 6:
                    semi = 7
                b = drive_bass_note(midi_hz(bass_midi + 12 + semi), int(spb * 0.45), bright=0.58)
                vel = 0.86 if step % 2 == 0 else 0.64
                place(l2, bar_start + step * (spb // 2), pan(b * vel, -0.04))
            arp_order = [0, 2, 3, 4, 3, 2, 4, 1, 0, 2, 4, 3, 2, 3, 4, 2]
            for step in range(16):
                if step % 4 == 0:
                    continue  # Let kick breathe on downbeats!
                iv = chord[arp_order[step] % len(chord)]
                hz = midi_hz(root + 24 + iv)
                p = pluck_note(hz, int(spb * 0.28), bright=0.68 if is_b_section else 0.54)
                pan_pos = -0.48 + 0.96 * ((step % 4) / 3.0)
                place(l2, bar_start + step * (spb // 4), pan(p * 0.48, pan_pos))

        # ---- LAYER 3: Climax (Memorable Melody Lead + Upper Shimmer) ----
        if style == "dnb":
            if bar % 2 == 0:
                phrase = lead_phrases[(bar // 2) % len(lead_phrases)]
                for b_off, c_idx, dur_b in phrase:
                    iv = chord[c_idx % len(chord)]
                    oct_shift = 36 if (is_b_section and b_off >= 2.0) else 24
                    hz = midi_hz(root + oct_shift + iv)
                    lead = lead_bell_note(hz, int(spb * dur_b), velocity=0.82)
                    place(l3, bar_start + int(b_off * spb), pan(lead, 0.22 if (bar // 2) % 2 == 0 else -0.22))
            # Sparkling off-beat open hat shimmer on climax layer
            for beat in range(4):
                place(l3, bar_start + beat * spb + spb // 2, pan(hat_voice(seed + 700 + bar * 4 + beat, open_=True) * 0.48, 0.45))
        else:
            phrase = lead_phrases[bar % len(lead_phrases)]
            for b_off, c_idx, dur_b in phrase:
                iv = chord[c_idx % len(chord)]
                oct_shift = 36 if (is_b_section and c_idx >= 3) else 24
                hz = midi_hz(root + oct_shift + iv)
                lead = lead_bell_note(hz, int(spb * dur_b), velocity=0.80 if not is_b_section else 0.88)
                place(l3, bar_start + int(b_off * spb), pan(lead, 0.24 if bar % 2 == 0 else -0.24))
            # Warm high shimmer chord swell on B-section downbeats
            if is_b_section and bar % 2 == 0:
                hi_freqs = [midi_hz(root + 24 + iv) for iv in chord[2:5]]
                place(l3, bar_start, warm_pad_chord(hi_freqs, spb * 4, cutoff=2400.0) * 0.32)

    # Apply cohesive sidechain pumping to harmonic/melodic layers (L0 pad/sub, L2 drive, L3 lead).
    duck_l0 = sidechain_envelope(frames, spb, kick_beats, depth=0.30, release_s=0.12)
    duck_l2 = sidechain_envelope(frames, spb, kick_beats, depth=0.40, release_s=0.13)
    duck_l3 = sidechain_envelope(frames, spb, kick_beats, depth=0.25, release_s=0.11)

    # Keep L0 kick punchy while ducking slightly overall; L2/L3 get ping-pong delay + lush room glue.
    l0 = l0 * (0.35 + 0.65 * duck_l0[:, None])
    l2 = l2 * duck_l2[:, None]
    l3 = l3 * duck_l3[:, None]

    delay_steps = int(spb * (0.75 if style != "dnb" else 1.5))
    l2 = wrap_ping_pong_delay(l2, delay_steps, feedback=0.26, wet=0.22)
    l3 = wrap_ping_pong_delay(l3, delay_steps, feedback=0.30, wet=0.28)

    l0 = wrap_stereo_reverb(l0, 0.45, seed + 41, decay=0.16, mix=0.14)
    l1 = wrap_stereo_reverb(l1, 0.30, seed + 42, decay=0.11, mix=0.10)
    l2 = wrap_stereo_reverb(l2, 0.42, seed + 43, decay=0.15, mix=0.16)
    l3 = wrap_stereo_reverb(l3, 0.62, seed + 44, decay=0.24, mix=0.26)

    stems = [l0, l1, l2, l3]
    cleaned: list[np.ndarray] = []
    for idx, stem in enumerate(stems):
        hp = 34.0 if idx == 0 else (95.0 if idx == 1 else (75.0 if idx == 2 else 180.0))
        lp = 11500.0 if idx == 0 else 13000.0
        s = butter_filter(stem, hp, "high")
        s = butter_filter(s, lp, "low")
        cleaned.append(s)

    # Normalize ALL 4 stems using ONE shared gain computed from their sum so:
    #   L0 + L1 + L2 + L3 == full_mix (exact balance, zero clipping when all 4 play!)
    full_mix = cleaned[0] + cleaned[1] + cleaned[2] + cleaned[3]
    rms = float(np.sqrt(np.mean(full_mix ** 2)))
    gain = (0.145 / rms) if rms > 1e-6 else 1.0
    scaled_peak = float(np.max(np.abs(full_mix))) * gain
    if scaled_peak > 0.86:
        gain *= 0.86 / scaled_peak

    stems_out = [soft_clip(s * gain, 1.04) for s in cleaned]
    master_out = soft_clip(full_mix * gain, 1.04)
    return stems_out, master_out


def encode_caf(wav_path: Path, caf_path: Path) -> None:
    caf_path.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(
        ["afconvert", "-f", "caff", "-d", "LEI16@44100", str(wav_path), str(caf_path)],
        check=True,
    )


def encode_m4a(wav_path: Path, m4a_path: Path, bitrate: int = 128_000) -> None:
    m4a_path.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(
        ["afconvert", "-f", "m4af", "-d", "aac", "-b", str(bitrate), str(wav_path), str(m4a_path)],
        check=True,
    )


def generate_all(out_dir: Path, install_dir: Path | None) -> None:
    sound_wav = out_dir / "sound"
    music_wav = out_dir / "music"

    sfx = render_sfx()
    for name, samples in sfx.items():
        wp = sound_wav / f"{name}.wav"
        write_wav(wp, samples, 1)
        if install_dir is not None:
            encode_caf(wp, install_dir / "sound" / f"{name}.caf")

    for name, spec in TRACKS.items():
        title_mix = render_title_track(spec)
        title_wp = music_wav / f"{name}-title.wav"
        write_wav(title_wp, title_mix, 2)

        stems, master = render_gameplay_stems(spec)
        master_wp = music_wav / f"{name}.wav"
        write_wav(master_wp, master, 2)

        stem_wps: list[Path] = []
        for idx, stem in enumerate(stems):
            swp = music_wav / f"{name}-l{idx}.wav"
            write_wav(swp, stem, 2)
            stem_wps.append(swp)

        if install_dir is not None:
            encode_m4a(title_wp, install_dir / "music" / f"{name}-title.m4a", bitrate=128_000)
            encode_m4a(master_wp, install_dir / "music" / f"{name}.m4a", bitrate=128_000)
            for idx, swp in enumerate(stem_wps):
                encode_m4a(swp, install_dir / "music" / f"{name}-l{idx}.m4a", bitrate=112_000)

        print(
            f"track {name}: title={len(title_mix)/SR:.2f}s@{spec['title_bpm']}bpm "
            f"game={len(master)/SR:.2f}s@{spec['game_bpm']}bpm (4 stems + master)"
        )

    print(f"wrote {len(sfx)} cues and {len(TRACKS)} multi-layer tracks")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", help="Output scratch directory for WAV files")
    parser.add_argument(
        "--install",
        action="store_true",
        help="Encode and install .caf/.m4a assets directly into Assets/sound and Assets/music",
    )
    args = parser.parse_args()

    repo_root = Path(__file__).resolve().parent.parent
    install_dir = (repo_root / "Assets") if args.install else None

    if args.out:
        generate_all(Path(args.out), install_dir)
    elif args.install:
        with tempfile.TemporaryDirectory() as tmp:
            generate_all(Path(tmp), install_dir)
    else:
        parser.error("Provide --out <dir> and/or --install")


if __name__ == "__main__":
    main()
