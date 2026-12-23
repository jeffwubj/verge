#!/usr/bin/env python3
"""Deterministic original sound effects and music for Verge.

Writes mono 16-bit WAV cues and stereo music loops into a scratch directory.
Nothing here reads or transforms any existing recording: every sample is
synthesized from oscillators and seeded noise.

Gameplay and title tempos match `SynthAudioEngine.tempo(for:isTitle:)`, because
the rhythm bonus keeps using that clock when a bundled track is playing.
Each loop is an exact whole number of beats, and note tails wrap to the start
so the loop point does not click.

Usage:
  python3 scripts/generate_audio.py --out /tmp/verge-audio
"""

from __future__ import annotations

import argparse
import math
import wave
from pathlib import Path

import numpy as np
from scipy.signal import lfilter

SR = 44_100

# Same nominal tempos as SynthAudioEngine.tempo(for:isTitle:).
TRACKS = {
    "run": {"title": 84.0, "game": 112.0, "root": 50, "prog": [0, 5, 3, 6]},
    "daringescape": {"title": 96.0, "game": 132.0, "root": 45, "prog": [0, 6, 5, 4]},
    "machrunner": {"title": 100.0, "game": 140.0, "root": 40, "prog": [0, 5, 6, 3]},
}


def midi_hz(note: float) -> float:
    return 440.0 * (2.0 ** ((note - 69.0) / 12.0))


def env_exp(n: int, decay: float) -> np.ndarray:
    t = np.arange(n) / SR
    return np.exp(-t / max(decay, 1e-4))


def sine(freq: float, n: int, phase: float = 0.0) -> np.ndarray:
    t = np.arange(n) / SR
    return np.sin(2 * math.pi * freq * t + phase)


def square(freq: float, n: int) -> np.ndarray:
    t = np.arange(n) / SR
    return np.sign(np.sin(2 * math.pi * freq * t))


def saw(freq: float, n: int) -> np.ndarray:
    t = np.arange(n) / SR
    return 2.0 * ((t * freq) % 1.0) - 1.0


def noise(n: int, seed: int) -> np.ndarray:
    rng = np.random.default_rng(seed)
    return rng.uniform(-1.0, 1.0, n)


def lowpass(x: np.ndarray, cutoff: float) -> np.ndarray:
    # One-pole lowpass. Vectorized so a full music loop stays cheap to render.
    a = math.exp(-2 * math.pi * cutoff / SR)
    return lfilter([1 - a], [1, -a], x)


def highpass(x: np.ndarray, cutoff: float) -> np.ndarray:
    return x - lowpass(x, cutoff)


def normalize(x: np.ndarray, peak: float = 0.89) -> np.ndarray:
    m = float(np.max(np.abs(x))) if x.size else 0.0
    if m < 1e-9:
        return x
    return x * (peak / m)


def fade_edges(x: np.ndarray, ms: float = 4.0) -> np.ndarray:
    n = min(len(x) // 2, int(SR * ms / 1000))
    if n <= 1:
        return x
    ramp = np.linspace(0.0, 1.0, n)
    y = x.copy()
    y[:n] *= ramp
    y[-n:] *= ramp[::-1]
    return y


def write_wav(path: Path, samples: np.ndarray, channels: int) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    clipped = np.clip(samples, -1.0, 1.0)
    pcm = (clipped * 32767.0).astype(np.int16)
    with wave.open(str(path), "wb") as wav:
        wav.setnchannels(channels)
        wav.setsampwidth(2)
        wav.setframerate(SR)
        if channels == 1:
            wav.writeframes(pcm.tobytes())
        else:
            wav.writeframes(pcm.reshape(-1, 2).tobytes())


def tone_blip(freq: float, dur: float, decay: float, seed: int) -> np.ndarray:
    n = int(SR * dur)
    body = sine(freq, n) * 0.7 + sine(freq * 2.01, n) * 0.2
    click = highpass(noise(n, seed), 1800) * env_exp(n, 0.012) * 0.35
    return fade_edges(normalize((body * env_exp(n, decay) + click)))


def footstep(seed: int, metal: bool) -> np.ndarray:
    n = int(SR * (0.09 if metal else 0.07))
    thump_hz = 180 + (seed % 5) * 12
    body = sine(thump_hz, n) * env_exp(n, 0.028)
    grit = lowpass(noise(n, seed), 900 if not metal else 2400) * env_exp(n, 0.018)
    if metal:
        grit += sine(1480 + seed * 7, n) * env_exp(n, 0.02) * 0.25
    return fade_edges(normalize(body * 0.8 + grit * 0.45, 0.72))


def impact(seed: int, dur: float, low: float, bright: float) -> np.ndarray:
    n = int(SR * dur)
    body = sine(low, n) * env_exp(n, dur * 0.35)
    body += sine(low * 1.5, n) * env_exp(n, dur * 0.18) * 0.4
    grit = lowpass(noise(n, seed), bright) * env_exp(n, dur * 0.22)
    return fade_edges(normalize(body * 0.75 + grit * 0.55))


def glass(seed: int) -> np.ndarray:
    n = int(SR * 0.28)
    shards = np.zeros(n)
    rng = np.random.default_rng(seed)
    for i in range(7):
        start = int(rng.integers(0, n // 3))
        length = n - start
        freq = 1800 + rng.uniform(0, 4200)
        shards[start:] += sine(freq, length) * env_exp(length, 0.05) * rng.uniform(0.15, 0.4)
    shards += highpass(noise(n, seed + 3), 2500) * env_exp(n, 0.08) * 0.5
    return fade_edges(normalize(shards, 0.8))


def flap(seed: int) -> np.ndarray:
    n = int(SR * 0.11)
    whoosh = lowpass(noise(n, seed), 1400 + seed * 80) * env_exp(n, 0.04)
    whoosh *= np.linspace(0.2, 1.0, n) ** 0.4
    return fade_edges(normalize(whoosh, 0.7))


def whoosh(dur: float, seed: int, rising: bool) -> np.ndarray:
    n = int(SR * dur)
    raw = noise(n, seed)
    sweep = np.linspace(400 if rising else 2200, 2400 if rising else 500, n)
    # Crude time-varying brightness: mix a dull and a bright band.
    dull = lowpass(raw, 700)
    bright = highpass(raw, 1600)
    mix = dull * (1 - sweep / 2600) + bright * (sweep / 2600)
    shape = np.sin(np.linspace(0, math.pi, n)) ** 1.2
    return fade_edges(normalize(mix * shape, 0.78))


def rumble(dur: float, seed: int, hz: float) -> np.ndarray:
    n = int(SR * dur)
    body = sine(hz, n) * env_exp(n, dur * 0.45)
    body += sine(hz * 0.5, n) * env_exp(n, dur * 0.6) * 0.6
    grit = lowpass(noise(n, seed), 500) * env_exp(n, dur * 0.3)
    return fade_edges(normalize(body + grit * 0.5, 0.86))


def render_sfx() -> dict[str, np.ndarray]:
    cues = {
        "jump1": tone_blip(420, 0.16, 0.07, 11),
        "jump2": tone_blip(500, 0.15, 0.065, 12),
        "jump3": tone_blip(620, 0.18, 0.08, 13),
        "tumble": impact(21, 0.32, 140, 800),
        "wall": impact(22, 0.14, 110, 600),
        "glass1": glass(31),
        "glass2": glass(37),
        "obstacle1": impact(41, 0.16, 220, 1600),
        "obstacle2": impact(42, 0.15, 260, 1800),
        "obstacle3": impact(43, 0.17, 190, 1400),
        "flap1": flap(51),
        "flap2": flap(52),
        "flap3": flap(53),
        "bomb_pre": whoosh(0.42, 61, rising=True),
        "bomb_launch": whoosh(0.36, 62, rising=True),
        "bomb_explode": rumble(0.55, 63, 70),
        "bomb_hit": impact(64, 0.28, 90, 900),
        "crumble": impact(71, 0.40, 95, 700),
        "giant_leg": rumble(0.38, 81, 55),
        "giant_leg_release": rumble(0.62, 82, 48),
        "flyby": whoosh(0.48, 91, rising=False),
    }
    for i, name in enumerate(["foot1", "foot2", "foot3", "foot4"], start=1):
        cues[name] = footstep(100 + i, metal=False)
    for i, name in enumerate(["footc1", "footc2", "footc3", "footc4"], start=1):
        cues[name] = footstep(200 + i, metal=True)
    return cues


def place(buf: np.ndarray, start: int, wave: np.ndarray) -> None:
    """Add `wave` into a looping buffer, wrapping the tail back to the start."""
    n = len(buf)
    if n == 0 or len(wave) == 0:
        return
    idx = (start + np.arange(len(wave))) % n
    np.add.at(buf, idx, wave)


def kick(n: int) -> np.ndarray:
    t = np.arange(n) / SR
    freq = 140 * np.exp(-t * 18) + 42
    phase = 2 * math.pi * np.cumsum(freq) / SR
    return np.sin(phase) * np.exp(-t * 14)


def hat(n: int, seed: int, open_: bool) -> np.ndarray:
    decay = 0.09 if open_ else 0.025
    return highpass(noise(n, seed), 6000) * env_exp(n, decay) * (0.22 if open_ else 0.16)


def snare(n: int, seed: int) -> np.ndarray:
    body = sine(190, n) * env_exp(n, 0.06) * 0.35
    return body + highpass(noise(n, seed), 1800) * env_exp(n, 0.07) * 0.45


def render_loop(bpm: float, bars: int, root: int, prog: list[int], seed: int, title: bool) -> np.ndarray:
    spb = int(round(60.0 / bpm * SR))
    beats = bars * 4
    frames = spb * beats
    left = np.zeros(frames)
    right = np.zeros(frames)
    scale = [0, 2, 3, 5, 7, 8, 10]
    rng = np.random.default_rng(seed)

    kick_n = int(SR * 0.22)
    snare_n = int(SR * 0.16)
    hat_n = int(SR * 0.12)
    kick_w = kick(kick_n)
    snare_w = snare(snare_n, seed + 1)

    for beat in range(beats):
        start = beat * spb
        bar = beat // 4
        step = beat % 4
        chord = prog[bar % len(prog)]
        bass_note = root + scale[chord % len(scale)] - 12

        # Bass on every beat, a fifth above on the off half of the bar.
        bass_len = int(spb * 0.92)
        bass_freq = midi_hz(bass_note + (7 if step == 2 else 0))
        bass = saw(bass_freq, bass_len) * env_exp(bass_len, 0.18 if not title else 0.28) * 0.22
        bass = lowpass(bass, 420)
        place(left, start, bass)
        place(right, start, bass)

        if not title or step in (0, 2):
            place(left, start, kick_w * 0.9)
            place(right, start, kick_w * 0.9)
        if step in (1, 3):
            place(left, start, snare_w * 0.7)
            place(right, start + 40, snare_w * 0.55)

        hat_w = hat(hat_n, seed + 10 + beat, open_=(step == 3 and not title))
        place(left, start, hat_w * 0.8)
        place(right, start, hat_w)
        if not title:
            half = start + spb // 2
            hat2 = hat(hat_n, seed + 40 + beat, open_=False)
            place(left, half, hat2)
            place(right, half, hat2 * 0.85)

        # Chord stab at the start of each bar.
        if step == 0:
            stab_len = int(spb * (1.6 if title else 0.7))
            stab = np.zeros(stab_len)
            for interval in (0, 3, 7):
                note = root + 12 + scale[(chord + interval) % len(scale)] + 12 * ((chord + interval) // len(scale))
                stab += square(midi_hz(note), stab_len) * 0.08
            stab *= env_exp(stab_len, 0.22 if title else 0.12)
            stab = lowpass(stab, 1800)
            place(left, start, stab * 0.9)
            place(right, start, stab)

        # Sparse lead so the loop has a tune without crowding the run.
        if (not title and step == 0 and bar % 2 == 0) or (title and step == 0):
            lead_len = int(spb * (1.4 if title else 0.85))
            degree = int(rng.integers(0, len(scale)))
            lead_note = root + 24 + scale[degree]
            lead = sine(midi_hz(lead_note), lead_len) * env_exp(lead_len, 0.2) * 0.16
            lead += sine(midi_hz(lead_note) * 2, lead_len) * env_exp(lead_len, 0.08) * 0.04
            place(left, start + spb // 4, lead)
            place(right, start, lead * 0.75)

    stereo = np.stack([left, right], axis=1)
    # Gentle bus compression by peak limiting, then leave headroom for the mixer.
    peak = float(np.max(np.abs(stereo)))
    if peak > 0:
        stereo *= 0.78 / peak
    return stereo


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", required=True)
    args = parser.parse_args()
    out = Path(args.out)
    sound = out / "sound"
    music = out / "music"

    for name, samples in render_sfx().items():
        write_wav(sound / f"{name}.wav", samples, 1)

    for index, (track, spec) in enumerate(TRACKS.items()):
        title = render_loop(spec["title"], bars=8, root=spec["root"], prog=spec["prog"], seed=300 + index, title=True)
        game = render_loop(spec["game"], bars=32, root=spec["root"], prog=spec["prog"], seed=400 + index, title=False)
        write_wav(music / f"{track}-title.wav", title, 2)
        write_wav(music / f"{track}.wav", game, 2)
        for label, bpm, bars in (("title", spec["title"], 8), ("game", spec["game"], 32)):
            spb = int(round(60.0 / bpm * SR))
            print(f"{track} {label}: {bars * 4 * spb} frames, {spb} samples/beat")

    print(f"wrote {len(list(sound.glob('*.wav')))} cues and {len(list(music.glob('*.wav')))} tracks to {out}")


if __name__ == "__main__":
    main()
