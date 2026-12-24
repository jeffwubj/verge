#!/usr/bin/env python3
"""Deterministic original sound effects and music for Verge.

Writes mono 16-bit WAV cues and stereo music loops into a scratch directory.
Nothing here reads or transforms any existing recording: every sample is
synthesized from band-limited oscillators and seeded noise.

Gameplay and title tempos match `SynthAudioEngine.tempo(for:isTitle:)`, because
the rhythm bonus keeps using that clock when a bundled track is playing.
Each loop is an exact whole number of beats. Delay and reverb tails wrap back
to the start so the loop point stays continuous.

Usage:
  python3 scripts/generate_audio.py --out /tmp/verge-audio
"""

from __future__ import annotations

import argparse
import math
import wave
from pathlib import Path

import numpy as np
from scipy.signal import butter, fftconvolve, sosfilt

SR = 44_100

# Same nominal tempos as SynthAudioEngine.tempo(for:isTitle:).
TRACKS = {
    "run": {
        "title": 84.0,
        "game": 112.0,
        "root": 50,
        "scale": [0, 2, 3, 5, 7, 9, 10],
        "prog": [0, 5, 3, 4, 0, 5, 6, 4],
        "bright": 0.55,
    },
    "daringescape": {
        "title": 96.0,
        "game": 132.0,
        "root": 45,
        "scale": [0, 2, 3, 5, 7, 8, 10],
        "prog": [0, 6, 5, 4, 0, 3, 5, 4],
        "bright": 0.72,
    },
    "machrunner": {
        "title": 100.0,
        "game": 140.0,
        "root": 41,
        "scale": [0, 1, 3, 5, 7, 8, 10],
        "prog": [0, 5, 6, 3, 0, 5, 1, 4],
        "bright": 0.4,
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


def exp_env(n: int, decay: float) -> np.ndarray:
    t = np.arange(n) / SR
    return np.exp(-t / max(decay, 1e-4))


def additive(freq: float, n: int, amps: list[float], phase: float = 0.0) -> np.ndarray:
    t = np.arange(n) / SR
    out = np.zeros(n)
    for k, amp in enumerate(amps, start=1):
        if amp == 0 or k * freq >= SR * 0.46:
            break
        out += amp * np.sin(2 * math.pi * k * freq * t + phase * k)
    return out


def saw_amps(count: int = 18, tilt: float = 1.0) -> list[float]:
    return [1.0 / (k ** tilt) for k in range(1, count + 1)]


def square_amps(count: int = 12) -> list[float]:
    return [0.0 if k % 2 == 0 else 1.0 / k for k in range(1, count + 1)]


def tri_amps(count: int = 10) -> list[float]:
    amps = []
    for k in range(1, count + 1):
        if k % 2 == 0:
            amps.append(0.0)
        else:
            sign = 1.0 if ((k - 1) // 2) % 2 == 0 else -1.0
            amps.append(sign / (k * k))
    return amps


def noise(n: int, seed: int) -> np.ndarray:
    return np.random.default_rng(seed).uniform(-1.0, 1.0, n)


def soft_clip(x: np.ndarray, drive: float = 1.2) -> np.ndarray:
    return np.tanh(x * drive) / math.tanh(drive)


def fade_edges(x: np.ndarray, ms: float = 3.0) -> np.ndarray:
    n = min(len(x) // 3, max(1, int(SR * ms / 1000)))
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


def place(buf: np.ndarray, start: int, wave: np.ndarray) -> None:
    n = len(buf)
    if n == 0 or len(wave) == 0:
        return
    idx = (start + np.arange(len(wave))) % n
    if buf.ndim == 1:
        np.add.at(buf, idx, wave)
    else:
        np.add.at(buf[:, 0], idx, wave[:, 0])
        np.add.at(buf[:, 1], idx, wave[:, 1])


def pan(mono: np.ndarray, pos: float) -> np.ndarray:
    pos = float(np.clip(pos, -1.0, 1.0))
    left = math.cos((pos + 1) * math.pi / 4)
    right = math.sin((pos + 1) * math.pi / 4)
    return np.stack([mono * left, mono * right], axis=1)


def wrap_convolve(x: np.ndarray, ir: np.ndarray) -> np.ndarray:
    """Convolve a loop with an impulse, folding the tail back onto the start."""
    if x.ndim == 1:
        wet = fftconvolve(x, ir, mode="full")
        out = wet[: len(x)].copy()
        tail = wet[len(x) :]
        out[: len(tail)] += tail[: len(out)]
        return out
    cols = [wrap_convolve(x[:, c], ir) for c in range(x.shape[1])]
    return np.stack(cols, axis=1)


def room_ir(seconds: float, seed: int, decay: float) -> np.ndarray:
    n = int(seconds * SR)
    ir = noise(n, seed) * exp_env(n, decay)
    ir = butter_filter(ir, 4200, "low")
    ir[0] = 1.0
    ir /= np.max(np.abs(ir))
    return ir * 0.35


# ---------------------------------------------------------------------------
# Sound effects
# ---------------------------------------------------------------------------

def cue_jump(seed: int, start_hz: float, end_hz: float) -> np.ndarray:
    # Short rising chirp, closer to a game jump than a long synth sweep.
    n = int(SR * 0.11)
    t = np.arange(n) / SR
    freq = start_hz * (end_hz / start_hz) ** (t / max(t[-1], 1e-6))
    phase = 2 * math.pi * np.cumsum(freq) / SR
    body = np.sin(phase) * exp_env(n, 0.045)
    body += 0.18 * np.sin(2 * phase) * exp_env(n, 0.025)
    tick = butter_filter(noise(n, seed), 2400, "high") * exp_env(n, 0.006) * 0.22
    y = soft_clip(body + tick)
    y = butter_filter(y, 140, "high")
    y = butter_filter(y, 5200, "low")
    return fade_edges(normalize_peak(y, 0.8), ms=2)


def cue_foot(seed: int, metal: bool) -> np.ndarray:
    n = int(SR * (0.055 if metal else 0.045))
    thump_hz = (240 if metal else 170) + (seed % 5) * 8
    body = additive(thump_hz, n, [1.0, 0.25]) * exp_env(n, 0.016)
    grit = butter_filter(noise(n, seed), 1800 if not metal else 3200, "low")
    grit = butter_filter(grit, 250, "high") * exp_env(n, 0.01) * 0.55
    y = body * 0.7 + grit
    if metal:
        y += np.sin(2 * math.pi * (1680 + seed * 9) * np.arange(n) / SR) * exp_env(n, 0.018) * 0.28
    y = butter_filter(y, 90, "high")
    return fade_edges(normalize_peak(soft_clip(y), 0.58), ms=1.5)


def cue_impact(seed: int, dur: float, low: float, bright: float, peak: float) -> np.ndarray:
    n = int(SR * dur)
    body = additive(low, n, [1.0, 0.4, 0.15]) * exp_env(n, dur * 0.22)
    debris = butter_filter(noise(n, seed), bright, "low")
    debris = butter_filter(debris, 180, "high") * exp_env(n, dur * 0.12)
    click = butter_filter(noise(n, seed + 9), 2800, "high") * exp_env(n, 0.005) * 0.4
    y = soft_clip(body * 0.85 + debris * 0.4 + click)
    y = butter_filter(y, 50, "high")
    y = butter_filter(y, 6200, "low")
    return fade_edges(normalize_peak(y, peak), ms=2)


def cue_glass(seed: int) -> np.ndarray:
    n = int(SR * 0.28)
    rng = np.random.default_rng(seed)
    y = np.zeros(n)
    crack = butter_filter(noise(int(0.02 * SR), seed), 4000, "high") * exp_env(int(0.02 * SR), 0.006)
    y[: len(crack)] += crack * 0.7
    for _ in range(8):
        start = int(rng.integers(0, int(0.03 * SR)))
        length = n - start
        freq = float(rng.uniform(1800, 5600))
        partial = np.sin(2 * math.pi * freq * np.arange(length) / SR)
        y[start:] += partial * exp_env(length, float(rng.uniform(0.025, 0.07))) * float(rng.uniform(0.06, 0.16))
    shard = butter_filter(noise(n, seed + 4), 7000, "low")
    shard = butter_filter(shard, 2200, "high") * exp_env(n, 0.045) * 0.35
    y = soft_clip(y + shard)
    y = butter_filter(y, 8500, "low")
    return fade_edges(normalize_peak(y, 0.76), ms=2)


def cue_flap(seed: int) -> np.ndarray:
    n = int(SR * 0.13)
    whoosh = butter_filter(noise(n, seed), 1600 + seed * 40, "low")
    whoosh = butter_filter(whoosh, 300, "high")
    shape = np.sin(np.linspace(0, math.pi, n)) ** 1.4
    return fade_edges(normalize_peak(whoosh * shape, 0.55))


def cue_whoosh(dur: float, seed: int, rising: bool, peak: float) -> np.ndarray:
    n = int(SR * dur)
    raw = noise(n, seed)
    chunks = 8
    y = np.zeros(n)
    for i in range(chunks):
        a = i * n // chunks
        b = (i + 1) * n // chunks
        frac = i / (chunks - 1)
        cutoff = (500 + 2200 * frac) if rising else (2600 - 1900 * frac)
        piece = butter_filter(raw[a:b], cutoff, "low")
        piece = butter_filter(piece, 220, "high")
        y[a:b] = piece
    shape = np.sin(np.linspace(0, math.pi, n)) ** 1.15
    y = soft_clip(y * shape)
    return fade_edges(normalize_peak(y, peak))


def cue_rumble(dur: float, seed: int, hz: float, peak: float) -> np.ndarray:
    n = int(SR * dur)
    t = np.arange(n) / SR
    freq = hz * np.exp(-t * 1.6) + hz * 0.45
    phase = 2 * math.pi * np.cumsum(freq) / SR
    body = np.sin(phase) * exp_env(n, dur * 0.42)
    body += 0.35 * np.sin(phase * 0.5) * exp_env(n, dur * 0.55)
    roar = butter_filter(noise(n, seed), 700, "low") * exp_env(n, dur * 0.28)
    crack = butter_filter(noise(n, seed + 2), 2500, "high") * exp_env(n, 0.03) * 0.25
    y = soft_clip(body * 0.9 + roar * 0.55 + crack)
    y = butter_filter(y, 28, "high")
    y = butter_filter(y, 4500, "low")
    return fade_edges(normalize_peak(y, peak), ms=6)


def render_sfx() -> dict[str, np.ndarray]:
    cues = {
        "jump1": cue_jump(11, 280, 520),
        "jump2": cue_jump(12, 320, 600),
        "jump3": cue_jump(13, 360, 680),
        "tumble": cue_impact(21, 0.28, 130, 1200, 0.8),
        "wall": cue_impact(22, 0.12, 100, 800, 0.78),
        "glass1": cue_glass(31),
        "glass2": cue_glass(37),
        "obstacle1": cue_impact(41, 0.18, 180, 2200, 0.74),
        "obstacle2": cue_impact(42, 0.17, 210, 2400, 0.72),
        "obstacle3": cue_impact(43, 0.19, 160, 2000, 0.74),
        "flap1": cue_flap(51),
        "flap2": cue_flap(52),
        "flap3": cue_flap(53),
        "bomb_pre": cue_whoosh(0.46, 61, True, 0.7),
        "bomb_launch": cue_whoosh(0.38, 62, True, 0.76),
        "bomb_explode": cue_rumble(0.48, 63, 72, 0.86),
        "bomb_hit": cue_impact(64, 0.22, 85, 1100, 0.82),
        "crumble": cue_rumble(0.36, 71, 95, 0.78),
        "giant_leg": cue_rumble(0.32, 81, 55, 0.84),
        "giant_leg_release": cue_rumble(0.5, 82, 46, 0.84),
        "flyby": cue_whoosh(0.34, 91, False, 0.7),
    }
    for i, name in enumerate(["foot1", "foot2", "foot3", "foot4"], start=1):
        cues[name] = cue_foot(100 + i, metal=False)
    for i, name in enumerate(["footc1", "footc2", "footc3", "footc4"], start=1):
        cues[name] = cue_foot(200 + i, metal=True)
    return cues


# ---------------------------------------------------------------------------
# Music
# ---------------------------------------------------------------------------

def kick_voice() -> np.ndarray:
    n = int(SR * 0.28)
    t = np.arange(n) / SR
    freq = 128 * np.exp(-t * 22) + 46
    phase = 2 * math.pi * np.cumsum(freq) / SR
    body = np.sin(phase) * np.exp(-t * 9)
    click = butter_filter(noise(n, 7), 2500, "high") * np.exp(-t * 80) * 0.18
    return soft_clip(body + click, 1.4)


def snare_voice(seed: int) -> np.ndarray:
    n = int(SR * 0.2)
    tone = additive(186, n, [1.0, 0.3]) * exp_env(n, 0.05) * 0.45
    snap = butter_filter(noise(n, seed), 1800, "high")
    snap = butter_filter(snap, 6500, "low") * exp_env(n, 0.06)
    return soft_clip(tone + snap * 0.7)


def hat_voice(seed: int, open_: bool) -> np.ndarray:
    n = int(SR * (0.16 if open_ else 0.06))
    y = butter_filter(noise(n, seed), 7000, "high")
    y *= exp_env(n, 0.07 if open_ else 0.018)
    return y * (0.28 if open_ else 0.2)


def bass_note(freq: float, n: int, bright: float) -> np.ndarray:
    raw = additive(freq, n, saw_amps(14, 1.05))
    raw += 0.35 * additive(freq * 0.5, n, [1.0])
    cutoff = 180 + 520 * bright
    y = butter_filter(raw, cutoff, "low")
    y *= env_adsr(n, 0.006, 0.08, 0.55, min(0.12, n / SR * 0.4))
    return soft_clip(y, 1.15) * 0.55


def pad_chord(freqs: list[float], n: int, bright: float) -> np.ndarray:
    y = np.zeros(n)
    for i, freq in enumerate(freqs):
        detune = 1.0 + (i - 1) * 0.003
        y += additive(freq * detune, n, saw_amps(8, 1.3), phase=i * 0.7)
    y = butter_filter(y, 700 + 900 * bright, "low")
    y *= env_adsr(n, 0.08, 0.2, 0.7, min(0.35, n / SR * 0.45))
    return y * 0.16


def lead_note(freq: float, n: int, bright: float) -> np.ndarray:
    vibrato = 1.0 + 0.006 * np.sin(2 * math.pi * 5.2 * np.arange(n) / SR)
    # Constant-frequency triangle is close enough; vibrato is applied as a slow amp-free pitch wobble via phase.
    t = np.arange(n) / SR
    phase = 2 * math.pi * freq * np.cumsum(vibrato) / SR
    y = np.zeros(n)
    for k, amp in enumerate(tri_amps(8), start=1):
        if amp and k * freq < SR * 0.46:
            y += amp * np.sin(k * phase)
    y = butter_filter(y, 1400 + 1600 * bright, "low")
    y *= env_adsr(n, 0.01, 0.09, 0.45, min(0.16, n / SR * 0.45))
    return y * 0.28


def stab_chord(freqs: list[float], n: int) -> np.ndarray:
    y = np.zeros(n)
    for freq in freqs:
        y += additive(freq, n, square_amps(7))
    y = butter_filter(y, 1600, "low")
    y *= env_adsr(n, 0.004, 0.05, 0.15, min(0.1, n / SR * 0.5))
    return soft_clip(y) * 0.12


def scale_note(root: int, scale: list[int], degree: int) -> int:
    octave, idx = divmod(degree, len(scale))
    return root + scale[idx] + 12 * octave


def render_loop(bpm: float, bars: int, spec: dict, seed: int, title: bool) -> np.ndarray:
    spb = samples_per_beat(bpm)
    beats = bars * 4
    frames = spb * beats
    mix = np.zeros((frames, 2))
    rng = np.random.default_rng(seed)
    scale = spec["scale"]
    root = spec["root"]
    prog = spec["prog"]
    bright = spec["bright"] * (0.75 if title else 1.0)

    kick = kick_voice()
    snare = snare_voice(seed + 3)

    for beat in range(beats):
        start = beat * spb
        bar = beat // 4
        step = beat % 4
        section = bar // 8  # 0..3 on a 32-bar gameplay loop; title stays in 0
        chord_degree = prog[bar % len(prog)]
        bass_midi = scale_note(root, scale, chord_degree) - 12

        # Drums. Title keeps a soft pulse; gameplay adds hats and fills.
        if (not title) or step in (0, 2):
            place(mix, start, pan(kick * (0.72 if title else 0.95), 0.0))
        if step in (1, 3) and not title:
            place(mix, start, pan(snare * 0.62, 0.08))
        elif step == 2 and title:
            place(mix, start, pan(snare * 0.22, 0.05))

        hat = hat_voice(seed + 20 + beat, open_=False)
        place(mix, start, pan(hat * (0.45 if title else 0.8), -0.35))
        if not title:
            place(mix, start + spb // 2, pan(hat_voice(seed + 80 + beat, open_=(step == 3)) * 0.7, 0.4))
        if (not title) and bar % 8 == 7 and step == 3:
            place(mix, start + spb // 4, pan(snare * 0.28, -0.1))
            place(mix, start + (3 * spb) // 4, pan(snare * 0.34, 0.15))

        bass_len = int(spb * (0.9 if not title else 1.4))
        bass = bass_note(midi_hz(bass_midi + (7 if step == 2 and not title else 0)), bass_len, bright)
        place(mix, start, pan(bass, -0.05))

        chord_freqs = [midi_hz(scale_note(root + 12, scale, chord_degree + iv)) for iv in (0, 2, 4)]
        if step == 0:
            pad_len = spb * (4 if title else 2)
            pad = pad_chord(chord_freqs, pad_len, bright)
            place(mix, start, pan(pad, -0.45))
            place(mix, start + 30, pan(pad * 0.9, 0.45))
            if not title and section != 1:
                stab = stab_chord(chord_freqs, int(spb * 0.55))
                place(mix, start, pan(stab, 0.15))

        # Lead phrase: gameplay answers every other bar; title sings once a bar.
        sing = (title and step == 0) or (not title and section != 1 and step == 0 and bar % 2 == 0)
        if sing:
            degree = chord_degree + int(rng.integers(2, 6))
            note = scale_note(root + 24, scale, degree)
            lead_len = int(spb * (1.6 if title else 0.9))
            lead = lead_note(midi_hz(note), lead_len, bright)
            place(mix, start + (spb // 2 if not title else 0), pan(lead, 0.25))

    # Sidechain: duck the sustained parts a little after each kick, using the kick grid.
    duck = np.ones(frames)
    for beat in range(beats):
        if title and beat % 2 == 1:
            continue
        a = beat * spb
        span = min(int(0.12 * SR), frames)
        curve = np.linspace(0.62, 1.0, span)
        idx = (a + np.arange(span)) % frames
        duck[idx] = np.minimum(duck[idx], curve)
    mix *= duck[:, None]

    # Tempo-synced delay, wrapped so the loop stays seamless.
    delay = np.zeros_like(mix)
    offset = spb * 3 // 4
    delay[:, 0] = np.roll(mix[:, 1], offset) * 0.18
    delay[:, 1] = np.roll(mix[:, 0], offset) * 0.18
    mix = mix + delay

    wet = wrap_convolve(mix, room_ir(0.42, seed + 5, 0.16))
    mix = mix * 0.86 + wet * 0.22

    mix = butter_filter(mix, 35, "high")
    mix = butter_filter(mix, 12000, "low")
    mix = soft_clip(mix, 1.05)

    # Loudness: aim near -16 LUFS-ish by RMS, then keep peaks under -1 dBFS.
    rms = float(np.sqrt(np.mean(mix ** 2)))
    if rms > 1e-6:
        mix *= 0.14 / rms
    peak = float(np.max(np.abs(mix)))
    if peak > 0.89:
        mix *= 0.89 / peak
    return mix


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", required=True)
    args = parser.parse_args()
    out = Path(args.out)
    sound = out / "sound"
    music = out / "music"

    for name, samples in render_sfx().items():
        write_wav(sound / f"{name}.wav", samples, 1)

    # Shipped music is the three public-domain theme loops already in Assets/music.
    # This script only regenerates the short cues, so a rerun cannot replace those loops.
    print(f"wrote {len(list(sound.glob('*.wav')))} cues to {sound}")


if __name__ == "__main__":
    main()
