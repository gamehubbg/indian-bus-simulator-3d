#!/usr/bin/env python3
"""
Procedural sound synthesizer for Indian Bus Simulator (Godot 4).
Generates 16-bit PCM mono WAV files at 22050 Hz into ../assets/sounds/.

Stdlib only. Deterministic (random.seed(42)).
"""

from __future__ import annotations

import math
import os
import random
import struct
import wave
from array import array

# ---------------------------------------------------------------------------
# Config
# ---------------------------------------------------------------------------
SAMPLE_RATE = 22050
BIT_DEPTH = 16
MAX_AMP = 32767
TARGET_PEAK = 0.82  # ~ -1.7 dBFS
SEED = 42

# Resolve output dir relative to this script: <repo>/tools/../assets/sounds
SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
REPO_ROOT = os.path.abspath(os.path.join(SCRIPT_DIR, ".."))
OUT_DIR = os.path.join(REPO_ROOT, "assets", "sounds")


# ---------------------------------------------------------------------------
# Utilities
# ---------------------------------------------------------------------------
def clamp(x: float, lo: float = -1.0, hi: float = 1.0) -> float:
    if x < lo:
        return lo
    if x > hi:
        return hi
    return x


def soft_limit(x: float, drive: float = 1.2) -> float:
    """Soft limiter using tanh to avoid hard clipping."""
    return math.tanh(x * drive) / math.tanh(drive)


def normalize(samples: list[float], target: float = TARGET_PEAK) -> list[float]:
    peak = 0.0
    for s in samples:
        a = abs(s)
        if a > peak:
            peak = a
    if peak < 1e-9:
        return samples[:]
    scale = target / peak
    out = []
    for s in samples:
        v = s * scale
        if abs(v) > 0.98:
            v = math.copysign(soft_limit(abs(v), 1.5) * 0.98, v)
        out.append(clamp(v, -1.0, 1.0))
    return out


def apply_fade(samples: list[float], fade_in_s: float = 0.01, fade_out_s: float = 0.01) -> list[float]:
    n = len(samples)
    fi = min(int(fade_in_s * SAMPLE_RATE), n // 2)
    fo = min(int(fade_out_s * SAMPLE_RATE), n // 2)
    out = samples[:]
    for i in range(fi):
        t = i / max(1, fi)
        t = t * t * (3 - 2 * t)
        out[i] *= t
    for i in range(fo):
        t = i / max(1, fo)
        t = t * t * (3 - 2 * t)
        idx = n - 1 - i
        out[idx] *= t
    return out


def make_loop_seamless(samples: list[float], crossfade_s: float = 0.35) -> list[float]:
    """Make a loop seamless by crossfading the end into the beginning."""
    n = len(samples)
    cf = int(crossfade_s * SAMPLE_RATE)
    cf = max(10, min(cf, n // 3))
    out = samples[:]
    head = samples[:cf]
    tail = samples[n - cf:]
    for i in range(cf):
        t = i / float(cf)
        a = math.cos(t * math.pi * 0.5)  # tail weight
        b = math.sin(t * math.pi * 0.5)  # head weight
        out[i] = tail[i] * a + head[i] * b
    for i in range(cf):
        t = i / float(cf)
        a = math.cos(t * math.pi * 0.5)
        b = math.sin(t * math.pi * 0.5)
        idx = n - cf + i
        out[idx] = samples[idx] * a + samples[i] * b
    micro = min(64, n // 10)
    if micro > 1:
        s0 = out[0]
        for i in range(micro):
            t = i / float(micro - 1)
            idx = n - micro + i
            out[idx] = out[idx] * (1 - t) + s0 * t
    return out


def write_wav(path: str, samples: list[float]) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    data = array('h')
    for s in samples:
        v = int(round(clamp(s, -1.0, 1.0) * MAX_AMP))
        if v > MAX_AMP:
            v = MAX_AMP
        if v < -MAX_AMP - 1:
            v = -MAX_AMP - 1
        data.append(v)
    with wave.open(path, 'wb') as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SAMPLE_RATE)
        wf.writeframes(data.tobytes())


def silence(length_s: float) -> list[float]:
    return [0.0] * max(1, int(length_s * SAMPLE_RATE))


def mix_into(dst: list[float], src: list[float], offset: int = 0, gain: float = 1.0) -> None:
    n = len(dst)
    for i, v in enumerate(src):
        j = i + offset
        if j < 0:
            continue
        if j >= n:
            break
        dst[j] += v * gain


def sine(phase: float) -> float:
    return math.sin(2.0 * math.pi * phase)


def saw(phase: float) -> float:
    p = phase % 1.0
    return 2.0 * p - 1.0


def triangle(phase: float) -> float:
    p = phase % 1.0
    return 4.0 * abs(p - 0.5) - 1.0


def noise_white(rng: random.Random) -> float:
    return rng.uniform(-1.0, 1.0)


def lowpass(samples: list[float], cutoff_hz: float) -> list[float]:
    if cutoff_hz <= 0:
        return samples[:]
    rc = 1.0 / (2.0 * math.pi * cutoff_hz)
    dt = 1.0 / SAMPLE_RATE
    alpha = dt / (rc + dt)
    out = [0.0] * len(samples)
    y = 0.0
    for i, x in enumerate(samples):
        y = y + alpha * (x - y)
        out[i] = y
    return out


def highpass(samples: list[float], cutoff_hz: float) -> list[float]:
    lp = lowpass(samples, cutoff_hz)
    return [x - y for x, y in zip(samples, lp)]


def bandpass(samples: list[float], lo_hz: float, hi_hz: float) -> list[float]:
    return highpass(lowpass(samples, hi_hz), lo_hz)


def comb_delay(samples: list[float], delay_s: float, feedback: float, mix: float = 0.35) -> list[float]:
    n = len(samples)
    d = max(1, int(delay_s * SAMPLE_RATE))
    buf = [0.0] * n
    delay_line = [0.0] * d
    idx = 0
    for i in range(n):
        delayed = delay_line[idx]
        inp = samples[i] + delayed * feedback
        delay_line[idx] = inp
        buf[i] = samples[i] * (1.0 - mix) + delayed * mix
        idx = (idx + 1) % d
    return buf


def simple_reverb(samples: list[float], room: float = 1.0) -> list[float]:
    out = samples[:]
    n = len(out)
    acc = out[:]
    delays = [(0.031 * room, 0.38, 0.18), (0.047 * room, 0.32, 0.14),
              (0.067 * room, 0.28, 0.12), (0.089 * room, 0.22, 0.10)]
    for d, fb, mx in delays:
        wet = comb_delay(samples, d, fb, mx)
        for i in range(n):
            acc[i] += (wet[i] - samples[i] * (1.0 - mx)) * 0.6
    m = max(1e-9, max(abs(x) for x in acc))
    m0 = max(1e-9, max(abs(x) for x in samples))
    scale = m0 / m
    return [x * scale for x in acc]


def adsr(n: int, a_s: float, d_s: float, s_level: float, r_s: float) -> list[float]:
    a = max(1, int(a_s * SAMPLE_RATE))
    d = max(1, int(d_s * SAMPLE_RATE))
    r = max(1, int(r_s * SAMPLE_RATE))
    out = [0.0] * n
    for i in range(n):
        if i < a:
            out[i] = i / a
        elif i < a + d:
            t = (i - a) / d
            out[i] = 1.0 + (s_level - 1.0) * t
        elif i < n - r:
            out[i] = s_level
        else:
            t = (i - (n - r)) / max(1, r)
            out[i] = s_level * (1.0 - t)
    return out


def synth_tone(freq: float, duration_s: float, harmonics: list[tuple[float, float]],
               vibrato_hz: float = 0.0, vibrato_depth: float = 0.0,
               amp_env: list[float] | None = None) -> list[float]:
    n = int(duration_s * SAMPLE_RATE)
    out = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        vib = 1.0 + (vibrato_depth * math.sin(2 * math.pi * vibrato_hz * t)) if vibrato_hz > 0 else 1.0
        f = freq * vib
        s = 0.0
        for mult, amp in harmonics:
            s += amp * math.sin(2 * math.pi * f * mult * t)
        out[i] = s
    if amp_env is not None:
        for i in range(min(n, len(amp_env))):
            out[i] *= amp_env[i]
    return out

# ---------------------------------------------------------------------------
# Engine synthesis (shared timbre for crossfade consistency)
# ---------------------------------------------------------------------------

def synth_engine_loop(duration_s: float, rpm: float, brightness: float, turbo_hz: float,
                      turbo_amt: float, load: float, seed_offset: int = 0) -> list[float]:
    """Synthesize a diesel engine loop."""
    rng = random.Random(SEED + seed_offset + int(rpm))
    n = int(duration_s * SAMPLE_RATE)
    out = [0.0] * n

    firing_hz = (rpm / 60.0) * 2.0
    base_freq = firing_hz

    harm_count = 18
    phases = [rng.random() for _ in range(harm_count + 2)]

    knock_len = int(0.018 * SAMPLE_RATE)
    knock_base = []
    for i in range(knock_len):
        tt = i / max(1, knock_len - 1)
        env = math.exp(-tt * 18.0)
        knock_base.append(noise_white(rng) * env)

    fire_phase = 0.0
    prev_fire_phase = 0.0
    cyl_jitter = [(rng.random() - 0.5) * 0.03 for _ in range(12)]

    rng2 = random.Random(SEED + 5000 + seed_offset)
    clatter = [noise_white(rng2) for _ in range(n)]
    clatter = bandpass(clatter, 400.0, 3200.0)
    rng3 = random.Random(SEED + 7000 + seed_offset)
    rumble = [noise_white(rng3) for _ in range(n)]
    rumble = lowpass(rumble, 220.0)

    for i in range(n):
        t = i / SAMPLE_RATE
        prev_fire_phase = fire_phase
        fire_phase = (fire_phase + firing_hz / SAMPLE_RATE) % 1.0

        p = fire_phase
        pulse = math.exp(-p * (10.0 + brightness * 6.0))
        p2 = (fire_phase + 0.5) % 1.0
        pulse2 = math.exp(-p2 * (14.0 + brightness * 4.0)) * 0.35
        pulse_env = 0.55 + 0.45 * (pulse + pulse2)
        pulse_env = min(1.5, pulse_env)

        s = 0.0
        for k in range(1, harm_count + 1):
            roll = 1.0 / (k ** (1.35 - 0.35 * brightness))
            if k in (2, 3, 4, 6):
                roll *= 1.25
            if k > 10:
                roll *= (0.6 + 0.4 * brightness)
            ph = (t * base_freq * k + phases[k % len(phases)]) % 1.0
            val = 0.75 * math.sin(2 * math.pi * ph) + 0.25 * saw(ph)
            s += val * roll

        sub = math.sin(2 * math.pi * (base_freq * 0.5) * t + phases[0]) * 0.25
        body = math.sin(2 * math.pi * (base_freq * 2.0) * t + phases[1]) * 0.15 * (0.7 + 0.3 * brightness)
        tone = (s * 0.12 + sub + body) * pulse_env

        turbo = math.sin(2 * math.pi * turbo_hz * t) * turbo_amt
        turbo += math.sin(2 * math.pi * turbo_hz * 2.01 * t) * turbo_amt * 0.25
        turbo *= (0.85 + 0.15 * math.sin(2 * math.pi * 3.7 * t))

        c = clatter[i] * (0.03 + 0.05 * load) * (0.6 + 0.4 * pulse)
        r = rumble[i] * (0.12 + 0.06 * load)
        sample = tone * (0.55 + 0.25 * load) + turbo + c + r
        out[i] = sample

    fire_interval = SAMPLE_RATE / firing_hz
    pos = 0.0
    cyl = 0
    while pos < n - knock_len - 2:
        jitter = cyl_jitter[cyl % len(cyl_jitter)] * fire_interval
        idx_j = int(pos + jitter)
        if idx_j < 0:
            idx_j = 0
        if idx_j >= n - knock_len:
            break
        amp = 0.10 + 0.04 * load + 0.02 * (cyl % 2)
        for k in range(knock_len):
            j = idx_j + k
            if j >= n:
                break
            t2 = k / max(1, knock_len - 1)
            env = math.exp(-t2 * (16.0 - 3.0 * brightness))
            out[j] += knock_base[k] * amp * env
        pos += fire_interval
        cyl += 1

    cutoff = 1800.0 + 3200.0 * brightness
    out = lowpass(out, cutoff)
    rng4 = random.Random(SEED + 9000 + seed_offset)
    hiss = [noise_white(rng4) for _ in range(n)]
    hiss = bandpass(hiss, 1800.0, 6000.0)
    for i in range(n):
        out[i] += hiss[i] * (0.008 + 0.012 * brightness)

    out = normalize(out, TARGET_PEAK)
    out = make_loop_seamless(out, crossfade_s=0.35)
    out = normalize(out, TARGET_PEAK)
    return out

# ---------------------------------------------------------------------------
# Sound generators
# ---------------------------------------------------------------------------

def gen_engine_idle():
    # 780 RPM, 4/6 cyl diesel idle feel
    return synth_engine_loop(3.0, rpm=780, brightness=0.25, turbo_hz=2200.0, turbo_amt=0.005, load=0.15, seed_offset=10)


def gen_engine_low():
    return synth_engine_loop(3.0, rpm=1300, brightness=0.38, turbo_hz=900.0, turbo_amt=0.012, load=0.35, seed_offset=20)


def gen_engine_mid():
    return synth_engine_loop(3.0, rpm=1900, brightness=0.58, turbo_hz=1400.0, turbo_amt=0.016, load=0.55, seed_offset=30)


def gen_engine_high():
    return synth_engine_loop(3.0, rpm=2450, brightness=0.82, turbo_hz=2100.0, turbo_amt=0.022, load=0.75, seed_offset=40)


def gen_horn():
    n = int(1.5 * SAMPLE_RATE)
    rng = random.Random(SEED + 101)
    out = [0.0] * n
    # Dual tone Indian air horn
    f1, f2 = 349.23, 440.0  # F4 + A4 (strong)
    for i in range(n):
        t = i / SAMPLE_RATE
        vibr = 1.0 + 0.004 * math.sin(2 * math.pi * 5.2 * t)
        vibr2 = 1.0 + 0.0035 * math.sin(2 * math.pi * 5.2 * t + 0.4)
        s = 0.0
        # brassy harmonics (saw-ish via sine stack)
        for k, amp in [(1, 1.0), (2, 0.55), (3, 0.35), (4, 0.22), (5, 0.14), (6, 0.09), (7, 0.06)]:
            s += amp * math.sin(2 * math.pi * f1 * k * vibr * t)
            s += amp * 0.9 * math.sin(2 * math.pi * f2 * k * vibr2 * t)
        # breathy air noise attack
        noise_amt = 0.02 + 0.04 * math.exp(-t * 6.0)
        s += noise_white(rng) * noise_amt
        out[i] = s * 0.12
    # Envelope
    env = adsr(n, 0.06, 0.08, 0.9, 0.18)
    for i in range(n):
        out[i] *= env[i]
    out = lowpass(out, 5000.0)
    out = normalize(out, TARGET_PEAK)
    out = apply_fade(out, 0.01, 0.08)
    return out


def gen_air_brake():
    n = int(1.3 * SAMPLE_RATE)
    rng = random.Random(SEED + 102)
    noise = [noise_white(rng) for _ in range(n)]
    # Sharp burst then hiss decay
    out = [0.0] * n
    # high-passed air release
    hiss = highpass(noise, 1200.0)
    hiss = lowpass(hiss, 9000.0)
    for i in range(n):
        t = i / SAMPLE_RATE
        # initial burst + exponential decay body
        env = 0.0
        if t < 0.03:
            env = t / 0.03
        else:
            env = math.exp(-(t - 0.03) * 4.2)
        # add a bit of mid pressure noise
        out[i] = hiss[i] * env
    # add a low thump at start (valve pop)
    for i in range(min(n, int(0.06 * SAMPLE_RATE))):
        t = i / SAMPLE_RATE
        out[i] += math.sin(2 * math.pi * 90 * t) * math.exp(-t * 60) * 0.25
    out = normalize(out, TARGET_PEAK)
    out = apply_fade(out, 0.002, 0.05)
    return out


def gen_gear_shift():
    n = int(0.45 * SAMPLE_RATE)
    rng = random.Random(SEED + 103)
    out = [0.0] * n
    # metallic clunk
    for i in range(n):
        t = i / SAMPLE_RATE
        clunk = math.sin(2 * math.pi * 140 * t) * math.exp(-t * 28) * 0.7
        clunk += math.sin(2 * math.pi * 320 * t) * math.exp(-t * 35) * 0.35
        clunk += math.sin(2 * math.pi * 860 * t) * math.exp(-t * 50) * 0.18
        out[i] = clunk
    # synchro clatter
    clat = [noise_white(rng) for _ in range(n)]
    clat = bandpass(clat, 800.0, 5000.0)
    for i in range(n):
        t = i / SAMPLE_RATE
        env = math.exp(-max(0, t - 0.02) * 18) * (1.0 if t > 0.02 else t / 0.02)
        out[i] += clat[i] * env * 0.25
    # air shift hiss
    rng2 = random.Random(SEED + 104)
    hiss = [noise_white(rng2) for _ in range(n)]
    hiss = highpass(hiss, 2500.0)
    for i in range(n):
        t = i / SAMPLE_RATE
        env = math.exp(-max(0, t - 0.05) * 12) * 0.12
        out[i] += hiss[i] * env
    out = normalize(out, TARGET_PEAK)
    out = apply_fade(out, 0.002, 0.03)
    return out


def gen_indicator_tick():
    n = int(0.12 * SAMPLE_RATE)
    rng = random.Random(SEED + 105)
    out = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        # resonant tock
        s = math.sin(2 * math.pi * 900 * t) * math.exp(-t * 55) * 0.7
        s += math.sin(2 * math.pi * 1800 * t) * math.exp(-t * 80) * 0.25
        s += math.sin(2 * math.pi * 350 * t) * math.exp(-t * 40) * 0.2
        # click transient
        if t < 0.005:
            s += (1.0 - t / 0.005) * 0.4
        out[i] = s
    # tiny noise click
    n2 = [noise_white(rng) for _ in range(n)]
    n2 = highpass(n2, 2000.0)
    for i in range(n):
        t = i / SAMPLE_RATE
        out[i] += n2[i] * math.exp(-t * 90) * 0.12
    out = normalize(out, TARGET_PEAK)
    out = apply_fade(out, 0.001, 0.015)
    return out

def gen_door_open():
    n = int(1.8 * SAMPLE_RATE)
    rng = random.Random(SEED + 106)
    out = [0.0] * n
    # pneumatic hiss at start
    hiss = [noise_white(rng) for _ in range(n)]
    hiss = highpass(hiss, 1800.0)
    for i in range(n):
        t = i / SAMPLE_RATE
        env = math.exp(-t * 3.5) * 0.35
        out[i] += hiss[i] * env
    # hydraulic whir (modulated mid tone)
    for i in range(n):
        t = i / SAMPLE_RATE
        whir_env = 0.0
        if 0.1 < t < 1.4:
            tt = (t - 0.1) / 1.3
            whir_env = math.sin(tt * math.pi) ** 0.7
        mod = 1.0 + 0.08 * math.sin(2 * math.pi * 18 * t) + 0.04 * math.sin(2 * math.pi * 7.3 * t)
        s = math.sin(2 * math.pi * 180 * mod * t) * 0.12
        s += math.sin(2 * math.pi * 360 * mod * t) * 0.05
        s += math.sin(2 * math.pi * 90 * t) * 0.04
        out[i] += s * whir_env
    # soft latch bump near end
    bump_t = 1.55
    for i in range(n):
        t = i / SAMPLE_RATE
        dt = t - bump_t
        if 0 <= dt < 0.1:
            out[i] += math.sin(2 * math.pi * 120 * dt) * math.exp(-dt * 45) * 0.25
            out[i] += math.sin(2 * math.pi * 420 * dt) * math.exp(-dt * 60) * 0.08
    out = normalize(out, TARGET_PEAK)
    out = apply_fade(out, 0.005, 0.06)
    return out


def gen_door_close():
    n = int(1.8 * SAMPLE_RATE)
    rng = random.Random(SEED + 107)
    out = [0.0] * n
    # hydraulic whir first
    for i in range(n):
        t = i / SAMPLE_RATE
        whir_env = 0.0
        if 0.05 < t < 1.0:
            tt = (t - 0.05) / 0.95
            whir_env = math.sin(tt * math.pi) ** 0.8
        mod = 1.0 + 0.07 * math.sin(2 * math.pi * 16 * t)
        s = math.sin(2 * math.pi * 170 * mod * t) * 0.10
        s += math.sin(2 * math.pi * 340 * mod * t) * 0.04
        out[i] += s * whir_env
    # solid thud/latch
    thud_t = 1.05
    for i in range(n):
        t = i / SAMPLE_RATE
        dt = t - thud_t
        if 0 <= dt < 0.25:
            out[i] += math.sin(2 * math.pi * 80 * dt) * math.exp(-dt * 22) * 0.6
            out[i] += math.sin(2 * math.pi * 220 * dt) * math.exp(-dt * 35) * 0.2
            out[i] += math.sin(2 * math.pi * 560 * dt) * math.exp(-dt * 50) * 0.08
    # latch click
    click_t = 1.12
    for i in range(n):
        t = i / SAMPLE_RATE
        dt = t - click_t
        if 0 <= dt < 0.03:
            out[i] += (1.0 - dt / 0.03) * 0.15 * math.sin(2 * math.pi * 1600 * dt)
    # air seal hiss
    hiss = [noise_white(rng) for _ in range(n)]
    hiss = highpass(hiss, 2500.0)
    for i in range(n):
        t = i / SAMPLE_RATE
        dt = t - 1.1
        if dt > 0:
            out[i] += hiss[i] * math.exp(-dt * 8.0) * 0.08
    out = normalize(out, TARGET_PEAK)
    out = apply_fade(out, 0.005, 0.06)
    return out


def gen_ticket_punch():
    n = int(0.35 * SAMPLE_RATE)
    rng = random.Random(SEED + 108)
    out = [0.0] * n
    # mechanical punch "ka-ching"
    for i in range(n):
        t = i / SAMPLE_RATE
        # punch impact
        s = math.sin(2 * math.pi * 220 * t) * math.exp(-t * 35) * 0.4
        s += math.sin(2 * math.pi * 760 * t) * math.exp(-t * 45) * 0.25
        # metallic ring
        s += math.sin(2 * math.pi * 2400 * t) * math.exp(-t * 28) * 0.12
        s += math.sin(2 * math.pi * 3800 * t) * math.exp(-t * 40) * 0.06
        out[i] = s
    # paper snip/click transient
    for i in range(min(n, int(0.02 * SAMPLE_RATE))):
        t = i / SAMPLE_RATE
        out[i] += (1.0 - t / 0.02) * 0.35
    # noisy mechanism
    noise = [noise_white(rng) for _ in range(n)]
    noise = bandpass(noise, 1500.0, 7000.0)
    for i in range(n):
        t = i / SAMPLE_RATE
        out[i] += noise[i] * math.exp(-t * 40) * 0.12
    out = normalize(out, TARGET_PEAK)
    out = apply_fade(out, 0.001, 0.03)
    return out


def gen_cash():
    n = int(0.7 * SAMPLE_RATE)
    rng = random.Random(SEED + 109)
    out = [0.0] * n
    # bright coin jingle arpeggio
    notes = [1046.5, 1318.5, 1568.0, 2093.0]  # C6 E6 G6 C7
    for ni, freq in enumerate(notes):
        start = int((0.02 + ni * 0.06) * SAMPLE_RATE)
        dur = int(0.25 * SAMPLE_RATE)
        for i in range(dur):
            j = start + i
            if j >= n:
                break
            t = i / SAMPLE_RATE
            env = math.exp(-t * 10.0)
            s = math.sin(2 * math.pi * freq * t) * 0.7
            s += math.sin(2 * math.pi * freq * 2.0 * t) * 0.2
            s += math.sin(2 * math.pi * freq * 3.0 * t) * 0.08
            out[j] += s * env * 0.12
    # coin jingle noise (tiny metallic ticks)
    for k in range(18):
        pos = int((0.03 + k * 0.028 + (rng.random() - 0.5) * 0.008) * SAMPLE_RATE)
        freq = 2500 + rng.random() * 3500
        dur = int(0.04 * SAMPLE_RATE)
        for i in range(dur):
            j = pos + i
            if j < 0 or j >= n:
                continue
            t = i / SAMPLE_RATE
            out[j] += math.sin(2 * math.pi * freq * t) * math.exp(-t * 80) * 0.03
    # note rustle
    rustle = [noise_white(rng) for _ in range(n)]
    rustle = bandpass(rustle, 2000.0, 8000.0)
    for i in range(n):
        t = i / SAMPLE_RATE
        env = 0.06 * math.exp(-t * 5.0) * (0.6 + 0.4 * math.sin(2 * math.pi * 25 * t))
        out[i] += rustle[i] * env
    out = normalize(out, TARGET_PEAK)
    out = apply_fade(out, 0.002, 0.06)
    return out


def gen_collision():
    n = int(1.4 * SAMPLE_RATE)
    rng = random.Random(SEED + 110)
    out = [0.0] * n
    # low boom
    for i in range(n):
        t = i / SAMPLE_RATE
        boom = math.sin(2 * math.pi * 60 * t) * math.exp(-t * 8.0) * 0.9
        boom += math.sin(2 * math.pi * 38 * t) * math.exp(-t * 6.0) * 0.5
        out[i] += boom
    # metallic resonance clangs (inharmonic)
    for freq, amp, dec in [(310, 0.28, 10), (470, 0.22, 12), (830, 0.16, 14), (1210, 0.12, 16), (1740, 0.07, 18)]:
        for i in range(n):
            t = i / SAMPLE_RATE
            out[i] += math.sin(2 * math.pi * freq * t) * math.exp(-t * dec) * amp
    # crumple noise burst
    noise = [noise_white(rng) for _ in range(n)]
    noise = bandpass(noise, 200.0, 5000.0)
    for i in range(n):
        t = i / SAMPLE_RATE
        env = math.exp(-t * 9.0) * (1.0 if t < 0.2 else 0.7)
        out[i] += noise[i] * env * 0.35
    # secondary debris ticks
    for k in range(8):
        pos = int((0.05 + k * 0.07 + rng.random() * 0.03) * SAMPLE_RATE)
        dur = int(0.04 * SAMPLE_RATE)
        f = 600 + rng.random() * 1200
        for i in range(dur):
            j = pos + i
            if j >= n:
                break
            t = i / SAMPLE_RATE
            out[j] += math.sin(2 * math.pi * f * t) * math.exp(-t * 60) * 0.06
    out = normalize(out, TARGET_PEAK)
    out = apply_fade(out, 0.001, 0.08)
    return out

def gen_thunder():
    n = int(4.5 * SAMPLE_RATE)
    rng = random.Random(SEED + 111)
    # base rumble noise
    noise = [noise_white(rng) for _ in range(n)]
    rumble = lowpass(noise, 220.0)
    # add some mid crackle
    rng2 = random.Random(SEED + 112)
    crack = [noise_white(rng2) for _ in range(n)]
    crack = bandpass(crack, 300.0, 2500.0)
    out = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        # initial crack
        crack_env = math.exp(-t * 8.0) * 0.9
        # rolling swell peaks
        swell = 0.35 + 0.25 * math.sin(2 * math.pi * 0.7 * t) + 0.20 * math.sin(2 * math.pi * 1.9 * t + 0.4)
        swell += 0.15 * math.sin(2 * math.pi * 0.23 * t + 1.0)
        swell = max(0.05, swell)
        # overall long tail
        tail = math.exp(-t * 0.45)
        body = rumble[i] * (0.55 * swell * tail + 0.15 * tail)
        body += crack[i] * (crack_env + 0.05 * tail * swell)
        # sub thump
        body += math.sin(2 * math.pi * 45 * t) * math.exp(-t * 2.5) * 0.15
        out[i] = body
    # a couple of after-rumble bursts
    for burst_t, amp in [(1.2, 0.25), (2.4, 0.15), (3.1, 0.10)]:
        for i in range(n):
            t = i / SAMPLE_RATE
            dt = t - burst_t
            if 0 <= dt < 1.5:
                out[i] += noise_white(random.Random(SEED + 200 + int(dt * 1000) + i)) * 0.0  # no-op placeholder
    # add extra low rumbles deterministically
    rng3 = random.Random(SEED + 113)
    extra = [noise_white(rng3) for _ in range(n)]
    extra = lowpass(extra, 120.0)
    for i in range(n):
        t = i / SAMPLE_RATE
        e = 0.0
        for bt, a in [(1.2, 0.25), (2.4, 0.18), (3.2, 0.12)]:
            dt = t - bt
            if dt > 0:
                e += a * math.exp(-dt * 2.0)
        out[i] += extra[i] * e
    out = normalize(out, TARGET_PEAK)
    out = apply_fade(out, 0.01, 0.25)
    return out


def gen_rain_loop():
    n = int(5.0 * SAMPLE_RATE)
    rng = random.Random(SEED + 120)
    # dense broadband hiss base
    base = [noise_white(rng) for _ in range(n)]
    hiss = bandpass(base, 1500.0, 9000.0)
    mid = bandpass(base, 400.0, 2500.0)
    out = [0.0] * n
    for i in range(n):
        out[i] = hiss[i] * 0.35 + mid[i] * 0.18
    # individual raindrop patter transients
    rng2 = random.Random(SEED + 121)
    drop_count = 900
    for _ in range(drop_count):
        pos = rng2.randint(0, n - 200)
        freq = 2000 + rng2.random() * 5000
        dur = int((0.005 + rng2.random() * 0.015) * SAMPLE_RATE)
        amp = 0.015 + rng2.random() * 0.03
        for i in range(dur):
            j = pos + i
            if j >= n:
                break
            t = i / SAMPLE_RATE
            env = math.exp(-t * (120 + rng2.random() * 120))
            out[j] += math.sin(2 * math.pi * freq * t) * env * amp
    # gentle low rumble of roof/body
    rng3 = random.Random(SEED + 122)
    roof = [noise_white(rng3) for _ in range(n)]
    roof = lowpass(roof, 300.0)
    for i in range(n):
        out[i] += roof[i] * 0.08
    out = normalize(out, TARGET_PEAK)
    out = make_loop_seamless(out, crossfade_s=0.45)
    out = normalize(out, TARGET_PEAK)
    return out


def gen_passenger_murmur():
    n = int(6.0 * SAMPLE_RATE)
    rng = random.Random(SEED + 130)
    out = [0.0] * n
    # Several pseudo-voice bands (formant-like murmurs)
    for band_i, (lo, hi, base_amp, rate) in enumerate([
        (220, 700, 0.16, 2.2),
        (300, 1200, 0.14, 3.1),
        (500, 1800, 0.10, 4.0),
        (180, 550, 0.12, 1.7),
    ]):
        r = random.Random(SEED + 131 + band_i)
        noise = [noise_white(r) for _ in range(n)]
        band = bandpass(noise, lo, hi)
        # syllabic envelope modulation
        phase = r.random() * 10.0
        for i in range(n):
            t = i / SAMPLE_RATE
            # pseudo-syllabic modulation: sum of slow random-ish sines
            mod = 0.35 + 0.25 * (0.5 + 0.5 * math.sin(2 * math.pi * rate * t + phase))
            mod += 0.20 * (0.5 + 0.5 * math.sin(2 * math.pi * (rate * 1.7) * t + phase * 0.7))
            mod += 0.15 * (0.5 + 0.5 * math.sin(2 * math.pi * (rate * 0.53) * t + phase * 1.3))
            # occasional pauses
            pause = 0.6 + 0.4 * (0.5 + 0.5 * math.sin(2 * math.pi * 0.23 * t + band_i))
            out[i] += band[i] * mod * pause * base_amp

    # occasional small movement/cough rustles
    rng2 = random.Random(SEED + 135)
    for k in range(10):
        pos = int(rng2.random() * (n - int(0.2 * SAMPLE_RATE)))
        dur = int((0.05 + rng2.random() * 0.12) * SAMPLE_RATE)
        for i in range(dur):
            j = pos + i
            if j >= n:
                break
            t = i / SAMPLE_RATE
            env = math.sin(math.pi * t / max(1e-6, dur / SAMPLE_RATE)) * 0.04
            out[j] += noise_white(rng2) * env
    # warm lowpass overall (interior)
    out = lowpass(out, 2800.0)
    out = normalize(out, TARGET_PEAK * 0.75)  # ambience should be softer
    out = make_loop_seamless(out, crossfade_s=0.5)
    out = normalize(out, TARGET_PEAK * 0.75)
    return out


def gen_road_wind():
    n = int(4.0 * SAMPLE_RATE)
    rng = random.Random(SEED + 140)
    out = [0.0] * n
    # road/tyre rumble
    rumble = [noise_white(rng) for _ in range(n)]
    rumble = lowpass(rumble, 280.0)
    # wind rush
    rng2 = random.Random(SEED + 141)
    wind = [noise_white(rng2) for _ in range(n)]
    wind = bandpass(wind, 300.0, 1500.0)
    # higher air hiss
    rng3 = random.Random(SEED + 142)
    hiss = [noise_white(rng3) for _ in range(n)]
    hiss = bandpass(hiss, 1200.0, 5000.0)
    for i in range(n):
        t = i / SAMPLE_RATE
        # subtle movement modulation
        mod = 0.85 + 0.15 * math.sin(2 * math.pi * 0.35 * t) + 0.05 * math.sin(2 * math.pi * 1.2 * t)
        out[i] = rumble[i] * 0.35 + wind[i] * 0.28 * mod + hiss[i] * 0.06
    out = normalize(out, TARGET_PEAK)
    out = make_loop_seamless(out, crossfade_s=0.4)
    out = normalize(out, TARGET_PEAK)
    return out

def gen_ui_click():
    n = int(0.10 * SAMPLE_RATE)
    rng = random.Random(SEED + 150)
    out = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        # soft blip
        s = math.sin(2 * math.pi * 700 * t) * math.exp(-t * 55) * 0.7
        s += math.sin(2 * math.pi * 1400 * t) * math.exp(-t * 80) * 0.2
        s += triangle((t * 700) % 1.0) * math.exp(-t * 70) * 0.1
        out[i] = s
    # tiny transient
    for i in range(min(n, int(0.003 * SAMPLE_RATE))):
        t = i / SAMPLE_RATE
        out[i] += (1.0 - t / 0.003) * 0.2
    out = normalize(out, TARGET_PEAK)
    out = apply_fade(out, 0.001, 0.02)
    return out


def gen_checkpoint():
    n = int(0.9 * SAMPLE_RATE)
    out = [0.0] * n
    # ascending two/three bell-like tones
    notes = [(660.0, 0.0), (880.0, 0.12), (1320.0, 0.24)]
    for freq, start_s in notes:
        start = int(start_s * SAMPLE_RATE)
        dur = int(0.6 * SAMPLE_RATE)
        for i in range(dur):
            j = start + i
            if j >= n:
                break
            t = i / SAMPLE_RATE
            env = math.exp(-t * 6.5)
            s = math.sin(2 * math.pi * freq * t) * 0.8
            s += math.sin(2 * math.pi * freq * 2.0 * t) * 0.25
            s += math.sin(2 * math.pi * freq * 3.0 * t) * 0.12
            s += math.sin(2 * math.pi * freq * 4.2 * t) * 0.04
            out[j] += s * env * 0.22
    out = normalize(out, TARGET_PEAK)
    out = apply_fade(out, 0.002, 0.06)
    return out


def gen_achievement():
    n = int(1.8 * SAMPLE_RATE)
    out = [0.0] * n
    # triumphant Indian-inspired major pentatonic (Bhupali-ish feel): D E F# A B
    # Use bright bell/brass tones
    root = 293.66  # D4
    scale = [1.0, 9/8, 5/4, 3/2, 27/16, 2.0, 9/4, 5/2]  # major pentatonic extended
    # Fanfare arpeggio
    notes = [0, 2, 4, 5, 7, 6, 7]  # indices into scale
    times = [0.0, 0.12, 0.24, 0.40, 0.58, 0.78, 0.95]
    for idx_note, (si, st) in enumerate(zip(notes, times)):
        freq = root * scale[si % len(scale)] * (2.0 if si >= len(scale) else 1.0)
        start = int(st * SAMPLE_RATE)
        dur = int((1.2 - st * 0.3) * SAMPLE_RATE)
        for i in range(dur):
            j = start + i
            if j >= n:
                break
            t = i / SAMPLE_RATE
            env = math.exp(-t * 3.5) * (1.0 - 0.2 * math.exp(-t * 12))
            # bell/brass blend
            s = math.sin(2 * math.pi * freq * t) * 0.7
            s += math.sin(2 * math.pi * freq * 2.0 * t) * 0.22
            s += math.sin(2 * math.pi * freq * 3.01 * t) * 0.10
            s += math.sin(2 * math.pi * freq * 4.02 * t) * 0.05
            # slight shimmer
            s += math.sin(2 * math.pi * freq * 1.002 * t) * 0.08
            out[j] += s * env * 0.16
    # Add a soft drone pad underneath
    for i in range(n):
        t = i / SAMPLE_RATE
        pad = math.sin(2 * math.pi * root * t) * 0.3 + math.sin(2 * math.pi * root * 1.5 * t) * 0.15
        pad *= 0.04 * math.exp(-t * 1.2)
        out[i] += pad
    out = simple_reverb(out, room=0.8)
    out = normalize(out, TARGET_PEAK)
    out = apply_fade(out, 0.005, 0.15)
    return out


def gen_pa_chime():
    n = int(1.4 * SAMPLE_RATE)
    out = [0.0] * n
    # "ding-dong" 880 Hz -> 659 Hz (E5 -> E5 down a fourth?) classic two note
    notes = [(880.0, 0.0), (659.25, 0.45)]
    for freq, start_s in notes:
        start = int(start_s * SAMPLE_RATE)
        dur = n - start
        for i in range(dur):
            j = start + i
            if j >= n:
                break
            t = i / SAMPLE_RATE
            env = math.exp(-t * 3.2)
            s = math.sin(2 * math.pi * freq * t) * 0.85
            s += math.sin(2 * math.pi * freq * 2.0 * t) * 0.12
            s += math.sin(2 * math.pi * freq * 2.7 * t) * 0.04  # slight bell inharmonic
            out[j] += s * env * 0.35
    out = normalize(out, TARGET_PEAK)
    out = apply_fade(out, 0.002, 0.12)
    return out


def gen_menu_music():
    # 24s calm Indian instrumental loop in D (Bhupali pentatonic: D E F# A B)
    duration_s = 24.0
    n = int(duration_s * SAMPLE_RATE)
    rng = random.Random(SEED + 200)
    out = [0.0] * n

    # Tanpura-style drone on D2 + A2 with harmonics
    d2 = 73.42
    a2 = 110.0
    d3 = 146.83
    for i in range(n):
        t = i / SAMPLE_RATE
        drone = 0.0
        # D2 drone
        drone += math.sin(2 * math.pi * d2 * t) * 0.30
        drone += math.sin(2 * math.pi * d2 * 2 * t) * 0.10
        drone += math.sin(2 * math.pi * d2 * 3 * t) * 0.04
        # A2
        drone += math.sin(2 * math.pi * a2 * t) * 0.18
        drone += math.sin(2 * math.pi * a2 * 2 * t) * 0.06
        # D3 shimmer
        drone += math.sin(2 * math.pi * d3 * t) * 0.08
        # gentle beating
        drone *= (0.85 + 0.15 * math.sin(2 * math.pi * 0.25 * t))
        out[i] += drone * 0.22

    # Soft pluck/strum every ~2s (simple karplus-strong-ish synthetic pluck)
    def add_pluck(buf, start_s, freq, amp=0.12, decay=3.5, bright=0.6):
        start = int(start_s * SAMPLE_RATE)
        length = int(2.5 * SAMPLE_RATE)
        # build a short noise burst then resonant decay (simple modal)
        r = random.Random(SEED + int(freq * 10) + int(start_s * 100))
        for i in range(length):
            j = start + i
            if j >= len(buf):
                break
            t = i / SAMPLE_RATE
            env = math.exp(-t * decay)
            s = math.sin(2 * math.pi * freq * t) * 0.8
            s += math.sin(2 * math.pi * freq * 2.0 * t) * 0.25 * bright
            s += math.sin(2 * math.pi * freq * 3.0 * t) * 0.08 * bright
            # pluck attack noise
            if i < int(0.01 * SAMPLE_RATE):
                s += noise_white(r) * 0.15 * (1.0 - i / (0.01 * SAMPLE_RATE))
            buf[j] += s * env * amp

    # Pluck pattern (every ~2s) on drone-friendly notes
    pluck_times = [0.2, 2.2, 4.2, 6.2, 8.2, 10.2, 12.2, 14.2, 16.2, 18.2, 20.2, 22.2]
    pluck_notes = [d2*2, a2, d2*2*1.5, d2*2, a2*1.5, d2*2, a2, d2*2*1.25, a2, d2*2*1.5, d2*2, a2]
    for pt, pf in zip(pluck_times, pluck_notes):
        add_pluck(out, pt, pf, amp=0.10, decay=2.8, bright=0.5)

    # Melody (bamboo flute / santoor-like) in Bhupali: D4 E4 F#4 A4 B4 D5
    melody_scale = [293.66, 329.63, 369.99, 440.00, 493.88, 587.33, 659.25]  # D4..C#5-ish? use pentatonic
    # Better Bhupali: D E F# A B
    bhupali = [293.66, 329.63, 369.99, 440.00, 493.88, 587.33]
    # A gentle composed melody (deterministic)
    melody = [
        (0.5, 0, 1.2), (1.8, 2, 0.8), (2.8, 3, 1.0), (4.0, 4, 1.4),
        (5.8, 5, 1.0), (7.0, 4, 0.8), (8.0, 3, 1.2), (9.4, 2, 1.0),
        (10.8, 0, 1.4), (12.4, 2, 0.8), (13.4, 3, 1.0), (14.6, 4, 1.2),
        (16.2, 3, 0.8), (17.2, 2, 1.0), (18.4, 1, 1.0), (19.8, 0, 1.4),
        (21.2, 3, 0.8), (22.2, 2, 1.0), (23.2, 0, 0.7),
    ]
    for start_s, note_idx, dur_s in melody:
        freq = bhupali[note_idx % len(bhupali)]
        start = int(start_s * SAMPLE_RATE)
        note_n = int(dur_s * SAMPLE_RATE)
        for i in range(note_n):
            j = start + i
            if j >= n:
                break
            t = i / SAMPLE_RATE
            # soft flute-like envelope
            a = min(1.0, t / 0.08)
            rls = min(1.0, (dur_s - t) / 0.12)
            env = max(0.0, min(a, rls))
            # gentle vibrato
            vib = 1.0 + 0.003 * math.sin(2 * math.pi * 4.5 * t) * min(1.0, t / 0.3)
            s = math.sin(2 * math.pi * freq * vib * t) * 0.75
            s += math.sin(2 * math.pi * freq * 2.0 * vib * t) * 0.12
            s += math.sin(2 * math.pi * freq * 3.0 * vib * t) * 0.05
            # breathy
            s += noise_white(rng) * 0.01
            out[j] += s * env * 0.11

    # light delay/reverb mix for space
    wet = comb_delay(out, 0.28, 0.35, 0.28)
    for i in range(n):
        out[i] = out[i] * 0.78 + wet[i] * 0.22
    wet2 = comb_delay(out, 0.41, 0.28, 0.20)
    for i in range(n):
        out[i] = out[i] * 0.85 + wet2[i] * 0.15

    out = lowpass(out, 6000.0)
    out = normalize(out, TARGET_PEAK * 0.78)  # menu music a bit softer
    out = make_loop_seamless(out, crossfade_s=0.6)
    out = normalize(out, TARGET_PEAK * 0.78)
    return out

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------

def ensure_dirs():
    os.makedirs(OUT_DIR, exist_ok=True)


def generate_all():
    random.seed(SEED)
    ensure_dirs()

    generators = [
        ("engine_idle.wav", gen_engine_idle, True),
        ("engine_low.wav", gen_engine_low, True),
        ("engine_mid.wav", gen_engine_mid, True),
        ("engine_high.wav", gen_engine_high, True),
        ("horn.wav", gen_horn, False),
        ("air_brake.wav", gen_air_brake, False),
        ("gear_shift.wav", gen_gear_shift, False),
        ("indicator_tick.wav", gen_indicator_tick, False),
        ("door_open.wav", gen_door_open, False),
        ("door_close.wav", gen_door_close, False),
        ("ticket_punch.wav", gen_ticket_punch, False),
        ("cash.wav", gen_cash, False),
        ("collision.wav", gen_collision, False),
        ("thunder.wav", gen_thunder, False),
        ("rain_loop.wav", gen_rain_loop, True),
        ("passenger_murmur.wav", gen_passenger_murmur, True),
        ("road_wind.wav", gen_road_wind, True),
        ("ui_click.wav", gen_ui_click, False),
        ("checkpoint.wav", gen_checkpoint, False),
        ("achievement.wav", gen_achievement, False),
        ("pa_chime.wav", gen_pa_chime, False),
        ("menu_music.wav", gen_menu_music, True),
    ]

    results = []
    for name, fn, is_loop in generators:
        print(f"Generating {name} ...")
        samples = fn()
        # Safety post-process
        if not is_loop:
            # ensure short fades on one-shots (some already have them)
            samples = apply_fade(samples, 0.002, 0.02)
        samples = normalize(samples, TARGET_PEAK)
        path = os.path.join(OUT_DIR, name)
        write_wav(path, samples)
        results.append((name, path, is_loop, len(samples)))

    return results


if __name__ == "__main__":
    print(f"Output dir: {OUT_DIR}")
    generate_all()
    print("Done.")
