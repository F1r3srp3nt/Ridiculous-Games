#!/usr/bin/env python3
# -----------------------------------------------------------------------------
# Original procedural audio for Grandma Heard That! — © Ridiculous Interactive
# (a Hakmi Capital Group production).
# All sounds synthesized from scratch; no samples.
# -----------------------------------------------------------------------------
"""
synth_audio.py — procedural sound/music generator for "Grandma Heard That!".

Usage:
    python3 synth_audio.py <output_dir>

Every sound effect, voice line and music loop is computed from mathematical
primitives (oscillators, filtered noise, envelopes, modal resonators, additive
formant synthesis). No recordings or third-party material are used.

Dependencies: Python 3 stdlib + numpy. ffmpeg (with libvorbis) is invoked via
subprocess only to encode the music loops to .ogg.

Output is deterministic: every sound uses its own fixed RNG seed and the Ogg
encoder runs in bit-exact mode, so re-running yields identical files.

Layout of this file:
    1. Constants & small helpers (time vectors, curves, placement)
    2. DSP building blocks (filters, oscillators, noise, resonators, reverb)
    3. Voice engine (additive formant synthesis + gibberish syllable planner)
    4. Sound effects        (one function per file)
    5. Grandma voice lines  (one function per file)
    6. Music                (one function per loop)
    7. Registry, rendering, manifest
"""

import json
import os
import subprocess
import sys
import tempfile
import wave

import numpy as np

SR = 22050      # sample rate for SFX + voice (mono 16-bit WAV)
MSR = 44100     # sample rate for music (stereo Ogg Vorbis)
TAU = 2.0 * np.pi


# =============================================================================
# 1. Constants & small helpers
# =============================================================================

def rng(seed):
    """Deterministic RNG per sound."""
    return np.random.default_rng(seed)


def nsamp(dur, sr=SR):
    return int(round(dur * sr))


def tvec(dur, sr=SR):
    return np.arange(nsamp(dur, sr)) / sr


def mtof(m):
    """MIDI note number -> Hz."""
    return 440.0 * 2.0 ** ((m - 69) / 12.0)


def curve(points, t):
    """Piecewise-linear curve through (time, value) points, sampled at t."""
    pts = sorted(points, key=lambda p: p[0])
    return np.interp(t, [p[0] for p in pts], [p[1] for p in pts])


def log_curve(points, t):
    """Piecewise-exponential curve (linear in log domain) — good for pitch."""
    pts = sorted(points, key=lambda p: p[0])
    return np.exp(np.interp(t, [p[0] for p in pts], [np.log(p[1]) for p in pts]))


def smooth(x, win_s, sr=SR):
    """Hann-window moving average (zero-phase)."""
    w = max(3, int(win_s * sr) | 1)
    k = np.hanning(w)
    k /= k.sum()
    return np.convolve(x, k, mode="same")


def smooth_noise(n, rate, r, sr=SR):
    """Band-limited random wobble in [-1, 1] changing ~`rate` times per second."""
    m = int(n / sr * rate) + 3
    pts = r.uniform(-1.0, 1.0, m)
    pos = np.arange(n) * rate / sr
    return np.interp(pos, np.arange(m), pts)


def wrap_add(buf, sig, start):
    """Add `sig` into 1-D `buf` at sample `start`, wrapping past the end
    (used for seamless loops: tails crossing the boundary land at the head)."""
    L = len(buf)
    start %= L
    pos = 0
    while pos < len(sig):
        k = min(L - start, len(sig) - pos)
        buf[start:start + k] += sig[pos:pos + k]
        pos += k
        start = 0
    return buf


def place(buf, sig, t0, gain=1.0, sr=SR, wrap=False):
    """Mix `sig` into mono `buf` at time t0 (seconds)."""
    start = int(round(t0 * sr))
    if wrap:
        return wrap_add(buf, sig * gain, start)
    end = min(len(buf), start + len(sig))
    if end > start:
        buf[start:end] += sig[:end - start] * gain
    return buf


def place_st(buf, sig, t0, pan=0.0, gain=1.0, sr=MSR):
    """Mix mono `sig` into stereo (2, n) `buf` with equal-power pan, wrapped."""
    a = (pan + 1.0) * np.pi / 4.0
    start = int(round(t0 * sr))
    wrap_add(buf[0], sig * gain * np.cos(a), start)
    wrap_add(buf[1], sig * gain * np.sin(a), start)
    return buf


def fade(x, fin=0.001, fout=0.008, sr=SR):
    """Raised-cosine fade in/out to avoid clicks on one-shots."""
    x = x.copy()
    a = max(1, int(fin * sr))
    b = max(1, int(fout * sr))
    x[:a] *= 0.5 - 0.5 * np.cos(np.linspace(0, np.pi, a))
    x[-b:] *= 0.5 + 0.5 * np.cos(np.linspace(0, np.pi, b))
    return x


def attack_ramp(x, att, sr=SR):
    a = max(1, int(att * sr))
    x = x.copy()
    x[:a] *= np.linspace(0.0, 1.0, a)
    return x


def normalize(x, peak_db=-1.0):
    peak = np.max(np.abs(x))
    if peak <= 0:
        return x
    return x * (10 ** (peak_db / 20.0) / peak)


def loopf(f, dur):
    """Snap a frequency so it completes an integer number of cycles in `dur`."""
    return max(1, round(f * dur)) / dur


# =============================================================================
# 2. DSP building blocks
# =============================================================================

# ---- frequency responses for FFT filtering (all return gain vs. Hz) --------

def r_bp(fc, width_oct):
    """Gaussian band-pass on a log-frequency axis."""
    def f(fr):
        lf = np.log2(np.maximum(fr, 1.0) / fc)
        return np.exp(-0.5 * (lf / (width_oct / 2.0)) ** 2)
    return f


def r_lp(fc, order=2):
    return lambda fr: 1.0 / np.sqrt(1.0 + (fr / fc) ** (2 * order))


def r_hp(fc, order=2):
    return lambda fr: 1.0 / np.sqrt(1.0 + (fc / np.maximum(fr, 1e-3)) ** (2 * order))


def r_pink():
    return lambda fr: 1.0 / np.sqrt(np.maximum(fr, 20.0))


def r_mul(*rs):
    def f(fr):
        g = np.ones_like(fr)
        for r_ in rs:
            g = g * r_(fr)
        return g
    return f


def fft_filter(x, resp, sr=SR, circular=False):
    """Zero-phase FFT filter. circular=True keeps the signal periodic (loops)."""
    n = len(x)
    N = n if circular else int(2 ** np.ceil(np.log2(2 * n)))
    X = np.fft.rfft(x, N)
    fr = np.fft.rfftfreq(N, 1.0 / sr)
    return np.fft.irfft(X * resp(fr), N)[:n]


def band_noise(n, resp, r, sr=SR, circular=False):
    """White noise shaped by `resp`, normalized to unit RMS."""
    y = fft_filter(r.standard_normal(n), resp, sr, circular)
    return y / (np.sqrt(np.mean(y ** 2)) + 1e-12)


# ---- recursive filters (implemented by hand, sample loop) ------------------

def rbj(kind, f0, q, sr=SR):
    """RBJ audio-EQ-cookbook biquad coefficients (b0,b1,b2,a1,a2)."""
    w = TAU * f0 / sr
    cw, sw = np.cos(w), np.sin(w)
    al = sw / (2.0 * q)
    if kind == "lp":
        b = [(1 - cw) / 2, 1 - cw, (1 - cw) / 2]
    elif kind == "hp":
        b = [(1 + cw) / 2, -(1 + cw), (1 + cw) / 2]
    elif kind == "bp":  # constant 0 dB peak gain
        b = [al, 0.0, -al]
    else:
        raise ValueError(kind)
    a0 = 1 + al
    return (b[0] / a0, b[1] / a0, b[2] / a0, -2 * cw / a0, (1 - al) / a0)


def biquad(x, coeffs):
    """Direct-form-I biquad (pure-Python loop; fine for short SFX)."""
    b0, b1, b2, a1, a2 = coeffs
    out = [0.0] * len(x)
    x1 = x2 = y1 = y2 = 0.0
    for i, xi in enumerate(x.tolist()):
        yi = b0 * xi + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        x2, x1, y2, y1 = x1, xi, y1, yi
        out[i] = yi
    return np.asarray(out)


def svf(x, fc, q=0.707, mode="bp", sr=SR):
    """Topology-preserving state-variable filter with per-sample cutoff
    (lets us sweep filters, e.g. sniffs or formant-shaped breath)."""
    n = len(x)
    fc = np.broadcast_to(np.asarray(fc, dtype=float), (n,))
    g = np.tan(np.pi * np.clip(fc, 10.0, sr * 0.45) / sr)
    k = 1.0 / q
    a1 = 1.0 / (1.0 + g * (g + k))
    a2 = g * a1
    a3 = g * a2
    ic1 = ic2 = 0.0
    out = [0.0] * n
    xs = x.tolist()
    A1, A2, A3 = a1.tolist(), a2.tolist(), a3.tolist()
    for i in range(n):
        v3 = xs[i] - ic2
        v1 = A1[i] * ic1 + A2[i] * v3
        v2 = ic2 + A2[i] * ic1 + A3[i] * v3
        ic1 = 2.0 * v1 - ic1
        ic2 = 2.0 * v2 - ic2
        if mode == "bp":
            out[i] = k * v1
        elif mode == "lp":
            out[i] = v2
        else:
            out[i] = xs[i] - k * v1 - v2
    return np.asarray(out)


# ---- oscillators & generators ----------------------------------------------

def phase(f, sr=SR):
    """Integrate an instantaneous frequency array into phase (radians)."""
    return TAU * np.cumsum(f) / sr


def harmonic_osc(f, amp_fn, sr=SR, kmax=64, fmax=None):
    """Band-limited additive oscillator. f: Hz array, amp_fn(k) -> amplitude."""
    f = np.asarray(f, dtype=float)
    fmax = fmax or 0.45 * sr
    ph = phase(f, sr)
    out = np.zeros(len(f))
    for k in range(1, kmax + 1):
        a = amp_fn(k)
        if a == 0:
            continue
        fk = k * f
        if np.min(fk) >= fmax:
            break
        taper = np.clip((fmax - fk) / (0.05 * fmax), 0.0, 1.0)
        out += a * taper * np.sin(k * ph)
    return out


def saw_amp(k):
    return 1.0 / k


def square_amp(k):
    return 1.0 / k if k % 2 else 0.0


def pulse_amp(duty):
    return lambda k: np.sin(np.pi * k * duty) / k


def modal(n, modes, sr=SR):
    """Sum of exponentially decaying sines: modes = [(freq, tau, amp), ...].
    The workhorse for wood, ceramic, glass and metal impacts."""
    t = np.arange(n) / sr
    out = np.zeros(n)
    for f, tau, a in modes:
        if f < 0.47 * sr:
            out += a * np.exp(-t / tau) * np.sin(TAU * f * t)
    return out


def thump(dur, f0, drop=2.0, pitch_tau=0.02, amp_tau=0.05, attack=0.001, sr=SR):
    """Low impact: sine whose pitch falls from f0*drop to f0."""
    t = tvec(dur, sr)
    f = f0 * (1.0 + (drop - 1.0) * np.exp(-t / pitch_tau))
    x = np.sin(phase(f, sr)) * np.exp(-t / amp_tau)
    return attack_ramp(x, attack, sr)


def noise_hit(dur, resp, tau, r, attack=0.0005, sr=SR):
    """Filtered noise burst with exponential decay (filtered before enveloping
    so transients stay sharp)."""
    n = nsamp(dur, sr)
    t = np.arange(n) / sr
    return attack_ramp(band_noise(n, resp, r, sr) * np.exp(-t / tau), attack, sr)


def grain_env(n, times, amps, tau, sr=SR):
    """Envelope made of many tiny exponential grains (crackle, crunch, rattle)."""
    k = np.exp(-np.arange(int(tau * 8 * sr) + 1) / (tau * sr))
    env = np.zeros(n + len(k))
    for t0, a in zip(times, amps):
        s = int(t0 * sr)
        if 0 <= s < n:
            env[s:s + len(k)] += a * k
    return env[:n]


def circ_reverb(buf, rt60, mix, seed, sr=MSR, predelay=0.015, lp=5500.0):
    """Stereo reverb by *circular* convolution with decaying-noise impulse
    responses — the reverb tail wraps from the end of a loop into its start,
    so music loops stay seamless."""
    r = rng(seed)
    L = buf.shape[1]
    n = min(L, int(rt60 * 1.4 * sr))
    t = np.arange(n) / sr
    mono = buf.mean(axis=0)
    X = np.fft.rfft(mono)
    out = buf.copy()
    for ch in range(2):
        ir = r.standard_normal(n) * np.exp(-6.91 * t / rt60)
        ir[: int(predelay * sr)] = 0.0
        ir = fft_filter(ir, r_lp(lp, 1), sr)
        ir /= np.sqrt(np.sum(ir ** 2))
        wet = np.fft.irfft(X * np.fft.rfft(ir, L), L)
        out[ch] += mix * wet
    return out


# ---- stick-slip friction (creaks & hinges) ---------------------------------

def creak_core(dur, f_pts, res, amp_pts, seed, rough=0.35, sub=0.3, body=0.5, sr=SR):
    """Floorboard/hinge creak: a jittery stick-slip pulse train whose rate
    follows f_pts, exciting a bank of resonant band-pass filters (the wood)."""
    r = rng(seed)
    n = nsamp(dur, sr)
    t = np.arange(n) / sr
    f = log_curve(f_pts, t) * (1.0 + 0.07 * smooth_noise(n, 35, r, sr))
    cyc = np.floor(np.cumsum(f) / sr).astype(np.int64)
    idx = np.nonzero(np.diff(cyc))[0] + 1
    amps = np.abs(1.0 + rough * r.standard_normal(len(idx)))
    amps *= 1.0 - sub * (np.arange(len(idx)) % 2)  # period doubling = groan
    exc = np.zeros(n)
    exc[idx] = amps
    exc += 0.03 * r.standard_normal(n)              # friction hiss
    out = np.zeros(n)
    for fc, q, g in res:
        out += g * biquad(exc, rbj("bp", fc, q, sr))
    out += body * biquad(exc, rbj("lp", 380.0, 0.9, sr))  # low "groan" body
    return out * curve(amp_pts, t)


# =============================================================================
# 3. Voice engine — additive formant synthesis + gibberish planner
# =============================================================================

# Vowel formants (F1, F2, F3) in Hz, roughly adult-female values.
VOW = {
    "i": (310, 2790, 3310), "I": (430, 2480, 3070), "e": (610, 2330, 2990),
    "ae": (860, 2050, 2850), "a": (850, 1220, 2810), "o": (590, 920, 2710),
    "U": (470, 1160, 2680), "u": (370, 950, 2670), "uh": (760, 1400, 2780),
    "er": (500, 1640, 1960), "m": (260, 1150, 2500), "n": (260, 1650, 2650),
}

# Consonants: plosives (voiced?, burst locus Hz), fricatives (band centre,
# width in octaves), aspirate, nasals (use nasal "vowel"), liquids (formants).
CONS = {
    "b": ("plos", True, 900), "d": ("plos", True, 2600), "g": ("plos", True, 1900),
    "p": ("plos", False, 900), "t": ("plos", False, 4200), "k": ("plos", False, 2200),
    "s": ("fric", 6500, 0.8), "sh": ("fric", 2900, 0.9), "f": ("fric", 5000, 2.0),
    "h": ("asp",), "m": ("nas", "m"), "n": ("nas", "n"),
    "w": ("liq", (300, 720, 2400)), "l": ("liq", (380, 1300, 2700)),
    "y": ("liq", (300, 2300, 3000)), "r": ("liq", (430, 1250, 1700)),
}


def voice_render(f0, F, amp, sr=SR, tilt=1.1, bw=(90, 125, 180), sub=0.0, fmax=None,
                 gains=(0.5, 0.3, 0.15)):
    """Additive 'glottal' source (harmonics with 1/k^tilt slope) shaped by a
    vocal-tract model: a 2-pole low resonance at F1 (gives the right low-end
    behaviour) plus parallel resonant peaks at F2, F3 and a fixed F4, all
    time-varying. sub>0 adds period-doubling rasp (old/irritated voice)."""
    n = len(f0)
    fmax = fmax or 0.45 * sr
    ph = phase(f0, sr)
    F1 = np.asarray(F[0], float)
    hi = [(np.asarray(F[1], float), bw[1], gains[0]), (np.asarray(F[2], float), bw[2], gains[1]),
          (3900.0, 260.0, gains[2])]
    kmax = int(fmax / max(np.min(f0), 20.0))
    out = np.zeros(n)
    for k in range(1, kmax + 1):
        fk = k * f0
        if np.min(fk) >= fmax:
            break
        # F1: normalized 2-pole resonator magnitude (peak = 1)
        H = (bw[0] / F1) / np.sqrt((1.0 - (fk / F1) ** 2) ** 2 + (fk * bw[0] / F1 ** 2) ** 2)
        for Fi, Bi, g in hi:
            H = H + g / np.sqrt(1.0 + ((fk - Fi) / (0.5 * Bi)) ** 2)
        H = H / np.sqrt(1.0 + (fk / 4500.0) ** 4)  # lip/tract high-frequency roll-off
        taper = np.clip((fmax - fk) / (0.05 * fmax), 0.0, 1.0)
        out += (k ** -tilt) * H * taper * np.sin(k * ph)
    if sub > 0:
        out *= 1.0 - sub * 0.5 * (1.0 + np.cos(ph / 2.0))
    return out * amp


def formant_noise(n, F, r, sr=SR):
    """Noise passed through the three moving formants (aspiration / breath)."""
    w = r.standard_normal(n)
    y = (svf(w, F[0], 5.0, "bp", sr) + 0.6 * svf(w, F[1], 7.0, "bp", sr)
         + 0.35 * svf(w, F[2], 8.0, "bp", sr))
    y = fft_filter(y, r_lp(4500, 2), sr)
    return y / (np.sqrt(np.mean(y ** 2)) + 1e-12)


def babble(sylls, f0_base, seed, tilt=1.1, breath=0.08, vib=(5.5, 0.022),
           jitter=0.015, shimmer=0.08, trans=0.045, pre=0.04, tail=0.12,
           bw_scale=1.15, declin=0.08, fshift=1.0, sub=0.0, sr=SR):
    """Gibberish speech planner.

    sylls: list of (consonant, vowel, duration[, pitch[, loudness]]) where pitch
    is a multiplier of f0_base or a (start, end) tuple for glides. Builds
    formant, amplitude and pitch tracks, adds old-age vibrato/tremor/jitter,
    renders the voiced part additively and adds consonant noise."""
    r = rng(seed)
    total = pre + sum(s[2] for s in sylls) + tail
    n = nsamp(total, sr)
    tt = np.arange(n) / sr
    Fp = ([], [], [])
    va = [(0.0, 0.0)]
    pp = []
    ev = []  # noise events: (kind, t0, t1, amp, param)

    def setF(time, f3):
        for i in range(3):
            Fp[i].append((time, f3[i] * fshift))

    t = pre
    first = True
    for s in sylls:
        c, v, d = s[0], s[1], s[2]
        pitch = s[3] if len(s) > 3 else 1.0
        loud = s[4] if len(s) > 4 else 1.0
        p0, p1 = pitch if isinstance(pitch, tuple) else (pitch, pitch)
        vf = VOW[v]
        kind = CONS[c][0] if c else ""
        if kind == "plos":
            voiced, locus = CONS[c][1], CONS[c][2]
            cl = 0.035
            setF(t, (260, locus, vf[2]))
            lvl = 0.08 if voiced else 0.0
            va += [(t + 0.008, lvl), (t + cl, lvl)]
            ev.append(("burst", t + cl, t + cl + 0.015, 0.6 * loud, locus))
            if voiced:
                cd = cl + 0.006
            else:
                ev.append(("asp", t + cl + 0.004, t + cl + 0.04, 0.5 * loud, None))
                cd = cl + 0.032
        elif kind == "fric":
            cd = 0.075
            setF(t, vf)
            va += [(t + 0.012, 0.0), (t + cd - 0.006, 0.0)]
            ev.append(("fric", t, t + cd, 0.5 * loud, (CONS[c][1], CONS[c][2])))
        elif kind == "asp":
            cd = 0.055
            setF(t, vf)
            va += [(t + 0.012, 0.0), (t + cd - 0.01, 0.06)]
            ev.append(("asp", t, t + cd + 0.012, 0.8 * loud, None))
        elif kind == "nas":
            cd = 0.06
            nf = VOW[CONS[c][1]]
            setF(t, nf)
            setF(t + cd - 0.012, nf)
            va += [(t + 0.015, 0.4 * loud), (t + cd - 0.006, 0.42 * loud)]
        elif kind == "liq":
            cd = 0.045
            setF(t, CONS[c][1])
            va += [(t + 0.012, 0.55 * loud)]
        else:
            cd = 0.0
            if not first:  # soft glottal re-onset between vowels
                va += [(t, 0.3 * loud)]
        tv = t + cd
        setF(min(tv + trans, t + d - 0.002), vf)
        setF(t + d - 0.001, vf)
        va += [(tv + 0.025, loud), (t + d - 0.015, 0.85 * loud)]
        pp += [(tv, p0), (t + d, p1)]
        t += d
        first = False
    va += [(t + 0.06, 0.0)]

    F = [smooth(curve(Fp[i], tt), 0.012, sr) for i in range(3)]
    vamp = np.clip(smooth(curve(va, tt), 0.01, sr), 0.0, None)
    pitch = curve(pp, tt)
    vib_ph = phase(vib[0] * (1.0 + 0.2 * smooth_noise(n, 3, r, sr)), sr)
    f0 = (f0_base * pitch * (1.0 - declin * tt / total)
          * (1.0 + vib[1] * np.sin(vib_ph))
          * (1.0 + jitter * smooth_noise(n, 30, r, sr)))
    vamp = vamp * (1.0 + shimmer * smooth_noise(n, 60, r, sr)) * (1.0 + 2.0 * vib[1] * np.sin(vib_ph))
    bw = tuple(b * bw_scale for b in (80, 110, 160))
    voiced = voice_render(f0, F, vamp, sr, tilt, bw, sub)
    voiced /= np.max(np.abs(voiced)) + 1e-12

    # ---- consonant & breath noise ----
    asp_src = formant_noise(n, F, r, sr)
    asp_env = np.zeros(n)
    nz = np.zeros(n)
    for kind, t0, t1, a, prm in ev:
        i0, i1 = nsamp(t0, sr), min(n, nsamp(t1, sr))
        if i1 <= i0:
            continue
        w = np.hanning(i1 - i0)
        if kind == "asp":
            asp_env[i0:i1] += a * w
        elif kind == "fric":
            fc, wo = prm
            src = band_noise(i1 - i0, r_mul(r_bp(fc, wo), r_hp(1500)), r, sr)
            nz[i0:i1] += 0.22 * a * src * w
        elif kind == "burst":
            m = i1 - i0
            src = band_noise(m, r_bp(prm, 1.5), r, sr)
            nz[i0:i1] += 0.35 * a * src * np.exp(-np.arange(m) / (0.004 * sr))
    nz += 0.13 * (asp_env + breath * vamp / (np.max(vamp) + 1e-9)) * asp_src
    return voiced + nz


# =============================================================================
# 4. Sound effects
# =============================================================================

# ---- footsteps --------------------------------------------------------------

def footstep(seed):
    """Shoe on wooden floor: heel thump + board modes + contact click, then a
    lighter toe tap ~50 ms later."""
    r = rng(seed)
    dur = 0.18
    n = nsamp(dur)
    out = np.zeros(n)
    b = r.uniform(0.9, 1.12)  # board size variation
    heel = (1.0 * thump(dur, 95 * b, 1.8, 0.012, 0.035)
            + 0.8 * modal(n, [(210 * b, 0.045, 0.5), (365 * b, 0.03, 0.4), (590 * b, 0.02, 0.3),
                              (930 * b, 0.012, 0.2), (1480 * b, 0.008, 0.12)])
            + 0.45 * noise_hit(dur, r_bp(2300 * b, 1.4), 0.005, r))
    out += heel
    t_toe = r.uniform(0.04, 0.06)
    toe = (0.5 * thump(dur, 140 * b, 1.5, 0.008, 0.02)
           + 0.35 * modal(n, [(410 * b, 0.02, 0.5), (760 * b, 0.012, 0.3), (1650 * b, 0.006, 0.2)])
           + 0.3 * noise_hit(dur, r_bp(3000, 1.2), 0.004, r))
    place(out, toe * r.uniform(0.5, 0.8), t_toe)
    return out


def footstep_soft(seed):
    """Sneaking step: socked foot, slow roll-in, muffled (low-passed),
    a whisper of fabric scuff."""
    r = rng(seed)
    dur = 0.15
    n = nsamp(dur)
    t = np.arange(n) / SR
    b = r.uniform(0.9, 1.1)
    roll = 1.0 - np.exp(-t / 0.008)  # soft, slow attack
    body = (thump(dur, 85 * b, 1.4, 0.015, 0.04, attack=0.006)
            + 0.5 * modal(n, [(200 * b, 0.04, 0.5), (340 * b, 0.025, 0.35), (560 * b, 0.015, 0.2)]) * roll)
    scuff_c = r.uniform(0.03, 0.05)
    scuff = band_noise(n, r_bp(1700, 1.5), r) * np.exp(-0.5 * ((t - scuff_c) / 0.018) ** 2)
    x = body + 0.12 * scuff
    return fft_filter(x, r_lp(900, 2))


# ---- creaks -----------------------------------------------------------------

WOOD_RES = [(420, 6, 1.0), (760, 8, 0.8), (1180, 10, 0.55), (1900, 12, 0.35), (2900, 14, 0.2)]


def creak(variant):
    """Comically loud, groany floorboard creaks with different pitch contours."""
    if variant == 1:   # rising "errrr-EEK?"
        dur, f, a, s, sc = 0.6, [(0, 65), (0.35, 105), (0.6, 160)], \
            [(0, 0), (0.05, 0.9), (0.4, 1.0), (0.55, 0.6), (0.6, 0)], 11, 1.0
    elif variant == 2:  # long falling groan
        dur, f, a, s, sc = 0.85, [(0, 190), (0.25, 130), (0.6, 80), (0.85, 55)], \
            [(0, 0), (0.06, 1.0), (0.5, 0.85), (0.75, 0.5), (0.85, 0)], 12, 0.85
    else:              # quick rise-and-fall "grr-EEE-rrk"
        dur, f, a, s, sc = 0.45, [(0, 90), (0.2, 230), (0.45, 95)], \
            [(0, 0), (0.03, 0.8), (0.2, 1.0), (0.38, 0.7), (0.45, 0)], 13, 1.15
    res = [(fc * sc, q, g) for fc, q, g in WOOD_RES]
    x = creak_core(dur, f, res, a, seed=s, rough=0.4, sub=0.35, body=0.6)
    x = fft_filter(x, r_lp(4500, 2))
    return np.tanh(3.0 * x / np.max(np.abs(x)))  # drive it: comically LOUD


# ---- doors ------------------------------------------------------------------

def latch_click(r, dur=0.06, f=3200, amp=1.0):
    n = nsamp(dur)
    return amp * (0.6 * noise_hit(dur, r_bp(f, 1.0), 0.0015, r)
                  + modal(n, [(f, 0.012, 0.5), (f * 1.47, 0.008, 0.35), (f * 2.3, 0.004, 0.2)]))


def door_open():
    """Latch click then a long squeaky hinge glide + gentle air movement."""
    r = rng(21)
    dur = 0.9
    out = np.zeros(nsamp(dur))
    place(out, latch_click(r, amp=0.5), 0.0)
    hinge = creak_core(0.82, [(0, 260), (0.2, 480), (0.4, 380), (0.6, 620), (0.82, 330)],
                       [(1350, 14, 1.0), (2250, 16, 0.75), (3400, 18, 0.45), (820, 9, 0.5)],
                       [(0, 0), (0.06, 0.7), (0.3, 1.0), (0.6, 0.85), (0.82, 0)],
                       seed=22, rough=0.25, sub=0.15, body=0.2)
    place(out, hinge, 0.06)
    t = tvec(dur)
    air = band_noise(len(t), r_lp(500, 2), r) * curve([(0, 0), (0.3, 0.06), (0.9, 0)], t)
    return out + air


def door_close():
    """Soft wooden thud with a little latch tick."""
    r = rng(23)
    dur = 0.4
    n = nsamp(dur)
    t = np.arange(n) / SR
    out = band_noise(n, r_lp(400, 2), r) * curve([(0, 0), (0.06, 0.08), (0.08, 0)], t)  # air push
    hit = (thump(dur, 72, 1.8, 0.015, 0.07)
           + 0.6 * modal(n, [(115, 0.1, 0.6), (185, 0.08, 0.5), (270, 0.06, 0.35), (430, 0.03, 0.2)])
           + 0.25 * noise_hit(dur, r_lp(1200, 2), 0.012, r))
    place(out, hit, 0.07)
    place(out, latch_click(r, f=2800, amp=0.25), 0.1)
    return fft_filter(out, r_lp(2500, 1))


def door_slam():
    """Loud slam: boom, crack, frame rattle and room rumble."""
    r = rng(24)
    dur = 0.6
    n = nsamp(dur)
    out = np.zeros(n)
    hit = (1.2 * thump(dur, 55, 3.0, 0.02, 0.12)
           + 0.8 * noise_hit(dur, r_lp(3500, 2), 0.035, r)
           + 0.9 * modal(n, [(90, 0.25, 0.7), (150, 0.18, 0.6), (232, 0.14, 0.5), (345, 0.1, 0.4),
                             (520, 0.06, 0.3), (810, 0.04, 0.2), (1260, 0.025, 0.12)])
           + 0.5 * noise_hit(dur, r_lp(250, 2), 0.25, r))
    place(out, hit, 0.01)
    for i, tt in enumerate([0.05, 0.085, 0.11, 0.14]):  # frame/latch rattle
        place(out, latch_click(r, dur=0.05, f=r.uniform(2000, 3500), amp=0.45 * 0.7 ** i), tt)
    return np.tanh(1.6 * out / np.max(np.abs(out))) / np.tanh(1.6)


# ---- fridge -----------------------------------------------------------------

def glass_clink(r, f=None, amp=1.0):
    f = f or r.uniform(1400, 2600)
    n = nsamp(0.18)
    return amp * modal(n, [(f, r.uniform(0.04, 0.09), 1.0), (f * 2.32, 0.035, 0.6),
                           (f * 3.95, 0.02, 0.4), (f * 5.61, 0.012, 0.25)])


def fridge_open():
    """Rubber seal 'thwuck' pop, a breath of cold air, bottles rattling."""
    r = rng(31)
    dur = 0.6
    n = nsamp(dur)
    t = np.arange(n) / SR
    out = np.zeros(n)
    place(out, latch_click(r, f=1800, amp=0.25), 0.0)
    # seal pop: fast downward sine sweep + low noise smack
    pd = 0.09
    tp = tvec(pd)
    pop = np.sin(phase(380 * np.exp(-tp / 0.03) + 110)) * np.exp(-tp / 0.025)
    pop = attack_ramp(pop, 0.002) + 0.3 * noise_hit(pd, r_bp(700, 1.5), 0.012, r)
    place(out, pop, 0.03)
    out += band_noise(n, r_bp(900, 2.0), r) * curve([(0, 0), (0.06, 0), (0.15, 0.12), (0.45, 0.03), (0.6, 0)], t)
    for tt in [0.11, 0.15, 0.18, 0.24, 0.29, 0.33, 0.4, 0.47]:
        place(out, glass_clink(r, amp=r.uniform(0.15, 0.45)), tt)
    place(out, 0.25 * thump(0.1, 170, 1.3, 0.01, 0.03), 0.16)  # bottle clunk
    return out


def fridge_close():
    """Seal thump with a puff of air and a muted bottle rattle."""
    r = rng(32)
    dur = 0.35
    n = nsamp(dur)
    t = np.arange(n) / SR
    out = band_noise(n, r_lp(600, 2), r) * curve([(0, 0), (0.05, 0.1), (0.065, 0)], t)
    hit = (thump(0.3, 85, 1.6, 0.012, 0.05)
           + 0.5 * modal(nsamp(0.3), [(160, 0.06, 0.5), (260, 0.04, 0.4), (430, 0.025, 0.2)])
           + 0.2 * noise_hit(0.3, r_bp(1500, 1.5), 0.05, r))
    place(out, hit, 0.06)
    for tt in [0.1, 0.13, 0.17]:
        place(out, glass_clink(r, amp=r.uniform(0.05, 0.12)), tt)
    return fft_filter(out, r_lp(3000, 1))


def fridge_hum_loop():
    """Compressor hum (60 Hz family) + light periodic rattle. Every component
    completes an integer number of cycles in 2.0 s => sample-accurate loop."""
    r = rng(33)
    dur = 2.0
    n = nsamp(dur)
    t = np.arange(n) / SR
    x = np.zeros(n)
    for f, a in [(60, 0.5), (120, 1.0), (180, 0.35), (240, 0.3), (300, 0.12), (360, 0.15), (480, 0.06)]:
        x += a * np.sin(TAU * loopf(f, dur) * t)
    x += 0.25 * np.sin(TAU * loopf(120.5, dur) * t)   # slow beating
    x *= 1.0 + 0.08 * np.sin(TAU * loopf(1.0, dur) * t)
    rattle_env = np.abs(np.sin(TAU * loopf(30, dur) * t)) ** 8
    rattle_env *= 0.6 + 0.4 * np.sin(TAU * loopf(1.5, dur) * t + 1.0)
    x += 0.35 * band_noise(n, r_bp(2600, 1.2), r, circular=True) * rattle_env
    x += 0.12 * band_noise(n, r_lp(200, 2), r, circular=True)
    return x


# ---- kitchen goodies ----------------------------------------------------------

def ceramic(r, f, amp):
    n = nsamp(0.3)
    return amp * modal(n, [(f, 0.22, 1.0), (f * 2.17, 0.12, 0.55), (f * 3.58, 0.07, 0.4),
                           (f * 5.06, 0.04, 0.25), (f * 6.9, 0.025, 0.15)])


def cookie_jar():
    """Lid scrape, clink, then the lid wobbling to rest on the rim."""
    r = rng(41)
    dur = 0.5
    n = nsamp(dur)
    t = np.arange(n) / SR
    out = np.zeros(n)
    scrape = band_noise(n, r_bp(3200, 1.2), r) * grain_env(n, r.uniform(0, 0.05, 40), r.uniform(0.2, 1, 40), 0.002)
    out += 0.15 * scrape * (t < 0.06)
    f = 2350
    for i, tt in enumerate([0.05, 0.16, 0.24, 0.29, 0.325, 0.35, 0.37, 0.385]):
        place(out, ceramic(r, f * r.uniform(0.98, 1.02), 0.85 ** i * (1.0 if i == 0 else 0.6)), tt)
    out += 0.3 * modal(n, [(520, 0.12, 0.5), (1130, 0.08, 0.3)]) * (t > 0.05)  # jar body
    return out


def crunch():
    """Cookie munch: one big crispy bite then two chewy crunches. Each crunch
    is a dense cloud of tiny filtered noise grains over a jaw thump."""
    r = rng(42)
    dur = 0.5
    n = nsamp(dur)
    out = np.zeros(n)
    hiss = band_noise(n, r_mul(r_bp(3500, 2.2), r_hp(900)), r)
    for t0, length, count, amp in [(0.0, 0.13, 140, 1.0), (0.24, 0.09, 70, 0.55), (0.37, 0.08, 55, 0.4)]:
        times = t0 + length * r.beta(1.3, 2.5, count)
        g = grain_env(n, times, r.uniform(0.2, 1.0, count) * amp, 0.0012)
        out += hiss * g
        place(out, 0.35 * amp * thump(0.08, 120, 1.4, 0.01, 0.025), t0)
    mouth = band_noise(n, r_bp(500, 1.0), r) * smooth(np.abs(out), 0.02) * 0.6
    return out + mouth


# ---- microwave --------------------------------------------------------------

def plastic_click(r, amp=1.0, f=1300):
    n = nsamp(0.05)
    return amp * (0.5 * noise_hit(0.05, r_bp(3500, 1.5), 0.0012, r)
                  + modal(n, [(f, 0.012, 0.6), (f * 2.05, 0.008, 0.4), (f * 3.2, 0.004, 0.25)]))


def motor_tone(f, t, buzz=0.6):
    """Buzzy motor/magnetron tone: harmonic stack with emphasis on even partials."""
    return harmonic_osc(f, lambda k: (1.0 / k) * (1.0 + buzz * (k % 2 == 0)), kmax=24)


def microwave_start():
    """Door latch clack, then turntable motor + fan spinning up."""
    r = rng(51)
    dur = 0.6
    n = nsamp(dur)
    t = np.arange(n) / SR
    out = np.zeros(n)
    place(out, plastic_click(r, 1.0, 1100), 0.0)
    place(out, latch_click(r, f=3600, amp=0.2), 0.012)
    spin = np.clip((t - 0.1) / 0.35, 0, 1)
    f = 30 + 90 * (1 - np.exp(-3 * spin))
    hum = motor_tone(f, t) * spin ** 1.5
    fan = svf(r.standard_normal(n), 300 + 1300 * spin, 0.8, "bp") * spin
    out += 0.35 * hum + 0.12 * fan
    return out


def microwave_hum_loop():
    """Running microwave: 120 Hz magnetron buzz, fan noise, turntable wobble,
    faint plate rattle. Integer cycles in 2.0 s for a perfect loop."""
    r = rng(52)
    dur = 2.0
    n = nsamp(dur)
    t = np.arange(n) / SR
    x = np.zeros(n)
    for k in range(1, 12):
        x += (1.0 / k) * (1.6 if k % 2 == 0 else 0.7) * np.sin(TAU * loopf(60 * k, dur) * t + 0.3 * k)
    x *= 0.55
    wob = 1.0 + 0.15 * np.sin(TAU * loopf(0.5, dur) * t)
    x += 0.12 * band_noise(n, r_mul(r_bp(900, 1.6), r_lp(2000, 2)), r, circular=True) * wob
    x += 0.15 * band_noise(n, r_lp(150, 2), r, circular=True)
    for tt in [0.31, 0.83, 1.29, 1.77]:
        wrap_add(x, 0.12 * plastic_click(r, 1.0, 2400), int(tt * SR))
    return x


def microwave_beep():
    """Three LOUD piercing piezo beeps (the 'you failed' sound)."""
    dur = 1.6
    out = np.zeros(nsamp(dur))
    bl = 0.36
    tb = tvec(bl)
    f = np.full(len(tb), 2000.0)
    beep = harmonic_osc(f, lambda k: {1: 1.0, 2: 0.18, 3: 0.33, 5: 0.15}.get(k, 0.0), kmax=5)
    beep = fade(beep, 0.004, 0.006)
    for tt in [0.0, 0.55, 1.1]:
        place(out, beep, tt)
    return out


def microwave_stop():
    """Stop button press/release, then the door latch pops."""
    r = rng(53)
    out = np.zeros(nsamp(0.3))
    place(out, plastic_click(r, 0.8, 1500), 0.0)
    place(out, plastic_click(r, 0.4, 1700), 0.05)
    place(out, plastic_click(r, 1.0, 1000), 0.14)
    place(out, latch_click(r, f=3300, amp=0.3), 0.15)
    return out


# ---- phone ------------------------------------------------------------------

def phone_ring():
    """Original goofy ringtone: bouncy pulse-wave 'toy synth' with a pitch blip
    on each note and a silly upward slide at the end."""
    dur = 2.0
    out = np.zeros(nsamp(dur))
    notes = [(0.00, 79, .09), (0.10, 84, .09), (0.20, 79, .09), (0.30, 88, .09),
             (0.40, 86, .09), (0.50, 83, .09), (0.60, 79, .09), (0.70, 91, .2),
             (1.00, 81, .09), (1.10, 84, .09), (1.20, 81, .09), (1.30, 89, .09),
             (1.40, 88, .09), (1.50, 86, .09), (1.60, 83, .09), (1.70, 84, .26)]
    for i, (t0, m, d) in enumerate(notes):
        t = tvec(d + 0.03)
        f = mtof(m) * (1.0 + 0.06 * np.exp(-t / 0.012))
        if i == len(notes) - 1:
            f = f * (1.0 + 0.5 * np.clip((t - 0.1) / 0.18, 0, 1) ** 2)  # silly slide up
        tone = harmonic_osc(f, pulse_amp(0.25), kmax=16) + 0.5 * np.sin(phase(f))
        env = np.exp(-t / 0.15) * (t < d) + np.exp(-(t - d) / 0.008) * (t >= d) * np.exp(-d / 0.15)
        place(out, fade(tone * env, 0.002, 0.004), t0)
    return out


def phone_buzz():
    """Phone vibrating against a wooden nightstand: motor tone plus chattering
    impacts that ring the wood, in two pulses."""
    r = rng(61)
    dur = 0.8
    n = nsamp(dur)
    t = np.arange(n) / SR
    gate = curve([(0, 0), (0.02, 0), (0.04, 1), (0.34, 1), (0.36, 0), (0.44, 0), (0.46, 1),
                  (0.76, 1), (0.78, 0), (0.8, 0)], t)
    f = 165.0 * (1.0 + 0.02 * smooth_noise(n, 10, r))
    motor = np.sin(phase(f))
    cyc = np.floor(np.cumsum(f) / SR).astype(np.int64)
    idx = np.nonzero(np.diff(cyc))[0] + 1
    imp = np.zeros(n)
    imp[idx] = r.uniform(0.5, 1.0, len(idx))
    kern = modal(nsamp(0.05), [(230, 0.03, 0.8), (460, 0.02, 0.6), (790, 0.012, 0.45),
                               (1320, 0.008, 0.3), (2600, 0.003, 0.2)])
    chatter = np.convolve(imp, kern)[:n]
    return (0.4 * motor + chatter / np.max(np.abs(chatter))) * gate


# ---- misc gameplay --------------------------------------------------------

def pickup():
    """Bubbly upward 'bloop' with a sparkle."""
    dur = 0.25
    t = tvec(dur)
    f = 330 * np.exp(np.clip(t / 0.11, 0, 1) * np.log(3.2))
    mod = 1.5 * np.exp(-t / 0.05) * np.sin(phase(2 * f))
    x = np.sin(phase(f) + mod) * np.exp(-t / 0.09)
    sp = tvec(0.15)
    spark = np.sin(TAU * 1568 * sp) * np.exp(-sp / 0.04) + 0.4 * np.sin(TAU * 2349 * sp) * np.exp(-sp / 0.03)
    out = attack_ramp(x, 0.004)
    place(out, 0.35 * spark, 0.08)
    return out


def rustle(dur, seed, swishes=4):
    """Fabric rustle: overlapping swishes of high band noise plus fibre crackle."""
    r = rng(seed)
    n = nsamp(dur)
    t = np.arange(n) / SR
    env = np.zeros(n)
    for _ in range(swishes):
        c = r.uniform(0.05, dur - 0.1)
        w = r.uniform(0.025, 0.08)
        env += r.uniform(0.4, 1.0) * np.exp(-0.5 * ((t - c) / w) ** 2)
    env *= 0.7 + 0.3 * smooth_noise(n, 70, r)
    base = band_noise(n, r_mul(r_bp(3800, 2.2), r_hp(800)), r)
    cr_t = r.uniform(0, dur, 260)
    crack = grain_env(n, cr_t, r.uniform(0, 1, 260) * np.interp(cr_t, t, env), 0.0007)
    whump = band_noise(n, r_lp(350, 2), r) * env * 0.4
    return base * env + 0.8 * band_noise(n, r_bp(5000, 1.5), r) * crack + whump


def hide_enter():
    """Squeezing in among hanging clothes."""
    return rustle(0.5, 71, swishes=5)


def hide_exit():
    """Push out of the clothes, with a little floorboard creak."""
    out = rustle(0.5, 72, swishes=4)
    ck = creak_core(0.2, [(0, 140), (0.2, 210)], [(fc * 1.3, q, g) for fc, q, g in WOOD_RES],
                    [(0, 0), (0.03, 1), (0.15, 0.8), (0.2, 0)], seed=73, body=0.3)
    place(out, 0.6 * ck / np.max(np.abs(ck)) * np.max(np.abs(out)), 0.26)
    return out


def clock_tick_loop():
    """Grandfather clock tick (t=0) and tock (t=1 s): escapement double-click
    over a wooden case resonance. Tails wrap around the 2 s loop."""
    r = rng(81)
    dur = 2.0
    out = np.zeros(nsamp(dur))

    def tick(hi, lo, amp):
        n = nsamp(0.35)
        c = 0.5 * noise_hit(0.35, r_bp(hi * 1.4, 1.2), 0.0015, r)
        c += modal(n, [(hi, 0.014, 0.7), (hi * 1.48, 0.009, 0.5), (hi * 2.1, 0.005, 0.3), (hi * 0.42, 0.02, 0.4)])
        c += modal(n, [(lo, 0.08, 0.35), (lo * 1.86, 0.05, 0.2)])  # wooden case
        return amp * c

    for t0, hi, lo, amp in [(0.0, 2900, 420, 1.0), (1.0, 2150, 330, 0.85)]:
        wrap_add(out, 0.35 * tick(hi * 1.1, lo, amp), int((t0 - 0.007) * SR))  # escapement pre-click
        wrap_add(out, tick(hi, lo, amp), int(t0 * SR))
    return out


def ambience_loop():
    """Quiet night house: soft low wind, room tone and the odd distant settle.
    Noise is circularly filtered and all LFOs complete whole cycles in 8 s;
    distant events wrap around, so the loop is seamless."""
    r = rng(91)
    dur = 8.0
    n = nsamp(dur)
    t = np.arange(n) / SR
    wind = band_noise(n, r_mul(r_bp(260, 2.2), r_lp(700, 2)), r, circular=True)
    wl = (0.55 + 0.25 * np.sin(TAU * t / 8.0 + 0.7) + 0.15 * np.sin(TAU * 3 * t / 8.0 + 2.1)
          + 0.05 * np.sin(TAU * 7 * t / 8.0))
    whistle = band_noise(n, r_bp(620, 0.18), r, circular=True)
    wh = np.clip(np.sin(TAU * 2 * t / 8.0 + 0.4), 0, None) ** 2
    room = band_noise(n, r_mul(r_pink(), r_lp(1500, 1)), r, circular=True)
    x = 0.5 * wind * wl + 0.05 * whistle * wh + 0.06 * room
    ev = np.zeros(n)
    c1 = creak_core(0.5, [(0, 70), (0.5, 50)], WOOD_RES, [(0, 0), (0.1, 1), (0.4, 0.6), (0.5, 0)], seed=92)
    c2 = creak_core(0.35, [(0, 110), (0.35, 140)], WOOD_RES, [(0, 0), (0.05, 1), (0.3, 0.5), (0.35, 0)], seed=93)
    knock = thump(0.3, 90, 1.5, 0.01, 0.05) + modal(nsamp(0.3), [(210, 0.06, 0.4), (330, 0.04, 0.3)])
    place(ev, 0.6 * c1 / np.max(np.abs(c1)), 2.3, wrap=True)
    place(ev, 0.4 * c2 / np.max(np.abs(c2)), 6.1, wrap=True)
    place(ev, 0.5 * knock / np.max(np.abs(knock)), 4.7, wrap=True)
    ev = fft_filter(ev, r_lp(1200, 2), circular=True)       # distance
    tail = np.exp(-np.arange(nsamp(1.2)) / (0.35 * SR)) * r.standard_normal(nsamp(1.2))
    ev = ev + 0.15 * np.real(np.fft.irfft(np.fft.rfft(ev) * np.fft.rfft(tail, n), n))  # little room
    return x + 0.35 * ev


def heartbeat_loop():
    """Lub-dub x2 at 75 bpm (0.8 s per beat). Low sine thumps plus 110-200 Hz
    body so it still reads on phone speakers. Tails wrap around."""
    r = rng(95)
    dur = 1.6
    out = np.zeros(nsamp(dur))

    def beat(f, amp, tau):
        d = 0.35
        x = thump(d, f, 1.4, 0.03, tau, attack=0.006)
        x += 0.45 * thump(d, f * 2.3, 1.2, 0.02, tau * 0.6, attack=0.004)
        x += 0.25 * noise_hit(d, r_lp(260, 2), tau * 0.5, r, attack=0.004)
        return amp * np.tanh(1.8 * x)

    for t0 in (0.0, 0.8):
        wrap_add(out, beat(58, 1.0, 0.07), int(t0 * SR))
        wrap_add(out, beat(70, 0.7, 0.055), int((t0 + 0.28) * SR))
    return out


# ---- UI ---------------------------------------------------------------------

def ui_click():
    r = rng(101)
    dur = 0.08
    t = tvec(dur)
    x = np.sin(TAU * 1500 * t) * np.exp(-t / 0.012)
    x += 0.5 * np.sin(TAU * 620 * t) * np.exp(-t / 0.018)
    x += 0.3 * noise_hit(dur, r_bp(4200, 1.2), 0.0015, r)
    return x


def ui_back():
    r = rng(102)
    dur = 0.1
    t = tvec(dur)
    f = 900 * np.exp(-t / 0.05) + 480
    x = np.sin(phase(f)) * np.exp(-t / 0.025) + 0.2 * noise_hit(dur, r_bp(2500, 1.2), 0.002, r)
    return x


def bell(f, dur, amp=1.0, tau=0.35):
    """Bright struck-bell / glockenspiel tone."""
    t = tvec(dur)
    x = (np.sin(TAU * f * t) * np.exp(-t / tau)
         + 0.4 * np.sin(TAU * f * 2.0 * t) * np.exp(-t / (tau * 0.5))
         + 0.25 * np.sin(TAU * f * 2.76 * t) * np.exp(-t / (tau * 0.3))
         + 0.12 * np.sin(TAU * f * 5.4 * t) * np.exp(-t / (tau * 0.15)))
    return amp * attack_ramp(x, 0.0015)


def objective_complete():
    """'Ding!' — two bright bell tones a fifth apart."""
    out = np.zeros(nsamp(0.5))
    place(out, bell(mtof(88), 0.5, 0.8, 0.25), 0.0)
    place(out, bell(mtof(95), 0.44, 1.0, 0.22), 0.06)
    return out


def xylo(f, amp=1.0, dur=0.35, sr=SR):
    t = tvec(dur, sr)
    x = (np.sin(TAU * f * t) * np.exp(-t / 0.16) + 0.3 * np.sin(TAU * f * 3.93 * t) * np.exp(-t / 0.04)
         + 0.1 * np.sin(TAU * f * 9.2 * t) * np.exp(-t / 0.015))
    return amp * attack_ramp(x, 0.001, sr)


def woodblock(amp=1.0, f=900, sr=SR):
    n = nsamp(0.12, sr)
    return amp * attack_ramp(modal(n, [(f, 0.03, 1.0), (f * 2.6, 0.012, 0.5), (f * 4.1, 0.006, 0.3)], sr), 0.0005, sr)


def kazoo(f, amp=1.0, vowel="uh", seed=0):
    """Kazoo: bright buzzy source through a fixed vowel + vibrato + buzz."""
    r = rng(seed)
    n = len(f)
    F = [np.full(n, v) for v in VOW[vowel]]
    t = np.arange(n) / SR
    f = f * (1 + 0.012 * np.sin(TAU * 6 * t) * np.clip(t / 0.15, 0, 1))
    a = amp * (1 + 0.15 * smooth_noise(n, 90, r))
    return voice_render(f, F, a, SR, tilt=0.45, bw=(120, 140, 200))


def round_complete():
    """Cheerful goofy jingle: xylophone arpeggio, kazoo 'da-da-DAAAH' with
    a wobbly bend and a woodblock 'tok-tok' button."""
    dur = 2.0
    out = np.zeros(nsamp(dur))
    for i, m in enumerate([72, 76, 79, 84]):
        place(out, xylo(mtof(m), 0.6), i * 0.09)
    place(out, woodblock(0.5), 0.4)
    for t0, m, d in [(0.45, 79, 0.12), (0.6, 79, 0.12)]:
        t = tvec(d)
        k = kazoo(np.full(len(t), mtof(m)), 1.0, "a", seed=1)
        place(out, fade(k, 0.01, 0.02) * 0.8, t0)
    d = 0.95
    t = tvec(d)
    f = mtof(84) * (1 + 0.04 * np.clip((t - 0.65) / 0.25, 0, 1))  # cheeky bend up at the end
    k = kazoo(f, 1.0, "a", seed=2) * curve([(0, 0), (0.02, 1), (0.7, 0.9), (0.95, 0)], t)
    place(out, k, 0.75)
    for i, m in enumerate([72, 76, 79, 84, 88]):
        place(out, xylo(mtof(m), 0.35), 0.75 + i * 0.025)
    place(out, woodblock(0.6, 1000), 1.75)
    place(out, woodblock(0.6, 1250), 1.84)
    out = out / np.max(np.abs(out))
    return out


def slide_whistle(f, r):
    n = len(f)
    t = np.arange(n) / SR
    vib = 1 + 0.02 * np.sin(TAU * 7 * t) * np.clip(t / 0.3, 0, 1)
    ph = phase(f * vib)
    tone = np.sin(ph) + 0.12 * np.sin(2 * ph)
    breath = svf(r.standard_normal(n), f * vib, 6.0, "bp")
    return tone + 0.15 * breath


def caught_sting():
    """Comedic horror stinger: dissonant brass+timpani+crash hit, then a
    descending slide-whistle 'womp'."""
    r = rng(111)
    dur = 1.6
    n = nsamp(dur)
    out = np.zeros(n)
    hd = 1.0
    th = tvec(hd)
    stab = np.zeros(len(th))
    for m in (48, 54, 55, 61, 66):  # C3 F#3 G3 C#4 F#4 — tritones & minor 2nds
        f = mtof(m) * (1 + 0.003 * r.standard_normal())
        bright = lambda k: (1.0 / k) * np.exp(-0.08 * k)
        stab += harmonic_osc(np.full(len(th), f), bright, kmax=40)
    stab = svf(stab, 600 + 4000 * np.exp(-th / 0.08), 0.9, "lp")
    stab *= np.exp(-th / 0.3) * (1 - np.exp(-th / 0.004))
    timp = thump(hd, 50, 2.2, 0.03, 0.25) + 0.4 * noise_hit(hd, r_lp(300, 2), 0.1, r)
    crash = noise_hit(hd, r_mul(r_hp(3000, 2), r_lp(9000, 2)), 0.15, r)
    hit = 0.7 * stab / np.max(np.abs(stab)) + 0.7 * timp + 0.05 * crash
    place(out, fade(np.tanh(1.5 * hit), 0.0005, 0.3), 0.0)
    wd = 0.95
    tw = tvec(wd)
    f = log_curve([(0, 1400), (0.65, 330), (0.95, 260)], tw)
    w = slide_whistle(f, r) * curve([(0, 0), (0.05, 0.7), (0.5, 0.8), (0.95, 0)], tw)
    place(out, 0.75 * w, 0.6)
    return out


def splash_jingle():
    """Ridiculous Interactive logo: spring 'boing', xylophone run, two bike-horn
    honks and a sparkly chord."""
    r = rng(121)
    dur = 1.8
    out = np.zeros(nsamp(dur))
    bd = 0.5
    tb = tvec(bd)
    fb = 200 + 140 * np.exp(-tb / 0.18) * np.sin(TAU * 13 * tb) + 60 * np.exp(-tb / 0.1)
    boing = harmonic_osc(fb, saw_amp, kmax=30)
    boing = svf(boing, 500 + 1500 * (0.5 + 0.5 * np.sin(TAU * 13 * tb)), 3.0, "bp") * np.exp(-tb / 0.18)
    place(out, attack_ramp(boing, 0.003), 0.0)
    for i, m in enumerate([79, 81, 83, 86]):
        place(out, xylo(mtof(m), 0.5), 0.33 + i * 0.075)

    def honk(f0, d):
        t = tvec(d)
        f = f0 * (1 + 0.04 * np.exp(-t / 0.02)) * (1 + 0.01 * smooth_noise(len(t), 40, r))
        F = [np.full(len(t), 900.0), np.full(len(t), 2000.0), np.full(len(t), 3000.0)]
        h = voice_render(f, F, np.ones(len(t)), tilt=0.3, bw=(150, 180, 250))
        return fade(h * curve([(0, 0), (0.01, 1), (d - 0.03, 0.8), (d, 0)], t), 0.002, 0.01)

    place(out, 0.7 * honk(420, 0.14), 0.72)
    place(out, 0.8 * honk(460, 0.2), 0.92)
    for i, m in enumerate([79, 83, 86, 91]):
        place(out, bell(mtof(m), 0.62, 0.3, 0.25), 1.16 + 0.02 * i)
    return out


# =============================================================================
# 5. Grandma voice lines (gibberish)
# =============================================================================

def grandma_mumble(variant):
    """Soft, slurred sleep-talking: nasal hums, lazy vowels, breathy."""
    seqs = {
        1: [("m", "uh", .18, 1.0), ("n", "e", .14, 1.08), ("w", "a", .2, (1.05, 0.95)),
            ("", "m", .22, 0.95, 0.7), ("b", "uh", .16, 1.0), ("", "U", .2, (0.98, 0.85))],
        2: [("h", "m", .2, 1.0, 0.7), ("n", "ae", .16, 1.1), ("", "o", .14, 1.0), ("m", "ae", .18, 1.06),
            ("w", "i", .14, 1.1), ("b", "uh", .16, 0.98), ("n", "er", .2, (1.0, 0.9)), ("", "m", .26, (0.92, 0.85), 0.7)],
        3: [("w", "uh", .16, 1.0), ("d", "i", .12, 1.1), ("", "uh", .12, 1.0), ("m", "a", .22, (1.12, 0.98)),
            ("n", "o", .18, 0.95), ("sh", "uh", .16, 0.95), ("", "m", .25, (0.92, 0.82), 0.7)],
    }
    return babble(seqs[variant], 215, seed=200 + variant, tilt=1.4, breath=0.35, vib=(5.0, 0.02),
                  jitter=0.02, trans=0.07, bw_scale=1.4, declin=0.1)


def grandma_hmm():
    """Suspicious rising 'hm... mm?'"""
    sy = [("h", "m", .16, 1.0, 0.8), ("", "m", .52, (0.95, 1.5))]
    return babble(sy, 215, seed=210, tilt=1.2, breath=0.15, vib=(5.5, 0.018), trans=0.05,
                  pre=0.03, tail=0.09, declin=0.0)


def grandma_grumble(variant):
    """Irritated fast muttering, raspy (period-doubling), ending in 'hmph'."""
    seqs = {
        1: [("b", "uh", .1, 1.0), ("r", "a", .12, 1.1), ("m", "uh", .1, 1.0), ("b", "uh", .1, 0.95),
            ("g", "e", .12, 1.15), ("n", "a", .14, (1.2, 1.0)), ("k", "uh", .1, 0.95),
            ("sh", "o", .12, 1.0), ("h", "m", .18, (1.05, 0.9), 0.9)],
        2: [("d", "a", .11, 1.05), ("g", "uh", .1, 1.0), ("n", "a", .12, 1.12), ("b", "i", .09, 1.0),
            ("t", "uh", .1, 0.95), ("m", "o", .13, 1.1), ("r", "a", .12, (1.18, 1.0)),
            ("k", "e", .1, 1.0), ("sh", "uh", .12, 0.95), ("n", "a", .12, (1.0, 0.85))],
    }
    return babble(seqs[variant], 228, seed=220 + variant, tilt=1.0, breath=0.12, vib=(6.0, 0.02),
                  jitter=0.03, shimmer=0.15, trans=0.035, sub=0.35, declin=0.06, tail=0.08)


def grandma_shout(variant):
    """Angry/excited chase yells: high, bright, loud open vowels."""
    seqs = {
        1: [("h", "ae", .22, (1.0, 1.15)), ("", "a", .1, 1.12), ("g", "a", .18, (1.22, 1.1)),
            ("w", "a", .28, (1.15, 0.88))],
        2: [("w", "o", .2, (1.0, 1.2)), ("t", "a", .15, 1.25), ("b", "a", .38, (1.32, 0.98))],
        3: [("k", "i", .15, 1.1), ("d", "a", .14, 1.25), ("", "ae", .48, (1.42, 1.08))],
    }
    return babble(seqs[variant], 330, seed=230 + variant, tilt=0.65, breath=0.1, vib=(6.5, 0.03),
                  jitter=0.02, shimmer=0.1, trans=0.03, sub=0.15, declin=0.02, bw_scale=1.0, tail=0.08)


def grandma_laugh():
    """Triumphant old-lady cackle: heh-heh-heh-HAAA-ha-ha-ha-ha-huh."""
    sy = [("h", "e", .1, 1.25), ("h", "e", .1, 1.3), ("h", "e", .1, 1.28), ("h", "a", .32, (1.55, 1.35)),
          ("h", "a", .11, 1.3), ("h", "a", .11, 1.2), ("h", "a", .11, 1.12), ("h", "a", .12, 1.05),
          ("h", "uh", .2, (1.0, 0.85), 0.8)]
    return babble(sy, 265, seed=240, tilt=0.8, breath=0.2, vib=(7.0, 0.045), jitter=0.025,
                  trans=0.025, fshift=1.06, sub=0.1, tail=0.06, pre=0.02, declin=0.0)


def grandma_yawn():
    """Long yawn: breath in, 'uh-AAAAH-oh-mm' with rising then falling pitch."""
    sy = [("h", "uh", .25, (1.0, 1.2), 0.7), ("", "a", .55, (1.3, 1.05)), ("", "o", .32, (1.0, 0.8)),
          ("", "m", .26, (0.8, 0.7), 0.6)]
    x = babble(sy, 250, seed=250, tilt=1.2, breath=0.45, vib=(4.5, 0.03), trans=0.15,
               bw_scale=1.3, declin=0.0, pre=0.04, tail=0.06)
    r = rng(251)
    smack = noise_hit(0.03, r_bp(1800, 1.5), 0.004, r) * 0.15
    place(x, smack, len(x) / SR - 0.07)
    return x


def grandma_toot():
    """A polite cartoon 'pbbbt' (sleeping gag): lip-buzz voice with wobbling
    low pitch and a tiny squeak on the end."""
    r = rng(260)
    dur = 0.6
    n = nsamp(dur)
    t = np.arange(n) / SR
    f = curve([(0, 95), (0.05, 125), (0.22, 108), (0.36, 86), (0.4, 86), (0.42, 170), (0.5, 150), (0.6, 150)], t)
    f = f * (1 + 0.07 * smooth_noise(n, 35, r))
    F = [np.full(n, 330.0), np.full(n, 850.0), np.full(n, 2300.0)]
    a = curve([(0, 0), (0.015, 1), (0.3, 0.85), (0.37, 0.15), (0.4, 0.0), (0.42, 0.55), (0.5, 0.0), (0.6, 0)], t)
    a = a * (1 + 0.35 * smooth_noise(n, 45, r))
    x = voice_render(f, F, a, tilt=0.9, bw=(110, 140, 200), sub=0.3)
    x /= np.max(np.abs(x))
    x += 0.08 * band_noise(n, r_bp(700, 2), r) * a
    return fft_filter(x, r_lp(2200, 2))


def grandma_sniff():
    """Three short suspicious sniffs (nasal inhale noise with rising filter)."""
    r = rng(270)
    dur = 0.8
    out = np.zeros(nsamp(dur))
    for t0, d, a in [(0.02, 0.12, 0.8), (0.24, 0.12, 0.9), (0.46, 0.22, 1.0)]:
        n = nsamp(d)
        tt = np.arange(n) / SR
        fc = 1200 + 2600 * tt / d
        s = svf(r.standard_normal(n), fc, 1.8, "bp") + 0.6 * svf(r.standard_normal(n), 650, 2.0, "bp")
        env = (1 - np.exp(-tt / 0.012)) * np.exp(-tt / (d * 0.45))
        place(out, fade(a * s * env, 0.002, 0.01), t0)
    return out


def grandma_snore_loop():
    """3.2 s snore cycle: rumbly fluttering inhale, pause, whistly exhale.
    Both ends are silent so the loop joins seamlessly (events wrap)."""
    r = rng(280)
    dur = 3.2
    n = nsamp(dur)
    out = np.zeros(n)
    # inhale: soft-palate flutter (~32 Hz buzz) through throat/nasal formants
    di = 1.35
    ti = tvec(di)
    ni = len(ti)
    f = 32 * (1 + 0.12 * smooth_noise(ni, 20, r)) * curve([(0, 0.9), (0.7, 1.1), (1.35, 0.95)], ti)
    F = [np.full(ni, 420.0), np.full(ni, 1050.0), np.full(ni, 2400.0)]
    a = curve([(0, 0), (0.25, 0.6), (0.8, 1.0), (1.2, 0.5), (1.35, 0)], ti)
    buzz = voice_render(f, F, a, tilt=0.8, bw=(160, 220, 300), fmax=3500)
    buzz /= np.max(np.abs(buzz))
    ph = phase(f)
    flutter = (0.5 + 0.5 * np.cos(ph)) ** 3
    air = band_noise(ni, r_mul(r_bp(700, 2.0), r_lp(1500, 2)), r) * a * (0.3 + 0.7 * flutter)
    place(out, buzz + 0.5 * air, 0.12)
    # exhale: breathy 'pwheeew' whistle
    de = 1.25
    te = tvec(de)
    ne = len(te)
    fw = curve([(0, 1050), (0.4, 1380), (0.9, 1150), (1.25, 980)], te) * (1 + 0.025 * np.sin(TAU * 5 * te))
    ea = curve([(0, 0), (0.15, 0.7), (0.6, 1.0), (1.1, 0.4), (1.25, 0)], te)
    whistle = np.sin(phase(fw)) * ea * (1 + 0.2 * smooth_noise(ne, 12, r))
    breath = band_noise(ne, r_mul(r_bp(1500, 1.6), r_lp(3500, 2)), r) * ea
    lip = noise_hit(0.06, r_lp(400, 2), 0.015, r)
    ex = 0.45 * whistle + 0.2 * breath
    place(ex, 0.5 * lip, 0.0)
    place(out, ex, 1.75)
    return out


# =============================================================================
# 6. Music (44.1 kHz stereo, rendered into circular buffers, reverb wraps)
# =============================================================================

def music_box_note(f, vel, r):
    """Music-box comb tine: inharmonic beam partials (1, 6.27, 17.55), a touch
    of 2nd harmonic, plus a slightly detuned 'ghost' partial for creepiness."""
    tau = 1.3 * (880.0 / f) ** 0.35
    d = min(5.0 * tau, 5.0)
    t = tvec(d, MSR)
    x = np.zeros(len(t))
    for ratio, a, tr in [(1.0, 1.0, 1.0), (2.0, 0.06, 0.5), (6.27, 0.22, 0.12), (17.55, 0.07, 0.03)]:
        if f * ratio < 0.45 * MSR:
            x += a * np.exp(-t / (tau * tr)) * np.sin(TAU * f * ratio * t)
    x += 0.22 * np.exp(-t / tau) * np.sin(TAU * f * 1.0045 * t)
    x += 0.05 * r.standard_normal(len(t)) * np.exp(-t / 0.002)
    return vel * fade(attack_ramp(x, 0.0015, MSR), 0.0, 0.05, MSR)


def menu_theme_loop():
    """Creepy-cute music-box waltz in A minor, 3/4 @ 120 bpm, 16 bars = 24 s."""
    r = rng(300)
    beat = 0.5
    bar = 3 * beat
    L = 16 * bar
    buf = np.zeros((2, nsamp(L, MSR)))
    chords = ["Am", "Am", "Dm", "E", "F", "Dm", "E", "E7", "Am", "C", "Dm", "Am", "F", "E", "Am", "E7"]
    voicing = {"Am": (57, (64, 72)), "Dm": (50, (65, 69)), "E": (52, (68, 71)), "E7": (52, (68, 74)),
               "F": (53, (65, 72)), "C": (48, (64, 67))}
    melody = [
        [(0, 76, 1), (1, 81, 1), (2, 84, 1)], [(0, 83, 2), (2, 81, 1)],
        [(0, 77, 1), (1, 81, 1), (2, 86, 1)], [(0, 84, 1.5), (1.5, 83, 0.5), (2, 80, 1)],
        [(0, 77, 1), (1, 81, 1), (2, 84, 1)], [(0, 86, 2), (2, 84, 1)],
        [(0, 83, 1), (1, 80, 1), (2, 76, 1)], [(0, 74, 1), (1, 76, 1), (2, 80, 1)],
        [(0, 81, 1), (1, 76, 1), (2, 72, 1)], [(0, 79, 2), (2, 76, 1)],
        [(0, 77, 1), (1, 74, 1), (2, 77, 1)], [(0, 76, 2), (2, 72, 1)],
        [(0, 72, 1), (1, 77, 1), (2, 81, 1)], [(0, 80, 1), (1, 83, 1), (2, 86, 1)],
        [(0, 84, 1), (1, 83, 0.5), (1.5, 81, 0.5), (2, 76, 1)], [(0, 80, 1), (1, 76, 1), (2, 71, 1)],
    ]
    for b in range(16):
        t0 = b * bar
        root, up = voicing[chords[b]]
        place_st(buf, music_box_note(mtof(root + 12 if root < 52 else root), 0.45, r), t0, pan=-0.2)
        for bt in (1, 2):
            for m in up:
                place_st(buf, music_box_note(mtof(m), 0.2, r), t0 + bt * beat + 0.004 * r.standard_normal(), pan=-0.35)
        for (pos, m, _d) in melody[b]:
            # tiny human/rubato timing wobble, like a slightly worn mechanism
            place_st(buf, music_box_note(mtof(m), 0.75, r), t0 + pos * beat + 0.006 * r.standard_normal(), pan=0.25)
    # ghostly echo (circular roll keeps the loop seamless)
    echo = np.roll(buf[::-1], int(0.75 * MSR), axis=1) * 0.22
    buf = buf + echo
    # very soft low drone (A2 + E3) with slow beating — integer cycles in 24 s
    t = np.arange(buf.shape[1]) / MSR
    drone = np.zeros_like(t)
    for f, a in [(110, 1.0), (110.25, 0.6), (164.8, 0.5), (220, 0.25)]:
        drone += a * np.sin(TAU * loopf(f, L) * t)
    drone *= 0.03 * (0.7 + 0.3 * np.sin(TAU * loopf(1 / 12.0, L) * t))
    buf += drone
    return circ_reverb(buf, 2.4, 0.35, seed=301)


def pluck(f, vel, r, sr=MSR):
    """Pizzicato string: harmonic series with pluck-position comb, higher
    partials decaying faster, a little stiffness, soft finger thump."""
    d = 1.3
    t = tvec(d, sr)
    x = np.zeros(len(t))
    for k in range(1, 25):
        fk = k * f * np.sqrt(1 + 0.0002 * k * k)
        if fk > 0.4 * sr:
            break
        a = abs(np.sin(np.pi * k * 0.18)) / k * np.exp(-0.12 * k)
        x += a * np.exp(-t / (0.5 / (1 + 0.45 * (k - 1)))) * np.sin(TAU * fk * t)
    x += 0.08 * fft_filter(r.standard_normal(len(t)), r_lp(500, 2), sr) * np.exp(-t / 0.006)
    return vel * fade(attack_ramp(x, 0.002, sr), 0.0, 0.1, sr)


def house_theme_loop():
    """Sparse, tense sneaking music: creeping pizzicato line in D minor over a
    low breathing drone, rare glassy high tones. 60 bpm 4/4, 8 bars = 32 s."""
    r = rng(310)
    L = 32.0
    buf = np.zeros((2, nsamp(L, MSR)))
    t = np.arange(buf.shape[1]) / MSR
    notes = [(0, 50, .9), (1, 57, .6), (2.5, 53, .7), (3, 52, .6),
             (4, 50, .9), (5.5, 49, .7), (6, 50, .6),
             (8, 55, .9), (9, 58, .6), (10.5, 57, .7), (11, 55, .6),
             (12, 53, .8), (13, 52, .6), (14, 49, .7), (15.5, 45, .8),
             (16, 62, .6), (17, 69, .45), (18.5, 65, .5), (19, 64, .45),
             (20, 62, .6), (21.5, 61, .5), (22, 62, .45),
             (24, 58, .8), (25, 57, .6), (26, 56, .7), (27, 55, .6),
             (28, 52, .8), (29, 53, .55), (29.5, 52, .55), (30, 49, .7), (31.5, 45, .8)]
    for beat_pos, m, v in notes:
        place_st(buf, pluck(mtof(m), v, r), beat_pos * 1.0 + 0.01 * r.standard_normal(), pan=0.15 * r.uniform(-1, 1))
        if r.uniform() < 0.35:  # occasional octave ghost-pluck
            place_st(buf, pluck(mtof(m + 12), v * 0.25, r), beat_pos + 0.5, pan=0.4)
    # drone: D2 + A2 soft saw-ish stacks, frequencies snapped to whole cycles in 32 s
    drone = np.zeros_like(t)
    for base, a in [(mtof(38), 1.0), (mtof(38) * 1.003, 0.7), (mtof(45), 0.5)]:
        for k in range(1, 9):
            drone += a * (k ** -1.6) * np.sin(TAU * loopf(base * k, L) * t + k)
    breathe = 0.6 + 0.25 * np.sin(TAU * t / 16.0) + 0.15 * np.sin(TAU * t / 32.0 + 1.0)
    buf += 0.06 * drone * breathe
    # glassy tension tones (swell in/out), at bar 3 and bar 7
    for t0, m in [(8.0, 81), (24.0, 82)]:
        d = 3.5
        tt = tvec(d, MSR)
        g = np.sin(TAU * mtof(m) * tt) + 0.3 * np.sin(TAU * mtof(m) * 2.001 * tt)
        g *= np.sin(np.pi * tt / d) ** 2 * (1 + 0.1 * np.sin(TAU * 5 * tt))
        place_st(buf, 0.05 * g, t0, pan=0.5)
    # soft heartbeat-like low pulse every 2 bars
    for t0 in np.arange(0, L, 8.0):
        th = tvec(0.5, MSR)
        p = np.sin(phase(48 * (1 + 0.5 * np.exp(-th / 0.03)), MSR)) * np.exp(-th / 0.12)
        place_st(buf, 0.25 * attack_ramp(p, 0.005, MSR), t0)
    return circ_reverb(buf, 2.6, 0.4, seed=311)


def tuba(f, d, vel):
    """Oom: brassy additive tone that starts bright and darkens."""
    t = tvec(d + 0.05, MSR)
    f_t = f * (1 - 0.03 * np.exp(-t / 0.02))
    ph = phase(f_t, MSR)
    x = np.zeros(len(t))
    for k in range(1, 14):
        x += k ** -1.1 * np.exp(-(k - 1) * (0.3 + 4.0 * t)) * np.sin(k * ph)
    env = curve([(0, 0), (0.012, 1), (d * 0.6, 0.7), (d, 0.5), (d + 0.05, 0)], t)
    return vel * x * env


def accordion(ms, d, vel):
    """Pah: accordion-like chord, two detuned reeds per note."""
    t = tvec(d + 0.03, MSR)
    x = np.zeros(len(t))
    for m in ms:
        for det in (0.997, 1.003):
            x += harmonic_osc(np.full(len(t), mtof(m) * det), lambda k: (1.0 / k) * np.exp(-k / 10.0),
                              sr=MSR, kmax=30)
    env = curve([(0, 0), (0.008, 1), (d, 0.8), (d + 0.03, 0)], t)
    return vel * x * env / len(ms)


def clarinet(f, d, vel):
    """Staccato clarinet-ish lead (odd harmonics) with a little vibrato."""
    t = tvec(d + 0.03, MSR)
    ff = np.full(len(t), f) * (1 + 0.006 * np.sin(TAU * 5.5 * t))
    x = harmonic_osc(ff, lambda k: (1.0 / k) if k % 2 else 0.12 / k, sr=MSR, kmax=24)
    env = curve([(0, 0), (0.01, 1), (d, 0.75), (d + 0.03, 0)], t)
    return vel * x * env


def kick(r):
    t = tvec(0.2, MSR)
    x = np.sin(phase(50 + 90 * np.exp(-t / 0.025), MSR)) * np.exp(-t / 0.08)
    return attack_ramp(x, 0.001, MSR)


def snare(r):
    d = 0.18
    t = tvec(d, MSR)
    x = 0.7 * noise_hit(d, r_mul(r_bp(2500, 2.5), r_hp(800)), 0.05, r, sr=MSR)
    x += 0.5 * np.sin(TAU * 190 * t) * np.exp(-t / 0.03)
    return x


def hat(r, amp):
    return amp * noise_hit(0.06, r_hp(7000, 2), 0.012, r, sr=MSR)


def chase_theme_loop():
    """Frantic comedic polka chase in D minor, 160 bpm 4/4, 8 bars = 12 s:
    tuba oom, accordion pah, staccato clarinet, xylophone, snare/kick/hats."""
    r = rng(320)
    beat = 60.0 / 160.0
    e8 = beat / 2
    bar = 4 * beat
    L = 8 * bar
    buf = np.zeros((2, nsamp(L, MSR)))
    chords = ["Dm", "Dm", "A7", "Dm", "Gm", "Dm", "A7", "A7"]
    bass = {"Dm": (38, 45), "A7": (45, 40), "Gm": (43, 38)}
    pah = {"Dm": (62, 65, 69), "A7": (61, 64, 67), "Gm": (62, 67, 70)}
    mel = [[74, 77, 81, 77, 74, 77, 81, 86], [85, 86, 81, 77, 76, 77, 74, -1],
           [76, 79, 81, 85, 88, 85, 81, 79], [77, 76, 74, 73, 74, -1, 74, -1],
           [79, 82, 86, 82, 79, 82, 86, 91], [89, 88, 86, 81, 77, 81, 86, -1],
           [88, 86, 85, 83, 81, 79, 77, 76], [73, 74, 76, 77, 79, 80, 81, -1]]
    k_s, s_s = kick(r), snare(r)
    for b in range(8):
        t0 = b * bar
        c = chords[b]
        for i, bt in enumerate((0, 2)):
            place_st(buf, tuba(mtof(bass[c][i]), 0.22, 0.9), t0 + bt * beat)
            place_st(buf, k_s, t0 + bt * beat, gain=0.7)
        for bt in (1, 3):
            place_st(buf, accordion(pah[c], 0.13, 0.55), t0 + bt * beat, pan=-0.35)
            place_st(buf, s_s, t0 + bt * beat, gain=0.35)
        for j in range(8):
            place_st(buf, hat(r, 0.12 if j % 2 else 0.06), t0 + j * e8, pan=0.4)
            m = mel[b][j]
            if m > 0:
                place_st(buf, clarinet(mtof(m), e8 * 0.62, 0.5), t0 + j * e8, pan=0.25)
                if j % 2 == 0:
                    place_st(buf, xylo(mtof(m + 12), 0.18, 0.3, MSR), t0 + j * e8, pan=-0.45)
        if b in (1, 3, 5):
            place_st(buf, woodblock(0.35, 1100, MSR), t0 + 7 * e8, pan=0.3)
    crash = noise_hit(1.2, r_hp(5000, 2), 0.35, r, sr=MSR)
    place_st(buf, crash, 0.0, gain=0.12, pan=-0.2)
    return circ_reverb(buf, 1.0, 0.15, seed=321)


# =============================================================================
# 7. Registry, rendering, manifest
# =============================================================================

# (relative file, generator, loop?, target peak dBFS, description)
# Music targets -1.5 dBFS so the decoded Vorbis peak stays under -1 dBFS.
# Intentionally quiet sounds (sneak steps, mumbles, ambience, hums) are
# normalized lower so they sit under the mix without extra bus gain.
REGISTRY = [
    *[(f"sfx/footstep_{i}.wav", (lambda s=s: footstep(s)), False, -1.0,
       f"Normal footstep on wooden floor (variant {i})") for i, s in ((1, 1), (2, 2), (3, 3))],
    *[(f"sfx/footstep_soft_{i}.wav", (lambda s=s: footstep_soft(s)), False, -7.0,
       f"Sneaking footstep, quiet and muffled (variant {i})") for i, s in ((1, 11), (2, 12), (3, 13))],
    *[(f"sfx/creak_{i}.wav", (lambda i=i: creak(i)), False, -1.0,
       f"Loud groany wooden floorboard creak (variant {i})") for i in (1, 2, 3)],
    ("sfx/door_open.wav", door_open, False, -1.0, "Door latch + creaky hinge opening"),
    ("sfx/door_close.wav", door_close, False, -1.0, "Door closing, soft wooden thud"),
    ("sfx/door_slam.wav", door_slam, False, -1.0, "Loud door slam"),
    ("sfx/fridge_open.wav", fridge_open, False, -1.0, "Fridge seal pop + bottles rattling"),
    ("sfx/fridge_close.wav", fridge_close, False, -1.0, "Fridge door seal thump"),
    ("sfx/fridge_hum_loop.wav", fridge_hum_loop, True, -3.0, "Fridge compressor hum with light rattle (loop)"),
    ("sfx/cookie_jar.wav", cookie_jar, False, -1.0, "Ceramic cookie-jar lid clink and wobble"),
    ("sfx/crunch.wav", crunch, False, -1.0, "Cookie munch crunch"),
    ("sfx/microwave_start.wav", microwave_start, False, -1.0, "Microwave door click + motor spin-up"),
    ("sfx/microwave_hum_loop.wav", microwave_hum_loop, True, -3.0, "Microwave running hum (loop)"),
    ("sfx/microwave_beep.wav", microwave_beep, False, -1.0, "Three loud piercing microwave beeps (fail sound)"),
    ("sfx/microwave_stop.wav", microwave_stop, False, -1.0, "Microwave stop button + door click"),
    ("sfx/phone_ring.wav", phone_ring, False, -1.0, "Original silly cheerful-annoying ringtone melody"),
    ("sfx/phone_buzz.wav", phone_buzz, False, -1.0, "Phone vibrating on a wooden nightstand"),
    ("sfx/pickup.wav", pickup, False, -1.0, "Item pickup bloop"),
    ("sfx/hide_enter.wav", hide_enter, False, -1.0, "Clothes/fabric rustle when hiding"),
    ("sfx/hide_exit.wav", hide_exit, False, -1.0, "Fabric rustle + small creak when leaving a hiding spot"),
    ("sfx/clock_tick_loop.wav", clock_tick_loop, True, -1.0, "Grandfather clock tick-tock (loop)"),
    ("sfx/ambience_loop.wav", ambience_loop, True, -6.0, "Quiet night house ambience: soft wind, distant settling (loop)"),
    ("sfx/heartbeat_loop.wav", heartbeat_loop, True, -1.0, "Heartbeat, two lub-dubs at 75 bpm (loop)"),
    ("sfx/ui_click.wav", ui_click, False, -1.0, "UI tap"),
    ("sfx/ui_back.wav", ui_back, False, -1.0, "UI back tap (lower)"),
    ("sfx/objective_complete.wav", objective_complete, False, -1.0, "Satisfying objective ding"),
    ("sfx/round_complete.wav", round_complete, False, -1.0, "Cheerful goofy round-complete jingle"),
    ("sfx/caught_sting.wav", caught_sting, False, -1.0, "Comedic horror stinger: dissonant hit + slide-whistle womp"),
    ("sfx/splash_jingle.wav", splash_jingle, False, -1.0, "Goofy Ridiculous Interactive logo jingle"),
    ("voice/grandma_snore_loop.wav", grandma_snore_loop, True, -3.0, "Grandma snoring: rumbly inhale + whistly exhale (loop)"),
    *[(f"voice/grandma_mumble_{i}.wav", (lambda i=i: grandma_mumble(i)), False, -5.0,
       f"Grandma sleep-talking gibberish mumble (variant {i})") for i in (1, 2, 3)],
    ("voice/grandma_hmm.wav", grandma_hmm, False, -1.0, "Grandma suspicious rising 'hmm?'"),
    *[(f"voice/grandma_grumble_{i}.wav", (lambda i=i: grandma_grumble(i)), False, -1.0,
       f"Grandma irritated gibberish grumble (variant {i})") for i in (1, 2)],
    *[(f"voice/grandma_shout_{i}.wav", (lambda i=i: grandma_shout(i)), False, -1.0,
       f"Grandma angry/excited gibberish yell (variant {i})") for i in (1, 2, 3)],
    ("voice/grandma_laugh.wav", grandma_laugh, False, -1.0, "Grandma triumphant cackle"),
    ("voice/grandma_yawn.wav", grandma_yawn, False, -1.0, "Grandma long yawn"),
    ("voice/grandma_toot.wav", grandma_toot, False, -2.0, "Cartoonish polite toot (sleeping gag)"),
    ("voice/grandma_sniff.wav", grandma_sniff, False, -1.0, "Grandma suspicious sniffing (3 sniffs)"),
    ("music/menu_theme_loop.ogg", menu_theme_loop, True, -1.5,
     "Menu: creepy-cute music-box waltz in A minor, 3/4 @ 120 bpm, 16 bars (loop)"),
    ("music/house_theme_loop.ogg", house_theme_loop, True, -4.0,
     "Gameplay: sparse tense sneaking music, pizzicato over low drone, 60 bpm, 8 bars (loop)"),
    ("music/chase_theme_loop.ogg", chase_theme_loop, True, -1.5,
     "Chase: frantic comedic polka in D minor, 160 bpm, 8 bars (loop)"),
]


def write_wav(path, x, sr):
    """16-bit PCM WAV via the stdlib wave module. x: (n,) or (2, n)."""
    pcm = np.clip(np.round(x * 32767.0), -32768, 32767).astype("<i2")
    ch = 1 if x.ndim == 1 else x.shape[0]
    data = pcm.tobytes() if ch == 1 else pcm.T.reshape(-1).tobytes()
    with wave.open(path, "wb") as w:
        w.setnchannels(ch)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes(data)


def write_ogg(path, x, sr):
    """Encode stereo float audio to Ogg Vorbis (q4) with ffmpeg, bit-exact."""
    with tempfile.TemporaryDirectory() as td:
        tmp = os.path.join(td, "tmp.wav")
        write_wav(tmp, x, sr)
        subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-y",
                        "-i", tmp, "-map_metadata", "-1", "-c:a", "libvorbis", "-q:a", "4",
                        "-fflags", "+bitexact", "-flags:a", "+bitexact", path], check=True)


def render(out_dir):
    entries = []
    for rel, fn, loop, peak_db, desc in REGISTRY:
        path = os.path.join(out_dir, rel)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        x = np.asarray(fn(), dtype=np.float64)
        if rel.endswith(".ogg"):
            x = normalize(x, peak_db)
            write_ogg(path, x, MSR)
            dur = x.shape[1] / MSR
        else:
            if not loop:
                x = fade(x, 0.001, 0.008)
            x = normalize(x, peak_db)
            write_wav(path, x, SR)
            dur = len(x) / SR
        entries.append({"file": rel, "duration_s": round(dur, 3), "loop": loop, "description": desc})
        print(f"  {rel:40s} {dur:6.3f}s")
    manifest = {
        "license": ("Original procedural audio for Grandma Heard That! (c) Ridiculous Interactive, "
                    "a Hakmi Capital Group production. Every sound and music loop is original "
                    "procedural synthesis generated by Assets/Audio/tools/synth_audio.py; "
                    "no samples or third-party material are used."),
        "generator": "Assets/Audio/tools/synth_audio.py",
        "formats": {"sfx_voice": "16-bit PCM mono WAV, 22050 Hz",
                    "music": "Ogg Vorbis stereo 44100 Hz (q4)"},
        "files": entries,
    }
    with open(os.path.join(out_dir, "manifest.json"), "w") as fh:
        json.dump(manifest, fh, indent=2)
        fh.write("\n")


def main():
    if len(sys.argv) != 2:
        print(__doc__)
        sys.exit(1)
    out_dir = sys.argv[1]
    os.makedirs(out_dir, exist_ok=True)
    render(out_dir)


if __name__ == "__main__":
    main()
