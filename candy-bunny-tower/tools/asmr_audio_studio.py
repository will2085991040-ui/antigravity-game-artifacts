# /// script
# requires-python = ">=3.11"
# dependencies = [
#   "numpy>=1.26",
#   "scipy>=1.12",
# ]
# ///
"""
Candy Bunny Tower — Physical-Model ASMR & Felt-Piano BGM Audio Studio
=====================================================================
Generates 52 studio-grade 44.1 kHz, 16-bit Stereo WAV audio assets:
  - 12 Healing Cozy BGM loops (20-28s, seamless circular wrap, 12 distinct keys)
  -  8 Physical-Model Stereo ASMR ambient loops (12-14s, seamless circular wrap)
  - 24 Tactile Acoustic Foley SFX clips (0.09-0.82s stereo)
  -  8 Formant-Synthesized Cute Bunny Vocal Chirps (stereo)

All loops use exact frequency-domain periodic noise + circular overlap-add
reverb/note tails for zero click or seam at the loop boundary.
"""

from __future__ import annotations

import math
import os
import sys
import time
import wave
from pathlib import Path
from typing import Any

import numpy as np
from scipy import signal

SR: int = 44100
TAU: float = 2.0 * math.pi

PROJECT_ROOT = Path(__file__).resolve().parent.parent
AUDIO_ROOT = PROJECT_ROOT / "assets" / "audio"
BGM_DIR = AUDIO_ROOT / "bgm"
AMBIENT_DIR = AUDIO_ROOT / "ambient"
SFX_DIR = AUDIO_ROOT / "sfx"
VOICE_DIR = AUDIO_ROOT / "voice"

# ==============================================================================
# NOTE & PITCH UTILITIES
# ==============================================================================

_NOTE_OFFSETS = {
    "C": 0, "C#": 1, "Db": 1, "D": 2, "D#": 3, "Eb": 3,
    "E": 4, "Fb": 4, "E#": 5, "F": 5, "F#": 6, "Gb": 6,
    "G": 7, "G#": 8, "Ab": 8, "A": 9, "A#": 10, "Bb": 10,
    "B": 11, "Cb": 11, "B#": 0,
}


def midi_to_hz(midi: float) -> float:
    return 440.0 * (2.0 ** ((midi - 69.0) / 12.0))


def note_to_midi(name: str) -> int:
    name = name.strip()
    if len(name) >= 3 and name[1] in ("#", "b"):
        pitch, octave = name[:2], int(name[2:])
    else:
        pitch, octave = name[:1], int(name[1:])
    return (octave + 1) * 12 + _NOTE_OFFSETS[pitch]


def note_to_hz(name: str) -> float:
    return midi_to_hz(note_to_midi(name))


def pan_gains(pan: float) -> tuple[float, float]:
    """Constant-power stereo panning, pan in [-1.0, 1.0]."""
    p = max(-1.0, min(1.0, pan))
    angle = (p + 1.0) * 0.25 * math.pi
    return math.cos(angle), math.sin(angle)


# ==============================================================================
# FILTERS, NOISE, MASTERING & SEAMLESS STEREO DSP
# ==============================================================================


def butter_lowpass(x: np.ndarray, cutoff_hz: float, order: int = 2) -> np.ndarray:
    wn = min(0.95, max(0.001, cutoff_hz / (0.5 * SR)))
    sos = signal.butter(order, wn, btype="low", output="sos")
    return signal.sosfilt(sos, x, axis=0)


def butter_highpass(x: np.ndarray, cutoff_hz: float, order: int = 2) -> np.ndarray:
    wn = min(0.95, max(0.0005, cutoff_hz / (0.5 * SR)))
    sos = signal.butter(order, wn, btype="high", output="sos")
    return signal.sosfilt(sos, x, axis=0)


def butter_bandpass(x: np.ndarray, lo_hz: float, hi_hz: float, order: int = 2) -> np.ndarray:
    nyq = 0.5 * SR
    lo = min(0.94, max(0.0008, lo_hz / nyq))
    hi = min(0.96, max(lo + 0.002, hi_hz / nyq))
    sos = signal.butter(order, [lo, hi], btype="band", output="sos")
    return signal.sosfilt(sos, x, axis=0)


def circular_lowpass(stereo: np.ndarray, cutoff_hz: float, order: int = 2) -> np.ndarray:
    """Zero-seam cyclic lowpass filter using pre-warm wraparound."""
    pad = min(stereo.shape[0] - 1, 4096)
    ext = np.concatenate([stereo[-pad:], stereo], axis=0)
    flt = butter_lowpass(ext, cutoff_hz, order=order)
    return flt[pad:]


def circular_highpass(stereo: np.ndarray, cutoff_hz: float, order: int = 2) -> np.ndarray:
    pad = min(stereo.shape[0] - 1, 4096)
    ext = np.concatenate([stereo[-pad:], stereo], axis=0)
    flt = butter_highpass(ext, cutoff_hz, order=order)
    return flt[pad:]


def periodic_colored_noise(
    n_samples: int,
    rng: np.random.Generator,
    slope: float = 1.0,
    lo_hz: float = 35.0,
    hi_hz: float = 12000.0,
) -> np.ndarray:
    """
    Exact frequency-domain periodic colored noise (slope=0 white, 1 pink, 2 brown).
    100% mathematically seamless across the loop boundary (sample N-1 -> 0).
    """
    freqs = np.fft.rfftfreq(n_samples, d=1.0 / SR)
    mag = np.zeros_like(freqs)
    mask = (freqs >= lo_hz) & (freqs <= hi_hz)
    f_active = freqs[mask]
    # Smooth band edges so spectrum has zero ringing
    mag_active = 1.0 / np.power(np.maximum(f_active, 20.0), 0.5 * slope)
    # Soft roll-in and roll-out
    lo_taper = np.clip((f_active - lo_hz) / max(10.0, lo_hz * 0.45), 0.0, 1.0)
    hi_taper = np.clip((hi_hz - f_active) / max(200.0, hi_hz * 0.25), 0.0, 1.0)
    mag[mask] = mag_active * np.sin(0.5 * math.pi * lo_taper) * np.sin(0.5 * math.pi * hi_taper)
    phases = rng.uniform(0.0, TAU, size=freqs.shape)
    spec = mag * np.exp(1j * phases)
    spec[0] = 0.0
    if n_samples % 2 == 0:
        spec[-1] = 0.0
    out = np.fft.irfft(spec, n=n_samples)
    rms = float(np.sqrt(np.mean(out * out)) + 1e-12)
    return out / rms


def stereo_periodic_noise(
    n_samples: int,
    rng: np.random.Generator,
    slope: float = 1.0,
    lo_hz: float = 35.0,
    hi_hz: float = 12000.0,
    width: float = 0.55,
) -> np.ndarray:
    """Natural decorrelated stereo periodic colored noise with controllable M/S width."""
    mid = periodic_colored_noise(n_samples, rng, slope, lo_hz, hi_hz)
    side = periodic_colored_noise(n_samples, rng, slope, max(lo_hz, 120.0), hi_hz)
    l_ch = mid + width * side
    r_ch = mid - width * side
    st = np.stack([l_ch, r_ch], axis=-1)
    rms = float(np.sqrt(np.mean(st * st)) + 1e-12)
    return st / rms


def biquad_peaking(x: np.ndarray, fc: float, q: float, gain_db: float) -> np.ndarray:
    """Audio EQ Cookbook peaking filter."""
    a_lin = 10.0 ** (gain_db / 40.0)
    w0 = TAU * fc / SR
    alpha = math.sin(w0) / (2.0 * q)
    cos_w0 = math.cos(w0)
    b0 = 1.0 + alpha * a_lin
    b1 = -2.0 * cos_w0
    b2 = 1.0 - alpha * a_lin
    a0 = 1.0 + alpha / a_lin
    a1 = -2.0 * cos_w0
    a2 = 1.0 - alpha / a_lin
    b = np.array([b0, b1, b2]) / a0
    a = np.array([1.0, a1 / a0, a2 / a0])
    return signal.lfilter(b, a, x, axis=0)


def biquad_bandpass_resonator(x: np.ndarray, fc: float, q: float) -> np.ndarray:
    """Constant-skirt resonant formant filter (peak gain = Q normalized)."""
    w0 = TAU * min(0.47 * SR, max(30.0, fc)) / SR
    alpha = math.sin(w0) / (2.0 * max(0.4, q))
    cos_w0 = math.cos(w0)
    b0 = alpha
    b1 = 0.0
    b2 = -alpha
    a0 = 1.0 + alpha
    a1 = -2.0 * cos_w0
    a2 = 1.0 - alpha
    b = np.array([b0, b1, b2]) / a0
    a = np.array([1.0, a1 / a0, a2 / a0])
    return signal.lfilter(b, a, x, axis=0)


def biquad_highshelf(x: np.ndarray, fc: float, gain_db: float, slope: float = 0.7) -> np.ndarray:
    a_lin = 10.0 ** (gain_db / 40.0)
    w0 = TAU * fc / SR
    cos_w0 = math.cos(w0)
    sin_w0 = math.sin(w0)
    alpha = sin_w0 / 2.0 * math.sqrt((a_lin + 1.0 / a_lin) * (1.0 / slope - 1.0) + 2.0)
    t_sq = 2.0 * math.sqrt(a_lin) * alpha
    b0 = a_lin * ((a_lin + 1.0) + (a_lin - 1.0) * cos_w0 + t_sq)
    b1 = -2.0 * a_lin * ((a_lin - 1.0) + (a_lin + 1.0) * cos_w0)
    b2 = a_lin * ((a_lin + 1.0) + (a_lin - 1.0) * cos_w0 - t_sq)
    a0 = (a_lin + 1.0) - (a_lin - 1.0) * cos_w0 + t_sq
    a1 = 2.0 * ((a_lin - 1.0) - (a_lin + 1.0) * cos_w0)
    a2 = (a_lin + 1.0) - (a_lin - 1.0) * cos_w0 - t_sq
    return signal.lfilter(np.array([b0, b1, b2]) / a0, np.array([1.0, a1 / a0, a2 / a0]), x, axis=0)


# ==============================================================================
# TRUE STEREO SCHROEDER / FREEVERB HALL REVERB (BLOCK-EXACT IR + FFTCONVOLVE)
# ==============================================================================

_REVERB_IR_CACHE: dict[tuple[float, float, float, float], np.ndarray] = {}


def _damped_comb_ir(n_samples: int, delay: int, feedback: float, damp: float) -> np.ndarray:
    """Exact impulse response of a Freeverb low-pass damped comb filter via block recursion."""
    y = np.zeros(n_samples, dtype=np.float64)
    if delay < n_samples:
        y[delay] = 1.0
    b_lp = np.array([1.0 - damp], dtype=np.float64)
    a_lp = np.array([1.0, -damp], dtype=np.float64)
    zi = np.zeros(1, dtype=np.float64)
    pos = delay
    while pos + delay < n_samples:
        end = min(n_samples, pos + delay)
        src = y[pos:end]
        filt, zi = signal.lfilter(b_lp, a_lp, src, zi=zi)
        dst_start = pos + delay
        dst_end = min(n_samples, dst_start + len(filt))
        y[dst_start:dst_end] += feedback * filt[: dst_end - dst_start]
        pos += delay
    return y


def _allpass_apply(x: np.ndarray, delay: int, gain: float = 0.5) -> np.ndarray:
    """Exact Schroeder allpass filter y[n] = -g*x[n] + x[n-D] + g*y[n-D] via block recursion."""
    n = len(x)
    y = -gain * x
    if delay < n:
        y[delay:] += x[:-delay]
    pos = 0
    while pos + delay < n:
        end = min(n, pos + delay)
        seg = y[pos:end]
        dst_end = min(n, end + delay)
        y[pos + delay : dst_end] += gain * seg[: dst_end - (pos + delay)]
        pos += delay
    return y


def build_freeverb_ir(
    rt_sec: float = 2.6,
    room_size: float = 0.84,
    damp: float = 0.42,
    predelay_ms: float = 16.0,
) -> np.ndarray:
    """Build lush stereo Schroeder/Freeverb impulse response (8 damped combs + 4 allpass)."""
    key = (round(rt_sec, 2), round(room_size, 3), round(damp, 3), round(predelay_ms, 1))
    if key in _REVERB_IR_CACHE:
        return _REVERB_IR_CACHE[key]

    n = int(rt_sec * SR)
    # Classic Freeverb mutually-prime delay lengths at 44.1 kHz
    combs_l = [1116, 1188, 1277, 1356, 1422, 1491, 1557, 1617]
    spread = 23
    combs_r = [d + spread for d in combs_l]
    ap_l = [556, 441, 341, 225]
    ap_r = [d + spread for d in ap_l]

    ir_l = np.zeros(n, dtype=np.float64)
    ir_r = np.zeros(n, dtype=np.float64)
    for dl, dr in zip(combs_l, combs_r):
        ir_l += _damped_comb_ir(n, dl, room_size, damp)
        ir_r += _damped_comb_ir(n, dr, room_size, damp)

    ir_l /= len(combs_l)
    ir_r /= len(combs_r)

    for dl, dr in zip(ap_l, ap_r):
        ir_l = _allpass_apply(ir_l, dl, 0.5)
        ir_r = _allpass_apply(ir_r, dr, 0.5)

    # Warm early reflections (cozy wooden bakery room taps)
    early_taps = [
        (0.0085, 0.28, 0.14), (0.0132, 0.16, 0.26),
        (0.0195, 0.20, 0.12), (0.0268, 0.11, 0.19),
        (0.0340, 0.14, 0.09), (0.0415, 0.08, 0.13),
    ]
    for t_s, gl, gr in early_taps:
        idx = int(t_s * SR)
        if idx < n:
            ir_l[idx] += gl * 0.25
            ir_r[idx] += gr * 0.25

    # Pre-delay shift & warm studio high-cut / low-cut on wet tail
    pd = int(predelay_ms * 0.001 * SR)
    ir = np.stack([ir_l, ir_r], axis=-1)
    if pd > 0 and pd < n:
        ir = np.vstack([np.zeros((pd, 2)), ir[:-pd]])
    ir = butter_highpass(ir, 130.0, order=2)
    ir = butter_lowpass(ir, 5200.0, order=2)

    # Smooth tail fade-out so IR terminates strictly at zero
    fade = min(int(0.25 * SR), n // 4)
    if fade > 8:
        t_f = np.linspace(1.0, 0.0, fade)[:, None]
        ir[-fade:] *= 0.5 * (1.0 - np.cos(math.pi * t_f))

    # Normalize IR energy so wet mix scales predictably
    energy = float(np.sqrt(np.sum(ir * ir) * 0.5) + 1e-12)
    ir /= energy
    _REVERB_IR_CACHE[key] = ir
    return ir


def apply_stereo_reverb(
    stereo: np.ndarray,
    wet: float = 0.28,
    rt_sec: float = 2.6,
    room_size: float = 0.84,
    damp: float = 0.42,
    predelay_ms: float = 16.0,
    circular: bool = True,
) -> np.ndarray:
    """Apply true Stereo Schroeder/Freeverb reverb with optional exact circular loop wrap."""
    ir = build_freeverb_ir(rt_sec, room_size, damp, predelay_ms)
    n = stereo.shape[0]
    wet_l = signal.fftconvolve(stereo[:, 0], ir[:, 0], mode="full")
    wet_r = signal.fftconvolve(stereo[:, 1], ir[:, 1], mode="full")
    # Gentle cross-feed for natural stereo hall cohesion
    wet_lr = signal.fftconvolve(stereo[:, 0], ir[:, 1], mode="full")
    wet_rl = signal.fftconvolve(stereo[:, 1], ir[:, 0], mode="full")
    w_full = np.stack([0.82 * wet_l + 0.18 * wet_rl, 0.82 * wet_r + 0.18 * wet_lr], axis=-1)

    if circular:
        wet_wrapped = np.zeros((n, 2), dtype=np.float64)
        total_w = w_full.shape[0]
        pos = 0
        while pos < total_w:
            chunk = min(n, total_w - pos)
            wet_wrapped[:chunk] += w_full[pos : pos + chunk]
            pos += chunk
        return stereo * (1.0 - wet * 0.35) + wet_wrapped * wet
    else:
        return stereo * (1.0 - wet * 0.30) + w_full[:n] * wet


def apply_stereo_chorus(
    stereo: np.ndarray,
    rate_hz: float = 0.35,
    depth_ms: float = 2.4,
    base_ms: float = 7.5,
    mix: float = 0.18,
    circular: bool = True,
) -> np.ndarray:
    """Lush analog warm stereo chorus with seamless integer-cycle LFO for loops."""
    n = stereo.shape[0]
    dur = n / SR
    if circular:
        # Snap LFO rate to an integer number of cycles across the loop!
        cycles = max(1, round(rate_hz * dur))
        eff_rate = cycles / dur
    else:
        eff_rate = rate_hz

    idx = np.arange(n, dtype=np.float64)
    lfo_l = np.sin(TAU * eff_rate * idx / SR)
    lfo_r = np.cos(TAU * eff_rate * idx / SR)
    delay_l = (base_ms + depth_ms * lfo_l) * 0.001 * SR
    delay_r = (base_ms + depth_ms * lfo_r) * 0.001 * SR

    pos_l = idx - delay_l
    pos_r = idx - delay_r
    if circular:
        pos_l = np.mod(pos_l, n)
        pos_r = np.mod(pos_r, n)
        i0_l = np.floor(pos_l).astype(np.int64)
        f_l = pos_l - i0_l
        i1_l = (i0_l + 1) % n
        ch_l = stereo[i0_l, 0] * (1.0 - f_l) + stereo[i1_l, 0] * f_l

        i0_r = np.floor(pos_r).astype(np.int64)
        f_r = pos_r - i0_r
        i1_r = (i0_r + 1) % n
        ch_r = stereo[i0_r, 1] * (1.0 - f_r) + stereo[i1_r, 1] * f_r
    else:
        pos_l = np.clip(pos_l, 0, n - 1.0001)
        pos_r = np.clip(pos_r, 0, n - 1.0001)
        i0_l = np.floor(pos_l).astype(np.int64)
        f_l = pos_l - i0_l
        ch_l = stereo[i0_l, 0] * (1.0 - f_l) + stereo[i0_l + 1, 0] * f_l

        i0_r = np.floor(pos_r).astype(np.int64)
        f_r = pos_r - i0_r
        ch_r = stereo[i0_r, 1] * (1.0 - f_r) + stereo[i0_r + 1, 1] * f_r

    wet = np.stack([ch_l, ch_r], axis=-1)
    return stereo * (1.0 - 0.35 * mix) + wet * mix


def measure_lufs(stereo: np.ndarray) -> float:
    """ITU-R BS.1770 K-weighted integrated loudness approximation (LUFS)."""
    # Stage 1: +4 dB high-shelf at 1681 Hz; Stage 2: 2nd-order HPF at 38 Hz
    k = biquad_highshelf(stereo, 1681.0, 4.0, slope=0.71)
    k = butter_highpass(k, 38.0, order=2)
    mean_sq = float(np.mean(k[:, 0] ** 2) + np.mean(k[:, 1] ** 2))
    if mean_sq < 1e-14:
        return -90.0
    return -0.691 + 10.0 * math.log10(mean_sq)


def master_stereo(
    stereo: np.ndarray,
    target_lufs: float = -14.0,
    peak_ceiling_db: float = -3.0,
    warm_drive: float = 1.12,
    circular: bool = True,
    lowpass_hz: float | None = None,
) -> np.ndarray:
    """Warm analog mastering chain: DC block -> optional warmth LP -> LUFS norm -> soft limiter."""
    x = stereo.astype(np.float64, copy=True)
    if circular:
        x = circular_highpass(x, 22.0, order=2)
        if lowpass_hz is not None:
            x = circular_lowpass(x, lowpass_hz, order=2)
    else:
        x = butter_highpass(x, 22.0, order=2)
        if lowpass_hz is not None:
            x = butter_lowpass(x, lowpass_hz, order=2)

    # Remove tiny DC residual
    x -= np.mean(x, axis=0, keepdims=True)

    # Subtle warm tape soft saturation (unity gain at zero: tanh(d*x)/d)
    if warm_drive > 1.001:
        peak_pre = float(np.max(np.abs(x)) + 1e-9)
        norm_x = x / peak_pre
        x = (np.tanh(warm_drive * norm_x) / warm_drive) * peak_pre

    # Measure LUFS and gain-stage accurately to target
    cur_lufs = measure_lufs(x)
    gain_db = max(-24.0, min(28.0, target_lufs - cur_lufs))
    x *= 10.0 ** (gain_db / 20.0)

    # Smooth soft-knee ceiling limiter so peaks never exceed ceiling & zero harsh clipping
    ceiling = 10.0 ** (peak_ceiling_db / 20.0)
    peak = float(np.max(np.abs(x)))
    if peak > ceiling:
        # Soft-knee compress above 0.80 * ceiling, then safety scale if needed
        knee = ceiling * 0.80
        abs_x = np.abs(x)
        over = np.maximum(0.0, abs_x - knee)
        headroom = ceiling - knee
        compressed = knee + headroom * np.tanh(over / max(1e-6, headroom))
        x = np.sign(x) * np.where(abs_x > knee, compressed, abs_x)
        peak2 = float(np.max(np.abs(x)))
        if peak2 > ceiling:
            x *= ceiling / peak2

    if not circular:
        # Micro fade-in/out on one-shots to guarantee click-free start/end
        fi = min(int(0.002 * SR), x.shape[0] // 8)
        fo = min(int(0.012 * SR), x.shape[0] // 4)
        if fi > 1:
            x[:fi] *= np.linspace(0.0, 1.0, fi)[:, None]
        if fo > 1:
            x[-fo:] *= np.linspace(1.0, 0.0, fo)[:, None]

    return x


def write_wav_stereo(path: Path, stereo: np.ndarray) -> dict[str, Any]:
    path.parent.mkdir(parents=True, exist_ok=True)
    if not np.all(np.isfinite(stereo)):
        raise ValueError(f"Non-finite samples detected for {path.name}")
    peak = float(np.max(np.abs(stereo)))
    if peak >= 0.99:
        stereo = stereo * (0.95 / peak)
        peak = float(np.max(np.abs(stereo)))

    pcm = np.clip(np.round(stereo * 32767.0), -32768, 32767).astype("<i2")
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(2)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(pcm.tobytes())

    dur = stereo.shape[0] / SR
    lufs = measure_lufs(stereo)
    seam = float(np.max(np.abs(stereo[0] - stereo[-1])))
    return {
        "path": path,
        "dur": dur,
        "peak": peak,
        "lufs": lufs,
        "seam": seam,
        "bytes": path.stat().st_size,
    }


def mix_add_circular(buf: np.ndarray, mono_or_stereo: np.ndarray, start_idx: int, pan: float = 0.0) -> None:
    """Overlap-add a rendered sound into a circular stereo buffer (seamless wraparound)."""
    n_total = buf.shape[0]
    m = mono_or_stereo.shape[0]
    if mono_or_stereo.ndim == 1:
        gl, gr = pan_gains(pan)
        src = np.stack([mono_or_stereo * gl, mono_or_stereo * gr], axis=-1)
    else:
        src = mono_or_stereo

    start = start_idx % n_total
    pos = 0
    while pos < m:
        dst = (start + pos) % n_total
        chunk = min(m - pos, n_total - dst)
        buf[dst : dst + chunk] += src[pos : pos + chunk]
        pos += chunk


def mix_add_linear(buf: np.ndarray, mono_or_stereo: np.ndarray, start_idx: int, pan: float = 0.0) -> None:
    n_total = buf.shape[0]
    if start_idx >= n_total:
        return
    m = min(mono_or_stereo.shape[0], n_total - start_idx)
    if m <= 0:
        return
    if mono_or_stereo.ndim == 1:
        gl, gr = pan_gains(pan)
        buf[start_idx : start_idx + m, 0] += mono_or_stereo[:m] * gl
        buf[start_idx : start_idx + m, 1] += mono_or_stereo[:m] * gr
    else:
        buf[start_idx : start_idx + m] += mono_or_stereo[:m]


# ==============================================================================
# PHYSICAL-MODEL ACOUSTIC INSTRUMENTS
# ==============================================================================


def render_felt_piano_note(
    freq: float,
    dur: float,
    vel: float,
    rng: np.random.Generator,
    warmth: float = 1.0,
) -> np.ndarray:
    """
    Physically modeled Warm Felt Piano:
    - Soft felt-hammer noise transient + wooden key-bed knock
    - Slightly stretched upright-piano partials (k=1..7) with frequency-dependent felt damping
    - Dual-string unison micro-detuning for natural acoustic bloom
    """
    release_tail = min(1.35, max(0.45, 0.95 * (260.0 / max(100.0, freq)) ** 0.35))
    total_dur = dur + release_tail
    n = int(total_dur * SR)
    t = np.arange(n, dtype=np.float64) / SR

    # Upright felt piano inharmonicity coefficient B scales gently with pitch
    b_inharm = 0.00016 + 0.00008 * min(3.0, freq / 440.0)
    # Soft felt hammer attack (~11-18ms)
    atk = 0.011 + 0.007 * (1.0 - min(1.0, vel))
    atk_env = 1.0 - np.exp(-t / max(0.002, atk * 0.45))

    # Release damper when key lifts at `dur`
    rel_env = np.ones(n, dtype=np.float64)
    rel_idx = int(dur * SR)
    if rel_idx < n:
        t_rel = t[rel_idx:] - dur
        rel_env[rel_idx:] = np.exp(-t_rel / (0.28 * release_tail))

    # Partial amplitudes shaped by velocity & felt warmth (soft felt dampens high harmonics)
    bright = (0.65 + 0.45 * vel) / max(0.65, warmth)
    partial_weights = [1.00, 0.44 * bright, 0.19 * bright, 0.085 * bright, 0.038 * bright, 0.016 * bright, 0.007 * bright]
    base_decay = 1.15 + 1.45 * (261.63 / max(80.0, freq)) ** 0.55

    sig = np.zeros(n, dtype=np.float64)
    for k, w in enumerate(partial_weights, start=1):
        fk = k * freq * math.sqrt(1.0 + b_inharm * k * k)
        if fk > 0.42 * SR or w < 0.003:
            continue
        # Higher partials decay much faster under a felt strip
        tau_k = base_decay / (1.0 + 0.72 * ((k - 1) ** 1.38) * warmth)
        env_k = np.exp(-t / max(0.06, tau_k))
        # Dual unison strings subtly detuned (~0.45 cents)
        detune = 1.0 + (0.00026 if k <= 3 else 0.00038)
        ph0 = rng.uniform(0.0, TAU)
        ph1 = rng.uniform(0.0, TAU)
        if k <= 4:
            wave_k = 0.56 * np.sin(TAU * fk * t + ph0) + 0.44 * np.sin(TAU * fk * detune * t + ph1)
        else:
            wave_k = np.sin(TAU * fk * t + ph0)
        sig += w * env_k * wave_k

    sig *= atk_env * rel_env

    # Soft felt hammer thump & gentle air brush (first ~25ms)
    h_n = min(n, int(0.032 * SR))
    if h_n > 16:
        ht = np.arange(h_n, dtype=np.float64) / SR
        h_noise = rng.standard_normal(h_n)
        h_noise = butter_bandpass(h_noise, 320.0, 1650.0, order=2)
        h_env = np.sin(math.pi * np.minimum(1.0, ht / 0.006)) * np.exp(-ht / 0.0075)
        key_thump = np.sin(TAU * (155.0 + 0.12 * freq) * ht) * np.exp(-ht / 0.009)
        sig[:h_n] += (0.14 * h_noise * h_env + 0.065 * key_thump) * (0.45 + 0.55 * vel)

    # Smooth fade-out at tail end
    fo = min(int(0.04 * SR), n // 4)
    if fo > 4:
        sig[-fo:] *= np.linspace(1.0, 0.0, fo)

    return sig * vel * 0.24


def render_karplus_strong_note(
    freq: float,
    dur: float,
    vel: float,
    rng: np.random.Generator,
    mode: str = "guitar",
) -> np.ndarray:
    """
    True Karplus-Strong physical waveguide plucked string:
    - Fractional-delay allpass tuning for exact concert pitch
    - Finger-flesh pluck shaping (pluck-position comb + soft nylon lowpass)
    - Vectorized period-block waveguide feedback loop
    - Acoustic guitar body resonance EQ (A0/T1/bridge formants) or airy Harp EQ
    """
    tail = 0.95 if mode == "guitar" else 1.55
    n = int((dur + tail) * SR)
    period_f = SR / max(55.0, freq)
    p_int = max(2, int(math.floor(period_f - 0.5)))
    frac = period_f - p_int - 0.5  # 0.5 accounts for 2-tap averaging delay
    # 1st-order allpass coefficient for exact fractional tuning
    ap_c = (1.0 - frac) / (1.0 + frac)

    # Finger-plucked excitation buffer of length p_int
    exc = rng.standard_normal(p_int)
    # Soft finger flesh lowpass on initial pluck
    exc_cut = (2600.0 + 1800.0 * vel) if mode == "guitar" else (4200.0 + 2000.0 * vel)
    exc = butter_lowpass(np.tile(exc, 3), exc_cut, order=2)[p_int : 2 * p_int]
    # Pluck-position comb filter (beta ~ 0.21 for warm soundhole fingerpicking)
    beta = 0.21 if mode == "guitar" else 0.16
    p_comb = max(1, int(round(beta * p_int)))
    exc = exc - 0.72 * np.roll(exc, p_comb)
    exc -= np.mean(exc)
    exc /= float(np.sqrt(np.mean(exc * exc)) + 1e-9)

    # Decay factor rho calibrated to pitch & instrument
    if mode == "guitar":
        rt60 = 2.2 * (220.0 / max(80.0, freq)) ** 0.32
        blend = 0.52  # warm nylon 2-tap damping
    else:
        rt60 = 3.2 * (330.0 / max(100.0, freq)) ** 0.28
        blend = 0.34  # brighter harp sustain
    rho = 10.0 ** (-3.0 * period_f / (rt60 * SR))
    rho = min(0.9992, max(0.965, rho))

    out = np.zeros(n, dtype=np.float64)
    out[:p_int] = exc

    # Block-vectorized waveguide propagation (p_int samples per step!)
    b_avg = np.array([1.0 - blend, blend], dtype=np.float64) * rho
    a_avg = np.array([1.0], dtype=np.float64)
    b_ap = np.array([ap_c, 1.0], dtype=np.float64)
    a_ap = np.array([1.0, ap_c], dtype=np.float64)
    zi_avg = np.zeros(1, dtype=np.float64)
    zi_ap = np.zeros(1, dtype=np.float64)

    pos = 0
    while pos + p_int < n:
        end = min(n, pos + p_int)
        src = out[pos:end]
        flt, zi_avg = signal.lfilter(b_avg, a_avg, src, zi=zi_avg)
        flt, zi_ap = signal.lfilter(b_ap, a_ap, flt, zi=zi_ap)
        dst_end = min(n, end + p_int)
        out[pos + p_int : dst_end] = flt[: dst_end - (pos + p_int)]
        pos += p_int

    # Soft finger attack (4ms) & natural release damping after `dur`
    t = np.arange(n, dtype=np.float64) / SR
    atk_n = min(n, int(0.0045 * SR))
    if atk_n > 2:
        out[:atk_n] *= np.sin(0.5 * math.pi * np.linspace(0.0, 1.0, atk_n))
    rel_idx = int(dur * SR)
    if rel_idx < n:
        t_rel = t[rel_idx:] - dur
        out[rel_idx:] *= np.exp(-t_rel / (0.38 if mode == "guitar" else 0.65))

    # Acoustic guitar wooden body resonance EQ or harp sparkle EQ
    if mode == "guitar":
        out = biquad_peaking(out, 108.0, 2.2, 3.2)   # Helmholtz air resonance A0
        out = biquad_peaking(out, 218.0, 2.6, 3.8)   # Cedar/spruce top plate T1
        out = biquad_peaking(out, 450.0, 1.8, 1.8)   # Warm wooden body
        out = butter_lowpass(out, 3600.0, order=2)
    else:
        out = biquad_peaking(out, 260.0, 1.4, 2.0)
        out = butter_lowpass(out, 5800.0, order=2)

    fo = min(int(0.03 * SR), n // 4)
    if fo > 4:
        out[-fo:] *= np.linspace(1.0, 0.0, fo)

    return out * vel * (0.28 if mode == "guitar" else 0.24)


def render_celesta_note(
    freq: float,
    dur: float,
    vel: float,
    rng: np.random.Generator,
    musicbox: bool = False,
) -> np.ndarray:
    """Crystalline warm Celesta / Music Box with soft wooden mallet transient."""
    total_dur = max(dur + 0.65, 1.25)
    n = int(total_dur * SR)
    t = np.arange(n, dtype=np.float64) / SR

    # Soft mallet transient (wood felt click)
    sig = np.zeros(n, dtype=np.float64)
    m_n = min(n, int(0.014 * SR))
    if m_n > 8:
        mt = np.arange(m_n, dtype=np.float64) / SR
        mn = butter_bandpass(rng.standard_normal(m_n), 1400.0, 3800.0, order=2)
        sig[:m_n] += 0.11 * mn * np.exp(-mt / 0.0028)

    if musicbox:
        partials = [(1.0, 1.0, 0.78), (2.001, 0.22, 0.34), (2.997, 0.09, 0.18), (5.41, 0.045, 0.09)]
    else:
        partials = [(1.0, 1.0, 0.95), (2.0, 0.18, 0.42), (3.002, 0.065, 0.22), (4.01, 0.025, 0.12)]

    atk = 1.0 - np.exp(-t / 0.0026)
    for ratio, amp, decay_s in partials:
        fk = freq * ratio
        if fk > 0.42 * SR:
            continue
        ph = rng.uniform(0.0, TAU)
        # Tiny crystalline shimmer beat
        if ratio == 1.0:
            w = 0.55 * np.sin(TAU * fk * t + ph) + 0.45 * np.sin(TAU * (fk + 0.35) * t + ph + 0.4)
        else:
            w = np.sin(TAU * fk * t + ph)
        sig += amp * np.exp(-t / decay_s) * w

    sig *= atk
    sig = butter_lowpass(sig, 5800.0 if musicbox else 4600.0, order=2)
    fo = min(int(0.04 * SR), n // 4)
    if fo > 4:
        sig[-fo:] *= np.linspace(1.0, 0.0, fo)
    return sig * vel * 0.20


def render_marimba_note(freq: float, dur: float, vel: float, rng: np.random.Generator) -> np.ndarray:
    """Warm rosewood marimba with yarn mallet attack & tuned 4x bar harmonic."""
    total_dur = max(dur + 0.25, 0.65)
    n = int(total_dur * SR)
    t = np.arange(n, dtype=np.float64) / SR

    atk = 1.0 - np.exp(-t / 0.0022)
    f0 = freq
    sig = (
        1.00 * np.exp(-t / 0.24) * np.sin(TAU * f0 * t)
        + 0.26 * np.exp(-t / 0.055) * np.sin(TAU * (f0 * 3.99) * t + 0.3)
        + 0.07 * np.exp(-t / 0.022) * np.sin(TAU * (f0 * 9.2) * t)
    )
    # Soft yarn mallet knock
    k_n = min(n, int(0.015 * SR))
    if k_n > 8:
        kt = np.arange(k_n, dtype=np.float64) / SR
        kn = butter_bandpass(rng.standard_normal(k_n), 450.0, 1800.0, order=2)
        sig[:k_n] += 0.24 * kn * np.exp(-kt / 0.0032)

    sig *= atk
    sig = butter_lowpass(sig, 3400.0, order=2)
    fo = min(int(0.025 * SR), n // 4)
    if fo > 4:
        sig[-fo:] *= np.linspace(1.0, 0.0, fo)
    return sig * vel * 0.28


def render_warm_bass_note(freq: float, dur: float, vel: float, rng: np.random.Generator) -> np.ndarray:
    """Round acoustic upright / soft felt bass root."""
    total_dur = dur + 0.45
    n = int(total_dur * SR)
    t = np.arange(n, dtype=np.float64) / SR
    atk = 1.0 - np.exp(-t / 0.016)
    rel = np.ones(n, dtype=np.float64)
    rel_idx = int(dur * SR)
    if rel_idx < n:
        rel[rel_idx:] = np.exp(-(t[rel_idx:] - dur) / 0.16)
    sig = (
        0.84 * np.exp(-t / 1.45) * np.sin(TAU * freq * t)
        + 0.24 * np.exp(-t / 0.42) * np.sin(TAU * 2.0 * freq * t + 0.2)
        + 0.07 * np.exp(-t / 0.14) * np.sin(TAU * 3.0 * freq * t)
    )
    # Soft finger pluck body thump
    p_n = min(n, int(0.025 * SR))
    if p_n > 8:
        pt = np.arange(p_n, dtype=np.float64) / SR
        pn = butter_bandpass(rng.standard_normal(p_n), 140.0, 620.0, order=2)
        sig[:p_n] += 0.10 * pn * np.exp(-pt / 0.007)
    sig *= atk * rel
    sig = butter_lowpass(sig, 680.0, order=2)
    fo = min(int(0.03 * SR), n // 4)
    if fo > 4:
        sig[-fo:] *= np.linspace(1.0, 0.0, fo)
    return sig * vel * 0.26


def render_soft_shaker(vel: float, rng: np.random.Generator) -> np.ndarray:
    n = int(0.065 * SR)
    t = np.arange(n, dtype=np.float64) / SR
    env = np.sin(math.pi * t / 0.065) ** 1.4 * np.exp(-t / 0.028)
    ns = butter_bandpass(rng.standard_normal(n), 3200.0, 7600.0, order=2)
    return ns * env * vel * 0.065


def render_soft_rim(vel: float, rng: np.random.Generator) -> np.ndarray:
    n = int(0.045 * SR)
    t = np.arange(n, dtype=np.float64) / SR
    tone = np.sin(TAU * 860.0 * t) * np.exp(-t / 0.008) + 0.45 * np.sin(TAU * 1680.0 * t) * np.exp(-t / 0.004)
    ns = butter_bandpass(rng.standard_normal(n), 700.0, 2600.0, order=2) * np.exp(-t / 0.005)
    return (0.65 * tone + 0.35 * ns) * vel * 0.10


# ==============================================================================
# PART 1: 12 HEALING COZY BGM TRACKS (ALL 12 KEYS, SEAMLESS 20-28s LOOPS)
# ==============================================================================

# Scale degree helpers: semitone intervals for Major scale
_MAJ_SCALE = [0, 2, 4, 5, 7, 9, 11]


def deg_midi(root_midi: int, degree: int, oct_shift: int = 0, acc: int = 0) -> int:
    """1-based diatonic degree (e.g. 1..7, 9=2+oct) relative to root_midi."""
    d0 = degree - 1
    extra_oct, idx = divmod(d0, 7)
    return root_midi + (extra_oct + oct_shift) * 12 + _MAJ_SCALE[idx] + acc


def build_bgm_specs() -> list[dict[str, Any]]:
    """
    12 distinct healing cozy BGM compositions spanning all 12 major keys:
      6 core Jukebox tracks + 6 seasonal/room moods.
    """
    return [
        # 1. morning_sugar — C Major (78 BPM, 4/4, 8 bars = 24.62s)
        {
            "id": "morning_sugar",
            "seed": 10101,
            "root": note_to_midi("C4"),
            "bpm": 78.0,
            "meter": 4,
            "bars": 8,
            "lead": "celesta_mb",
            "arp": "guitar",
            "style": "morning_waltz_pop",
            "reverb": (0.30, 2.7, 0.84, 0.44),
            "lp": 3200.0,
            "chords": [
                # (bass_deg, [chord_degrees_from_root], acc_map)
                (1, [1, 3, 5, 7, 9]),     # Cmaj9
                (6, [6, 8, 10, 12, 14]),  # Am9
                (4, [4, 6, 8, 10, 12]),   # Fmaj9
                (5, [5, 7, 9, 10, 13]),   # G6/9
                (3, [3, 5, 7, 9, 11]),    # Em9
                (6, [6, 8, 10, 12, 14]),  # Am9
                (2, [2, 4, 6, 8, 10]),    # Dm9
                (5, [5, 8, 9, 11, 13]),   # G13sus4
            ],
            "melody": [
                # (beat_pos, degree, dur_beats, vel)
                (0.0, 8, 1.0, 0.80), (1.0, 9, 0.5, 0.72), (1.5, 10, 1.5, 0.86), (3.0, 12, 1.0, 0.82),
                (4.0, 10, 1.5, 0.78), (5.5, 9, 0.5, 0.70), (6.0, 8, 1.0, 0.76), (7.0, 6, 1.0, 0.72),
                (8.0, 8, 1.0, 0.80), (9.0, 10, 1.0, 0.84), (10.0, 9, 1.5, 0.78), (11.5, 8, 0.5, 0.70),
                (12.0, 7, 1.0, 0.74), (13.0, 9, 1.0, 0.80), (14.0, 10, 1.0, 0.82), (15.0, 9, 1.0, 0.74),
                (16.0, 10, 1.0, 0.84), (17.0, 12, 1.0, 0.88), (18.0, 13, 1.0, 0.86), (19.0, 12, 1.0, 0.80),
                (20.0, 10, 1.5, 0.82), (21.5, 9, 0.5, 0.74), (22.0, 8, 1.5, 0.78), (23.5, 6, 0.5, 0.70),
                (24.0, 8, 1.0, 0.80), (25.0, 9, 0.5, 0.76), (25.5, 10, 1.5, 0.84), (27.0, 12, 1.0, 0.82),
                (28.0, 9, 1.5, 0.78), (29.5, 8, 0.5, 0.72), (30.0, 9, 2.0, 0.74),
            ],
        },
        # 2. sunny_meadow — G Major (92 BPM, 4/4, 8 bars = 20.87s)
        {
            "id": "sunny_meadow",
            "seed": 10202,
            "root": note_to_midi("G3"),
            "bpm": 92.0,
            "meter": 4,
            "bars": 8,
            "lead": "marimba",
            "arp": "guitar",
            "style": "meadow_stroll",
            "reverb": (0.24, 2.2, 0.80, 0.38),
            "lp": 3600.0,
            "chords": [
                (1, [1, 3, 5, 7, 9]),
                (6, [6, 8, 10, 12, 14]),
                (4, [4, 6, 8, 10, 12]),
                (5, [5, 7, 9, 10, 13]),
                (1, [1, 3, 5, 7, 9]),
                (3, [3, 5, 7, 9, 11]),
                (4, [4, 6, 8, 10, 12]),
                (5, [5, 7, 9, 11, 13]),
            ],
            "melody": [
                (0.0, 12, 0.75, 0.82), (0.75, 13, 0.75, 0.78), (1.5, 15, 1.0, 0.86), (2.5, 13, 0.75, 0.76), (3.25, 12, 0.75, 0.74),
                (4.0, 10, 1.0, 0.80), (5.0, 12, 1.0, 0.82), (6.0, 13, 1.0, 0.84), (7.0, 12, 1.0, 0.76),
                (8.0, 11, 0.75, 0.80), (8.75, 12, 0.75, 0.78), (9.5, 13, 1.0, 0.86), (10.5, 15, 1.5, 0.88),
                (12.0, 14, 1.0, 0.82), (13.0, 13, 1.0, 0.80), (14.0, 12, 1.0, 0.78), (15.0, 13, 1.0, 0.76),
                (16.0, 15, 1.0, 0.88), (17.0, 16, 0.5, 0.80), (17.5, 15, 1.0, 0.84), (18.5, 13, 0.75, 0.78), (19.25, 12, 0.75, 0.76),
                (20.0, 14, 1.0, 0.82), (21.0, 12, 1.0, 0.78), (22.0, 10, 1.5, 0.76), (23.5, 12, 0.5, 0.72),
                (24.0, 13, 1.0, 0.84), (25.0, 15, 1.0, 0.86), (26.0, 13, 1.0, 0.80), (27.0, 12, 1.0, 0.78),
                (28.0, 10, 1.0, 0.76), (29.0, 12, 1.0, 0.80), (30.0, 13, 2.0, 0.78),
            ],
        },
        # 3. sunset_caramel — A Major (84 BPM, 3/4 jazz waltz, 12 bars = 25.71s)
        {
            "id": "sunset_caramel",
            "seed": 10303,
            "root": note_to_midi("A3"),
            "bpm": 84.0,
            "meter": 3,
            "bars": 12,
            "lead": "felt_lead",
            "arp": "guitar",
            "style": "cozy_waltz",
            "reverb": (0.32, 2.9, 0.85, 0.48),
            "lp": 2850.0,
            "chords": [
                (1, [1, 3, 5, 7, 9]),
                (6, [6, 8, 10, 12, 14]),
                (4, [4, 6, 8, 10, 12]),
                (5, [5, 7, 9, 11, 13]),
                (3, [3, 5, 7, 9, 11]),
                (6, [6, 8, 10, 12, 14]),
                (2, [2, 4, 6, 8, 10]),
                (5, [5, 8, 9, 11, 13]),
                (4, [4, 6, 8, 10, 12]),
                (3, [3, 5, 7, 9, 11]),
                (2, [2, 4, 6, 8, 10]),
                (5, [5, 7, 9, 11, 13]),
            ],
            "melody": [
                (0.0, 10, 1.5, 0.80), (1.5, 12, 1.0, 0.84), (2.5, 11, 0.5, 0.74),
                (3.0, 10, 2.0, 0.82), (5.0, 9, 1.0, 0.76),
                (6.0, 8, 1.5, 0.78), (7.5, 10, 1.5, 0.82),
                (9.0, 9, 2.0, 0.78), (11.0, 10, 1.0, 0.76),
                (12.0, 12, 1.5, 0.86), (13.5, 14, 1.0, 0.88), (14.5, 13, 0.5, 0.80),
                (15.0, 12, 2.0, 0.82), (17.0, 10, 1.0, 0.76),
                (18.0, 11, 1.5, 0.80), (19.5, 10, 1.5, 0.78),
                (21.0, 9, 2.5, 0.74),
                (24.0, 13, 1.5, 0.86), (25.5, 12, 1.5, 0.82),
                (27.0, 10, 2.0, 0.80), (29.0, 9, 1.0, 0.74),
                (30.0, 8, 1.5, 0.78), (31.5, 10, 1.5, 0.82),
                (33.0, 9, 2.5, 0.74),
            ],
        },
        # 4. starry_lullaby — F Major (72 BPM, 4/4, 8 bars = 26.67s)
        {
            "id": "starry_lullaby",
            "seed": 10404,
            "root": note_to_midi("F3"),
            "bpm": 72.0,
            "meter": 4,
            "bars": 8,
            "lead": "celesta",
            "arp": "harp",
            "style": "lullaby",
            "reverb": (0.38, 3.3, 0.88, 0.52),
            "lp": 2550.0,
            "chords": [
                (1, [1, 3, 5, 7, 9]),
                (6, [6, 8, 10, 12, 14]),
                (4, [4, 6, 8, 10, 12]),
                (5, [5, 7, 9, 10, 13]),
                (3, [3, 5, 7, 9, 11]),
                (6, [6, 8, 10, 12, 14]),
                (2, [2, 4, 6, 8, 10]),
                (5, [5, 8, 9, 11, 13]),
            ],
            "melody": [
                (0.0, 12, 2.0, 0.76), (2.0, 10, 1.0, 0.72), (3.0, 9, 1.0, 0.70),
                (4.0, 10, 2.0, 0.74), (6.0, 8, 1.5, 0.70), (7.5, 9, 0.5, 0.66),
                (8.0, 12, 1.5, 0.78), (9.5, 13, 1.5, 0.80), (11.0, 12, 1.0, 0.74),
                (12.0, 10, 2.0, 0.72), (14.0, 9, 2.0, 0.68),
                (16.0, 14, 2.0, 0.80), (18.0, 12, 1.0, 0.76), (19.0, 10, 1.0, 0.74),
                (20.0, 13, 1.5, 0.78), (21.5, 12, 1.5, 0.74), (23.0, 10, 1.0, 0.70),
                (24.0, 11, 1.5, 0.76), (25.5, 10, 1.0, 0.72), (26.5, 9, 1.5, 0.70),
                (28.0, 8, 2.0, 0.72), (30.0, 9, 2.0, 0.66),
            ],
        },
        # 5. rainy_bakery — Eb Major (74 BPM, 4/4, 8 bars = 25.95s)
        {
            "id": "rainy_bakery",
            "seed": 10505,
            "root": note_to_midi("Eb3"),
            "bpm": 74.0,
            "meter": 4,
            "bars": 8,
            "lead": "felt_lead",
            "arp": "guitar",
            "style": "lofi_cozy",
            "reverb": (0.34, 3.0, 0.86, 0.55),
            "lp": 2450.0,
            "chords": [
                (1, [1, 3, 5, 7, 9]),
                (6, [6, 8, 10, 12, 14]),
                (4, [4, 6, 8, 10, 12]),
                (5, [5, 7, 9, 11, 13]),
                (3, [3, 5, 7, 9, 11]),
                (6, [6, 8, 10, 12, 14]),
                (2, [2, 4, 6, 8, 10]),
                (5, [5, 8, 9, 11, 13]),
            ],
            "melody": [
                (0.5, 12, 1.0, 0.76), (1.5, 14, 1.0, 0.80), (2.5, 13, 0.75, 0.76), (3.25, 12, 0.75, 0.72),
                (4.0, 10, 1.5, 0.74), (5.5, 12, 1.0, 0.76), (6.5, 13, 1.5, 0.78),
                (8.5, 15, 1.0, 0.82), (9.5, 14, 1.0, 0.78), (10.5, 12, 1.0, 0.74), (11.5, 10, 0.5, 0.70),
                (12.0, 12, 1.5, 0.76), (13.5, 10, 1.0, 0.72), (14.5, 9, 1.5, 0.68),
                (16.5, 14, 1.0, 0.80), (17.5, 15, 1.0, 0.84), (18.5, 14, 1.0, 0.78), (19.5, 12, 0.5, 0.74),
                (20.0, 13, 1.5, 0.78), (21.5, 12, 1.0, 0.74), (22.5, 10, 1.5, 0.72),
                (24.5, 12, 1.0, 0.76), (25.5, 13, 1.0, 0.80), (26.5, 12, 1.0, 0.74), (27.5, 10, 0.5, 0.70),
                (28.0, 9, 1.5, 0.72), (29.5, 10, 2.0, 0.70),
            ],
        },
        # 6. winter_hearth — D Major (88 BPM, 3/4 celesta waltz, 12 bars = 24.55s)
        {
            "id": "winter_hearth",
            "seed": 10606,
            "root": note_to_midi("D4"),
            "bpm": 88.0,
            "meter": 3,
            "bars": 12,
            "lead": "celesta",
            "arp": "harp",
            "style": "cozy_waltz",
            "reverb": (0.34, 3.0, 0.86, 0.42),
            "lp": 3500.0,
            "chords": [
                (1, [1, 3, 5, 7, 9]),
                (6, [6, 8, 10, 12, 14]),
                (4, [4, 6, 8, 10, 12]),
                (5, [5, 7, 9, 10, 13]),
                (3, [3, 5, 7, 9, 11]),
                (6, [6, 8, 10, 12, 14]),
                (2, [2, 4, 6, 8, 10]),
                (5, [5, 8, 9, 11, 13]),
                (1, [1, 3, 5, 7, 9]),
                (4, [4, 6, 8, 10, 12]),
                (2, [2, 4, 6, 8, 10]),
                (5, [5, 7, 9, 11, 13]),
            ],
            "melody": [
                (0.0, 8, 1.0, 0.82), (1.0, 9, 1.0, 0.78), (2.0, 10, 1.0, 0.84),
                (3.0, 12, 2.0, 0.86), (5.0, 10, 1.0, 0.76),
                (6.0, 11, 1.5, 0.82), (7.5, 10, 1.5, 0.78),
                (9.0, 9, 2.0, 0.76), (11.0, 8, 1.0, 0.74),
                (12.0, 10, 1.0, 0.82), (13.0, 12, 1.0, 0.86), (14.0, 14, 1.0, 0.88),
                (15.0, 13, 2.0, 0.84), (17.0, 12, 1.0, 0.78),
                (18.0, 11, 1.5, 0.80), (19.5, 10, 1.5, 0.78),
                (21.0, 9, 2.5, 0.76),
                (24.0, 12, 1.5, 0.84), (25.5, 10, 1.5, 0.80),
                (27.0, 11, 1.5, 0.82), (28.5, 13, 1.5, 0.84),
                (30.0, 12, 1.5, 0.80), (31.5, 10, 1.5, 0.76),
                (33.0, 9, 2.5, 0.74),
            ],
        },
        # 7. spring_sakura_waltz — Bb Major (90 BPM, 3/4 Hisaishi waltz, 12 bars = 24.00s)
        {
            "id": "spring_sakura_waltz",
            "seed": 10707,
            "root": note_to_midi("Bb3"),
            "bpm": 90.0,
            "meter": 3,
            "bars": 12,
            "lead": "celesta_mb",
            "arp": "harp",
            "style": "cozy_waltz",
            "reverb": (0.33, 2.9, 0.86, 0.44),
            "lp": 3300.0,
            "chords": [
                (4, [4, 6, 8, 10, 12]),
                (5, [5, 7, 9, 11, 13]),
                (3, [3, 5, 7, 9, 11]),
                (6, [6, 8, 10, 12, 14]),
                (2, [2, 4, 6, 8, 10]),
                (5, [5, 7, 9, 10, 13]),
                (1, [1, 3, 5, 7, 9]),
                (1, [1, 3, 5, 7, 9]),
                (4, [4, 6, 8, 10, 12]),
                (3, [3, 5, 7, 9, 11]),
                (2, [2, 4, 6, 8, 10]),
                (5, [5, 8, 9, 11, 13]),
            ],
            "melody": [
                (0.0, 10, 1.0, 0.80), (1.0, 12, 1.0, 0.84), (2.0, 13, 1.0, 0.88),
                (3.0, 12, 2.0, 0.84), (5.0, 10, 1.0, 0.78),
                (6.0, 9, 1.0, 0.78), (7.0, 10, 1.0, 0.82), (8.0, 12, 1.0, 0.84),
                (9.0, 10, 2.0, 0.80), (11.0, 8, 1.0, 0.74),
                (12.0, 9, 1.5, 0.80), (13.5, 11, 1.5, 0.82),
                (15.0, 12, 2.0, 0.84), (17.0, 10, 1.0, 0.78),
                (18.0, 10, 1.5, 0.82), (19.5, 9, 1.5, 0.76),
                (21.0, 8, 2.0, 0.76), (23.0, 10, 1.0, 0.76),
                (24.0, 13, 1.5, 0.86), (25.5, 15, 1.5, 0.88),
                (27.0, 14, 1.5, 0.84), (28.5, 12, 1.5, 0.80),
                (30.0, 11, 1.5, 0.80), (31.5, 10, 1.5, 0.76),
                (33.0, 9, 2.5, 0.74),
            ],
        },
        # 8. summer_soda_bossa — E Major (94 BPM, 4/4 cozy bossa nova, 8 bars = 20.43s)
        {
            "id": "summer_soda_bossa",
            "seed": 10808,
            "root": note_to_midi("E3"),
            "bpm": 94.0,
            "meter": 4,
            "bars": 8,
            "lead": "guitar_lead",
            "arp": "guitar",
            "style": "bossa",
            "reverb": (0.24, 2.1, 0.80, 0.42),
            "lp": 3400.0,
            "chords": [
                (1, [1, 3, 5, 7, 9]),
                (6, [6, 8, 10, 12, 14]),
                (4, [4, 6, 8, 10, 12]),
                (5, [5, 7, 9, 11, 13]),
                (3, [3, 5, 7, 9, 11]),
                (6, [6, 8, 10, 12, 14]),
                (2, [2, 4, 6, 8, 10]),
                (5, [5, 8, 9, 11, 13]),
            ],
            "melody": [
                (0.0, 12, 1.5, 0.82), (1.5, 14, 1.0, 0.84), (2.5, 13, 1.5, 0.80),
                (4.0, 12, 1.0, 0.78), (5.0, 10, 1.5, 0.76), (6.5, 12, 1.5, 0.80),
                (8.0, 13, 1.5, 0.84), (9.5, 15, 1.0, 0.86), (10.5, 14, 1.5, 0.82),
                (12.0, 12, 1.5, 0.78), (13.5, 10, 1.0, 0.74), (14.5, 9, 1.5, 0.74),
                (16.0, 14, 1.5, 0.84), (17.5, 15, 1.0, 0.86), (18.5, 14, 1.5, 0.82),
                (20.0, 12, 1.0, 0.78), (21.0, 13, 1.5, 0.82), (22.5, 12, 1.5, 0.78),
                (24.0, 11, 1.5, 0.80), (25.5, 12, 1.0, 0.82), (26.5, 10, 1.5, 0.76),
                (28.0, 9, 1.5, 0.74), (29.5, 10, 2.0, 0.76),
            ],
        },
        # 9. autumn_cinnamon_cafe — Db Major (76 BPM, 4/4 warm cafe jazz, 8 bars = 25.26s)
        {
            "id": "autumn_cinnamon_cafe",
            "seed": 10909,
            "root": note_to_midi("Db3"),
            "bpm": 76.0,
            "meter": 4,
            "bars": 8,
            "lead": "felt_lead",
            "arp": "guitar",
            "style": "lofi_cozy",
            "reverb": (0.31, 2.8, 0.85, 0.52),
            "lp": 2650.0,
            "chords": [
                (1, [1, 3, 5, 7, 9]),
                (3, [3, 5, 7, 9, 11]),
                (6, [6, 8, 10, 12, 14]),
                (2, [2, 4, 6, 8, 10]),
                (4, [4, 6, 8, 10, 12]),
                (3, [3, 5, 7, 9, 11]),
                (2, [2, 4, 6, 8, 10]),
                (5, [5, 8, 9, 11, 13]),
            ],
            "melody": [
                (0.0, 14, 1.5, 0.80), (1.5, 12, 1.0, 0.78), (2.5, 10, 1.5, 0.76),
                (4.0, 12, 1.5, 0.78), (5.5, 14, 1.5, 0.82), (7.0, 13, 1.0, 0.76),
                (8.0, 12, 2.0, 0.78), (10.0, 10, 1.0, 0.74), (11.0, 9, 1.0, 0.72),
                (12.0, 11, 1.5, 0.76), (13.5, 12, 1.5, 0.80), (15.0, 10, 1.0, 0.74),
                (16.0, 13, 1.5, 0.82), (17.5, 15, 1.5, 0.84), (19.0, 14, 1.0, 0.78),
                (20.0, 12, 2.0, 0.80), (22.0, 10, 1.0, 0.74), (23.0, 12, 1.0, 0.76),
                (24.0, 11, 1.5, 0.78), (25.5, 10, 1.0, 0.74), (26.5, 9, 1.5, 0.72),
                (28.0, 10, 2.0, 0.74), (30.0, 9, 2.0, 0.70),
            ],
        },
        # 10. aquarium_crystal_drift — Ab Major (72 BPM, 4/4 floating harp & celesta, 8 bars = 26.67s)
        {
            "id": "aquarium_crystal_drift",
            "seed": 11010,
            "root": note_to_midi("Ab3"),
            "bpm": 72.0,
            "meter": 4,
            "bars": 8,
            "lead": "celesta",
            "arp": "harp",
            "style": "aquarium",
            "reverb": (0.42, 3.5, 0.89, 0.40),
            "lp": 3600.0,
            "chords": [
                (1, [1, 3, 5, 7, 9]),
                (4, [4, 6, 8, 10, 12]),
                (6, [6, 8, 10, 12, 14]),
                (5, [5, 7, 9, 10, 13]),
                (3, [3, 5, 7, 9, 11]),
                (4, [4, 6, 8, 10, 12]),
                (2, [2, 4, 6, 8, 10]),
                (5, [5, 8, 9, 11, 13]),
            ],
            "melody": [
                (0.0, 12, 1.5, 0.76), (1.5, 15, 1.5, 0.82), (3.0, 14, 1.0, 0.76),
                (4.0, 13, 2.0, 0.80), (6.0, 12, 2.0, 0.74),
                (8.0, 10, 1.5, 0.76), (9.5, 12, 1.5, 0.80), (11.0, 14, 1.0, 0.82),
                (12.0, 13, 2.0, 0.78), (14.0, 12, 2.0, 0.74),
                (16.0, 14, 1.5, 0.80), (17.5, 16, 1.5, 0.84), (19.0, 15, 1.0, 0.78),
                (20.0, 13, 2.0, 0.80), (22.0, 12, 1.0, 0.74), (23.0, 10, 1.0, 0.72),
                (24.0, 11, 1.5, 0.76), (25.5, 13, 1.5, 0.80), (27.0, 12, 1.0, 0.74),
                (28.0, 10, 2.0, 0.74), (30.0, 9, 2.0, 0.70),
            ],
        },
        # 11. observatory_starlight — B Major (70 BPM, 4/4 celestial nocturnal duet, 8 bars = 27.43s)
        {
            "id": "observatory_starlight",
            "seed": 11111,
            "root": note_to_midi("B3"),
            "bpm": 70.0,
            "meter": 4,
            "bars": 8,
            "lead": "celesta_mb",
            "arp": "harp",
            "style": "lullaby",
            "reverb": (0.44, 3.6, 0.89, 0.45),
            "lp": 3100.0,
            "chords": [
                (1, [1, 3, 5, 7, 9]),
                (5, [5, 7, 9, 10, 13]),
                (6, [6, 8, 10, 12, 14]),
                (3, [3, 5, 7, 9, 11]),
                (4, [4, 6, 8, 10, 12]),
                (1, [1, 3, 5, 7, 9]),
                (2, [2, 4, 6, 8, 10]),
                (5, [5, 8, 9, 11, 13]),
            ],
            "melody": [
                (0.0, 10, 2.0, 0.76), (2.0, 12, 1.0, 0.80), (3.0, 14, 1.0, 0.82),
                (4.0, 13, 2.0, 0.80), (6.0, 12, 2.0, 0.74),
                (8.0, 10, 1.5, 0.78), (9.5, 9, 1.5, 0.74), (11.0, 8, 1.0, 0.72),
                (12.0, 10, 2.0, 0.76), (14.0, 9, 2.0, 0.70),
                (16.0, 11, 1.5, 0.78), (17.5, 13, 1.5, 0.82), (19.0, 15, 1.0, 0.84),
                (20.0, 14, 2.0, 0.80), (22.0, 12, 2.0, 0.76),
                (24.0, 11, 1.5, 0.76), (25.5, 10, 1.5, 0.74), (27.0, 9, 1.0, 0.72),
                (28.0, 8, 2.0, 0.74), (30.0, 9, 2.0, 0.68),
            ],
        },
        # 12. arcade_pastel_swing — Gb Major (96 BPM, 4/4 bouncy pastel swing, 8 bars = 20.00s)
        {
            "id": "arcade_pastel_swing",
            "seed": 11212,
            "root": note_to_midi("Gb3"),
            "bpm": 96.0,
            "meter": 4,
            "bars": 8,
            "lead": "marimba",
            "arp": "guitar",
            "style": "swing",
            "reverb": (0.24, 2.1, 0.80, 0.40),
            "lp": 3700.0,
            "chords": [
                (1, [1, 3, 5, 7, 9]),
                (6, [6, 8, 10, 12, 14]),
                (2, [2, 4, 6, 8, 10]),
                (5, [5, 7, 9, 11, 13]),
                (3, [3, 5, 7, 9, 11]),
                (6, [6, 8, 10, 12, 14]),
                (2, [2, 4, 6, 8, 10]),
                (5, [5, 7, 9, 10, 13]),
            ],
            "melody": [
                (0.0, 10, 0.66, 0.82), (0.66, 12, 0.34, 0.74), (1.0, 13, 1.0, 0.86), (2.0, 15, 0.66, 0.88), (2.66, 13, 0.34, 0.76), (3.0, 12, 1.0, 0.80),
                (4.0, 10, 1.0, 0.80), (5.0, 12, 0.66, 0.82), (5.66, 10, 0.34, 0.74), (6.0, 8, 1.5, 0.76), (7.5, 9, 0.5, 0.72),
                (8.0, 11, 0.66, 0.82), (8.66, 12, 0.34, 0.76), (9.0, 13, 1.0, 0.84), (10.0, 11, 1.0, 0.80), (11.0, 10, 1.0, 0.76),
                (12.0, 9, 1.0, 0.78), (13.0, 10, 0.66, 0.80), (13.66, 12, 0.34, 0.76), (14.0, 13, 2.0, 0.82),
                (16.0, 14, 0.66, 0.86), (16.66, 15, 0.34, 0.80), (17.0, 14, 1.0, 0.84), (18.0, 12, 1.0, 0.80), (19.0, 10, 1.0, 0.78),
                (20.0, 13, 0.66, 0.84), (20.66, 12, 0.34, 0.78), (21.0, 10, 1.0, 0.80), (22.0, 12, 1.5, 0.82), (23.5, 10, 0.5, 0.74),
                (24.0, 11, 1.0, 0.82), (25.0, 13, 0.66, 0.86), (25.66, 12, 0.34, 0.78), (26.0, 11, 1.0, 0.80), (27.0, 10, 1.0, 0.78),
                (28.0, 12, 1.0, 0.82), (29.0, 10, 0.66, 0.78), (29.66, 9, 0.34, 0.74), (30.0, 10, 2.0, 0.80),
            ],
        },
    ]


def synthesize_bgm_track(spec: dict[str, Any]) -> np.ndarray:
    rng = np.random.default_rng(spec["seed"])
    bpm: float = spec["bpm"]
    meter: int = spec["meter"]
    bars: int = spec["bars"]
    beat_s = 60.0 / bpm
    total_beats = bars * meter
    total_dur = total_beats * beat_s
    n_samples = int(round(total_dur * SR))

    root_midi: int = spec["root"]
    chords = spec["chords"]
    melody = spec["melody"]
    style: str = spec["style"]
    lead_kind: str = spec["lead"]
    arp_kind: str = spec["arp"]

    buf = np.zeros((n_samples, 2), dtype=np.float64)

    # 1) Warm Felt Piano chord bed + Soft Acoustic Bass + Plucked Guitar/Harp accompaniment
    for bar_idx in range(bars):
        bass_deg, chord_degs = chords[bar_idx % len(chords)]
        bar_beat = bar_idx * meter
        bar_t = bar_beat * beat_s

        # Expressive macro phrase swell across 4-bar sections
        phrase_pos = (bar_idx % 4) / 3.0
        phrase_vel = 0.86 + 0.14 * math.sin(math.pi * phrase_pos)

        # Bass root (octave below root_midi, clamped cleanly in E2..F3)
        b_midi = deg_midi(root_midi - 12, bass_deg)
        while b_midi < 40:
            b_midi += 12
        while b_midi > 55:
            b_midi -= 12

        if style == "bossa":
            bass_hits = [(0.0, 1.35, 0.86), (1.5, 0.45, 0.62), (2.0, 1.35, 0.78), (3.5, 0.45, 0.60)]
            for b_off, b_dur, b_v in bass_hits:
                m_use = b_midi if b_off in (0.0, 3.5) else b_midi + 7
                note = render_warm_bass_note(midi_to_hz(m_use), b_dur * beat_s, b_v * phrase_vel, rng)
                mix_add_circular(buf, note, int((bar_t + b_off * beat_s) * SR), pan=0.0)
        elif style == "swing":
            for b_off, iv, b_v in [(0.0, 0, 0.84), (1.0, 4, 0.66), (2.0, 7, 0.76), (3.0, 5, 0.68)]:
                note = render_warm_bass_note(midi_to_hz(b_midi + iv), 0.92 * beat_s, b_v * phrase_vel, rng)
                mix_add_circular(buf, note, int((bar_t + b_off * beat_s) * SR), pan=0.0)
        elif meter == 3:
            # Classic tender waltz bass on beat 1
            note = render_warm_bass_note(midi_to_hz(b_midi), 2.4 * beat_s, 0.82 * phrase_vel, rng)
            mix_add_circular(buf, note, int(bar_t * SR), pan=-0.03)
        else:
            note = render_warm_bass_note(midi_to_hz(b_midi), 3.4 * beat_s, 0.80 * phrase_vel, rng)
            mix_add_circular(buf, note, int(bar_t * SR), pan=-0.02)

        # Felt Piano rolled lush Maj9 voicing
        chord_midis = []
        for idx_d, d in enumerate(chord_degs):
            cm = deg_midi(root_midi, d)
            while cm < 52:
                cm += 12
            while cm > 76:
                cm -= 12
            chord_midis.append(cm)
        chord_midis = sorted(set(chord_midis))

        # Roll piano chord on beat 1, plus gentle second-half comping
        roll_step = 0.042 if style != "lullaby" else 0.068
        for k_idx, cm in enumerate(chord_midis):
            jitter = rng.uniform(-0.005, 0.005)
            onset_s = bar_t + k_idx * roll_step + jitter
            note_dur = (meter - 0.25) * beat_s
            v_p = (0.64 if k_idx == 0 else 0.50) * phrase_vel * rng.uniform(0.92, 1.06)
            pan_p = max(-0.42, min(0.42, (cm - 64) / 28.0))
            p_wave = render_felt_piano_note(midi_to_hz(cm), note_dur, v_p, rng, warmth=1.15)
            mix_add_circular(buf, p_wave, int(onset_s * SR), pan=pan_p)

        # Gentle waltz beats 2 & 3 or 4/4 warm midpoint re-articulation on Felt Piano
        if meter == 3:
            for w_beat, w_vel in [(1.0, 0.42), (2.0, 0.34)]:
                for cm in chord_midis[1:4]:
                    onset_s = bar_t + w_beat * beat_s + rng.uniform(-0.006, 0.006)
                    pan_p = max(-0.4, min(0.4, (cm - 64) / 28.0))
                    p_wave = render_felt_piano_note(midi_to_hz(cm), 0.85 * beat_s, w_vel * phrase_vel, rng, warmth=1.22)
                    mix_add_circular(buf, p_wave, int(onset_s * SR), pan=pan_p)
        elif style in ("bossa", "swing"):
            comp_beats = [1.5, 3.0] if style == "bossa" else [1.66, 3.0]
            for c_beat in comp_beats:
                for cm in chord_midis[1:4]:
                    onset_s = bar_t + c_beat * beat_s + rng.uniform(-0.005, 0.005)
                    pan_p = max(-0.38, min(0.38, (cm - 64) / 28.0))
                    p_wave = render_felt_piano_note(midi_to_hz(cm), 0.72 * beat_s, 0.42 * phrase_vel, rng, warmth=1.12)
                    mix_add_circular(buf, p_wave, int(onset_s * SR), pan=pan_p)

        # Karplus-Strong Plucked Nylon Guitar or Harp arpeggios
        arp_notes = chord_midis + ([chord_midis[1] + 12] if len(chord_midis) >= 2 else [])
        if style == "bossa":
            arp_pattern = [(0.0, 0, 0.74), (0.5, 2, 0.62), (1.0, 1, 0.66), (1.5, 3, 0.76), (2.5, 2, 0.68), (3.0, 4, 0.72), (3.5, 1, 0.64)]
        elif style == "aquarium":
            arp_pattern = [(i * 0.5, i % len(arp_notes), 0.58 + 0.14 * ((i % 4) == 0)) for i in range(8)]
        elif meter == 3:
            arp_pattern = [(0.0, 0, 0.66), (0.5, 1, 0.54), (1.0, 2, 0.64), (1.5, 3, 0.58), (2.0, 4, 0.62), (2.5, 2, 0.52)]
        elif style == "lullaby":
            arp_pattern = [(0.0, 0, 0.56), (1.0, 2, 0.52), (2.0, 3, 0.58), (3.0, 1, 0.50)]
        else:
            arp_pattern = [(0.0, 0, 0.66), (0.5, 1, 0.54), (1.0, 2, 0.62), (1.5, 3, 0.58), (2.0, 4, 0.66), (2.5, 2, 0.54), (3.0, 3, 0.60), (3.5, 1, 0.52)]

        for a_beat, a_idx, a_v in arp_pattern:
            cm = arp_notes[a_idx % len(arp_notes)]
            onset_s = bar_t + a_beat * beat_s + rng.uniform(-0.007, 0.007)
            ks_wave = render_karplus_strong_note(
                midi_to_hz(cm),
                1.15 * beat_s,
                a_v * phrase_vel * rng.uniform(0.92, 1.06),
                rng,
                mode=arp_kind,
            )
            pan_a = 0.28 + 0.12 * math.sin(a_idx * 1.1) if arp_kind == "guitar" else -0.26 + 0.22 * math.sin(a_idx * 1.3)
            mix_add_circular(buf, ks_wave, int(onset_s * SR), pan=pan_a)

        # Ultra-gentle cozy shaker / wooden rim accents ONLY for bossa & swing
        if style == "bossa":
            for sb in [0.0, 0.5, 1.0, 1.5, 2.0, 2.5, 3.0, 3.5]:
                sv = 0.55 if (int(sb * 2) % 2 == 0) else 0.34
                mix_add_circular(buf, render_soft_shaker(sv, rng), int((bar_t + sb * beat_s) * SR), pan=-0.32)
            for rb in [0.0, 1.5, 3.0]:
                mix_add_circular(buf, render_soft_rim(0.44, rng), int((bar_t + rb * beat_s) * SR), pan=0.22)
        elif style == "swing":
            for sb in [0.0, 1.0, 1.66, 2.0, 3.0, 3.66]:
                sv = 0.52 if sb in (1.0, 3.0) else 0.32
                mix_add_circular(buf, render_soft_shaker(sv, rng), int((bar_t + sb * beat_s) * SR), pan=-0.28)

    # 2) Expressive Singing Top Melody
    for m_beat, m_deg, m_dur, m_vel in melody:
        mm = deg_midi(root_midi, m_deg)
        while mm < 67:
            mm += 12
        while mm > 86:
            mm -= 12
        hz = midi_to_hz(mm)
        onset_s = m_beat * beat_s + rng.uniform(-0.006, 0.006)
        dur_s = m_dur * beat_s
        v = m_vel * rng.uniform(0.94, 1.04)

        if lead_kind == "celesta_mb":
            w_cel = render_celesta_note(hz, dur_s, v * 0.82, rng, musicbox=True)
            w_fp = render_felt_piano_note(hz, dur_s, v * 0.58, rng, warmth=1.0)
            mix_add_circular(buf, w_cel, int(onset_s * SR), pan=-0.22)
            mix_add_circular(buf, w_fp, int((onset_s + 0.005) * SR), pan=0.14)
        elif lead_kind == "celesta":
            w_cel = render_celesta_note(hz, dur_s, v * 0.92, rng, musicbox=False)
            w_fp = render_felt_piano_note(hz * 0.5, dur_s * 1.1, v * 0.36, rng, warmth=1.25)
            mix_add_circular(buf, w_cel, int(onset_s * SR), pan=-0.18)
            mix_add_circular(buf, w_fp, int(onset_s * SR), pan=0.16)
        elif lead_kind == "marimba":
            w_mar = render_marimba_note(hz * 0.5, dur_s, v * 0.85, rng)
            w_cel = render_celesta_note(hz, dur_s * 0.9, v * 0.45, rng, musicbox=True)
            mix_add_circular(buf, w_mar, int(onset_s * SR), pan=-0.16)
            mix_add_circular(buf, w_cel, int(onset_s * SR), pan=0.20)
        elif lead_kind == "guitar_lead":
            w_g = render_karplus_strong_note(hz * 0.5, dur_s * 1.15, v * 0.95, rng, mode="guitar")
            w_fp = render_felt_piano_note(hz, dur_s, v * 0.38, rng, warmth=1.15)
            mix_add_circular(buf, w_g, int(onset_s * SR), pan=-0.18)
            mix_add_circular(buf, w_fp, int(onset_s * SR), pan=0.16)
        else:  # felt_lead
            w_fp = render_felt_piano_note(hz, dur_s * 1.15, v * 0.98, rng, warmth=0.95)
            w_sh = render_celesta_note(hz, dur_s, v * 0.24, rng, musicbox=False)
            mix_add_circular(buf, w_fp, int(onset_s * SR), pan=-0.08)
            mix_add_circular(buf, w_sh, int(onset_s * SR), pan=0.22)

    # 3) Gentle Stereo Chorus + True Multi-Comb/Allpass Stereo Schroeder Hall Reverb
    buf = apply_stereo_chorus(buf, rate_hz=0.32, depth_ms=2.1, base_ms=7.0, mix=0.16, circular=True)
    wet, rt, room, damp = spec["reverb"]
    buf = apply_stereo_reverb(buf, wet=wet, rt_sec=rt, room_size=room, damp=damp, predelay_ms=18.0, circular=True)

    # 4) Warm Felt Analog Mastering (-14 LUFS, -3 dB peak ceiling, gentle warmth lowpass)
    buf = master_stereo(
        buf,
        target_lufs=-14.0,
        peak_ceiling_db=-3.0,
        warm_drive=1.14,
        circular=True,
        lowpass_hz=spec["lp"],
    )
    return buf


# ==============================================================================
# PART 2: 8 PHYSICAL-MODEL STEREO ASMR AMBIENT LOOPS (12-14s SEAMLESS)
# ==============================================================================


def render_minnaert_bubble(
    radius_mm: float,
    amp: float,
    rng: np.random.Generator,
    viscous_scale: float = 1.0,
) -> np.ndarray:
    """
    Physically modeled Minnaert gas bubble acoustic signature:
      f0 = (3.26 / R_m) * viscous_scale
      f(t) = f0 * (1 + alpha * t)  with smooth Gaussian-asymmetric rise/decay envelope.
    """
    r_m = radius_mm * 1e-3
    f0 = (3.26 / r_m) * viscous_scale
    # Larger bubbles ring longer; alpha gives characteristic rising pitch chirp
    dur = min(0.095, max(0.022, 0.014 * radius_mm + rng.uniform(0.004, 0.018)))
    alpha = rng.uniform(2.8, 7.5) / max(0.03, dur * 18.0) * 1.4
    n = int(dur * SR)
    t = np.arange(n, dtype=np.float64) / SR
    # Instantaneous phase integral of f0 * (1 + alpha * t)
    phase = TAU * f0 * (t + 0.5 * alpha * t * t) + rng.uniform(0.0, TAU)
    # Smooth Gaussian-like asymmetric bubble envelope (zero click)
    t_peak = dur * rng.uniform(0.20, 0.32)
    sigma_l = t_peak * 0.45
    sigma_r = (dur - t_peak) * 0.36
    env = np.where(
        t < t_peak,
        np.exp(-0.5 * ((t - t_peak) / max(1e-4, sigma_l)) ** 2),
        np.exp(-0.5 * ((t - t_peak) / max(1e-4, sigma_r)) ** 2),
    )
    env *= np.sin(math.pi * t / dur) ** 0.35
    return np.sin(phase) * env * amp


def synth_asmr_simmer_pot() -> np.ndarray:
    """Physically modeled Minnaert sugar-pot simmer bubbles + warm bubbling steam bed."""
    rng = np.random.default_rng(20101)
    dur = 12.0
    n = int(dur * SR)
    t = np.arange(n, dtype=np.float64) / SR

    # Warm simmering steam & viscous caramel broth bed (100% periodic)
    steam = stereo_periodic_noise(n, rng, slope=1.25, lo_hz=90.0, hi_hz=2400.0, width=0.48)
    rumble = stereo_periodic_noise(n, rng, slope=2.0, lo_hz=45.0, hi_hz=320.0, width=0.22)
    # Slow periodic breathing swell (integer cycles in 12s)
    swell = 0.86 + 0.14 * np.sin(TAU * (2.0 / dur) * t)[:, None]
    buf = (0.14 * steam + 0.11 * rumble) * swell

    # 160 deep viscous caramel pot bubbles (radius 1.8..4.5mm, viscous shift 0.25..0.55)
    for _ in range(160):
        r_mm = rng.uniform(1.8, 4.5)
        visc = rng.uniform(0.24, 0.52)
        amp = rng.uniform(0.06, 0.19) * (r_mm / 3.2) ** 0.5
        bub = render_minnaert_bubble(r_mm, amp, rng, viscous_scale=visc)
        mix_add_circular(buf, bub, int(rng.integers(0, n)), pan=rng.uniform(-0.55, 0.55))

    # 210 delicate lighter water-surface Minnaert bubbles (radius 1.5..4.2mm, pure water scale)
    for _ in range(210):
        r_mm = rng.uniform(1.5, 4.2)
        amp = rng.uniform(0.025, 0.095)
        bub = render_minnaert_bubble(r_mm, amp, rng, viscous_scale=rng.uniform(0.75, 1.05))
        mix_add_circular(buf, bub, int(rng.integers(0, n)), pan=rng.uniform(-0.68, 0.68))

    buf = apply_stereo_reverb(buf, wet=0.14, rt_sec=1.1, room_size=0.68, damp=0.62, predelay_ms=6.0, circular=True)
    return master_stereo(buf, target_lufs=-18.0, peak_ceiling_db=-4.0, warm_drive=1.08, circular=True, lowpass_hz=3600.0)


def synth_asmr_rain_window() -> np.ndarray:
    """720+ distinct stereo raindrop impacts on warm glass & leaves + silky pink rain curtain."""
    rng = np.random.default_rng(20202)
    dur = 12.0
    n = int(dur * SR)
    t = np.arange(n, dtype=np.float64) / SR

    # Silky decorrelated stereo pink-noise rain curtain with slow breeze swells
    curtain_hi = stereo_periodic_noise(n, rng, slope=1.05, lo_hz=180.0, hi_hz=6800.0, width=0.62)
    curtain_lo = stereo_periodic_noise(n, rng, slope=1.75, lo_hz=65.0, hi_hz=900.0, width=0.35)
    swell = (0.88 + 0.12 * np.sin(TAU * (1.0 / dur) * t + 0.4) + 0.05 * np.sin(TAU * (3.0 / dur) * t))[:, None]
    buf = (0.16 * curtain_hi + 0.10 * curtain_lo) * swell

    # 720 distinct raindrops (glass pane taps + leaf patters + tiny water splashes)
    for idx in range(720):
        kind = idx % 3
        drop_len = int(rng.uniform(0.012, 0.036) * SR)
        dt = np.arange(drop_len, dtype=np.float64) / SR
        imp = rng.standard_normal(drop_len) * np.exp(-dt / rng.uniform(0.0018, 0.0055))
        if kind == 0:
            # Soft raindrop impact on warm window glass pane
            fc = rng.uniform(950.0, 2800.0)
            q = rng.uniform(3.2, 7.5)
            drop = biquad_bandpass_resonator(imp, fc, q) * 0.48
            # Tiny secondary glass body ping
            drop += 0.18 * np.sin(TAU * (fc * 0.62) * dt) * np.exp(-dt / 0.006)
            amp = rng.uniform(0.04, 0.15)
        elif kind == 1:
            # Courtyard leaf patter (softer broader band-pass)
            fc = rng.uniform(1400.0, 4400.0)
            q = rng.uniform(1.6, 3.8)
            drop = biquad_bandpass_resonator(imp, fc, q) * 0.55
            amp = rng.uniform(0.03, 0.11)
        else:
            # Delicate Minnaert water puddle droplet
            drop = render_minnaert_bubble(rng.uniform(1.6, 3.4), rng.uniform(0.03, 0.085), rng, viscous_scale=0.95)
            amp = 1.0

        pan = rng.uniform(-0.88, 0.88)
        start = int(rng.integers(0, n))
        # Subtle acoustic stereo Haas cue for close glass drops
        if kind == 0 and drop.ndim == 1:
            gl, gr = pan_gains(pan)
            haas = int(abs(pan) * 0.00045 * SR)
            st = np.zeros((len(drop) + haas, 2), dtype=np.float64)
            if pan >= 0:
                st[haas:, 0] = drop * gl * amp
                st[: len(drop), 1] = drop * gr * amp
            else:
                st[: len(drop), 0] = drop * gl * amp
                st[haas:, 1] = drop * gr * amp
            mix_add_circular(buf, st, start)
        else:
            mix_add_circular(buf, drop * amp, start, pan=pan)

    buf = apply_stereo_reverb(buf, wet=0.18, rt_sec=1.4, room_size=0.72, damp=0.55, predelay_ms=10.0, circular=True)
    return master_stereo(buf, target_lufs=-18.0, peak_ceiling_db=-3.8, warm_drive=1.06, circular=True, lowpass_hz=6200.0)


def synth_asmr_hearth_crackle() -> np.ndarray:
    """Deep cozy fireplace rumble (60-180Hz) + stochastic crisp woody ember crackles & micro-pops."""
    rng = np.random.default_rng(20303)
    dur = 12.0
    n = int(dur * SR)
    t = np.arange(n, dtype=np.float64) / SR

    # Deep hearth convection rumble (60-180 Hz shaped brown noise) + soft flame flutter
    rumble = stereo_periodic_noise(n, rng, slope=2.2, lo_hz=48.0, hi_hz=210.0, width=0.25)
    flame_whoosh = stereo_periodic_noise(n, rng, slope=1.55, lo_hz=150.0, hi_hz=920.0, width=0.45)
    flicker = (
        0.82
        + 0.12 * np.sin(TAU * (3.0 / dur) * t)
        + 0.08 * np.sin(TAU * (7.0 / dur) * t + 1.1)
        + 0.05 * np.sin(TAU * (11.0 / dur) * t + 2.3)
    )[:, None]
    buf = (0.28 * rumble + 0.09 * flame_whoosh) * flicker

    # 340 stochastic woody ember crackles & micro-pops across stereo hearth
    for idx in range(340):
        start = int(rng.integers(0, n))
        pan = rng.uniform(-0.70, 0.70)
        if idx % 4 == 0:
            # Crisp pine-resin pop (burst cluster of 1-3 snaps)
            pop_n = int(rng.uniform(0.008, 0.024) * SR)
            pt = np.arange(pop_n, dtype=np.float64) / SR
            snap = rng.standard_normal(pop_n) * np.exp(-pt / rng.uniform(0.0009, 0.0024))
            snap = biquad_bandpass_resonator(snap, rng.uniform(1600.0, 5200.0), rng.uniform(1.8, 4.5))
            wood = np.sin(TAU * rng.uniform(420.0, 950.0) * pt) * np.exp(-pt / 0.004)
            cr = (0.78 * snap + 0.22 * wood) * rng.uniform(0.10, 0.30)
            mix_add_circular(buf, cr, start, pan=pan)
        else:
            # Tiny dry ember tick / sizzle spark
            sn = int(rng.uniform(0.003, 0.011) * SR)
            st_t = np.arange(sn, dtype=np.float64) / SR
            tick = rng.standard_normal(sn) * np.exp(-st_t / rng.uniform(0.0004, 0.0014))
            tick = butter_bandpass(tick, rng.uniform(1800.0, 3200.0), rng.uniform(4800.0, 8200.0), order=2)
            mix_add_circular(buf, tick * rng.uniform(0.05, 0.22), start, pan=pan)

    buf = apply_stereo_reverb(buf, wet=0.14, rt_sec=1.2, room_size=0.66, damp=0.60, predelay_ms=7.0, circular=True)
    return master_stereo(buf, target_lufs=-18.0, peak_ceiling_db=-3.5, warm_drive=1.10, circular=True, lowpass_hz=6800.0)


def synth_asmr_night_crickets() -> np.ndarray:
    """Gentle distant meadow crickets (AM ~4.2 kHz chirps in stereo) + soft nocturnal breeze."""
    rng = np.random.default_rng(20404)
    dur = 12.0
    n = int(dur * SR)
    t = np.arange(n, dtype=np.float64) / SR

    # Soft velvet night meadow breeze
    breeze = stereo_periodic_noise(n, rng, slope=1.55, lo_hz=70.0, hi_hz=1500.0, width=0.65)
    swell = (0.80 + 0.20 * np.sin(TAU * (1.0 / dur) * t + 0.7))[:, None]
    buf = 0.14 * breeze * swell

    # 5 distinct gentle distant meadow crickets with organic rhythm & stereo placement
    crickets = [
        (4180.0, 34.0, 0.65, -0.62, 0.12, 0.15),
        (4340.0, 38.0, 0.80, 0.58, 0.10, 0.45),
        (3980.0, 31.0, 0.95, -0.28, 0.08, 0.05),
        (4490.0, 41.0, 0.72, 0.34, 0.07, 0.72),
        (4110.0, 36.0, 1.15, 0.78, 0.06, 0.32),
    ]
    for f_car, f_mod, period_s, pan, amp, phase_off in crickets:
        # Snap repetition count to exact integer across 12s for seamless loop
        reps = max(4, round(dur / period_s))
        step_s = dur / reps
        for k in range(reps):
            # Occasional soft pause makes crickets sound naturally alive
            if rng.random() < 0.16:
                continue
            start_s = (k * step_s + phase_off + rng.uniform(-0.04, 0.04)) % dur
            # Each cricket phrase has 3-4 soft syllables
            n_syl = int(rng.integers(3, 5))
            syl_dur = rng.uniform(0.052, 0.072)
            gap = rng.uniform(0.022, 0.036)
            for s_i in range(n_syl):
                sn = int(syl_dur * SR)
                st = np.arange(sn, dtype=np.float64) / SR
                # Smooth raised-cosine syllable envelope + gentle AM pulse train
                s_env = np.sin(math.pi * st / syl_dur) ** 1.3
                am = 0.5 + 0.5 * np.sin(TAU * f_mod * st)
                # Slight natural pitch warmth (carrier + very subtle 2nd harmonic)
                tone = (0.90 * np.sin(TAU * f_car * st) + 0.10 * np.sin(TAU * (f_car * 1.995) * st))
                chirp = tone * am * s_env * amp * rng.uniform(0.85, 1.12)
                mix_add_circular(buf, chirp, int((start_s + s_i * (syl_dur + gap)) * SR), pan=pan)

    buf = apply_stereo_reverb(buf, wet=0.34, rt_sec=2.1, room_size=0.80, damp=0.52, predelay_ms=14.0, circular=True)
    return master_stereo(buf, target_lufs=-19.0, peak_ceiling_db=-4.0, warm_drive=1.04, circular=True, lowpass_hz=6400.0)


def synth_asmr_chopping_board() -> np.ndarray:
    """Cozy rhythmic wooden knife-chopping ASMR on maple board (340 Hz & 920 Hz wood formants)."""
    rng = np.random.default_rng(20505)
    dur = 12.0
    n = int(dur * SR)

    # Warm quiet bakery kitchen room tone
    room = stereo_periodic_noise(n, rng, slope=1.5, lo_hz=70.0, hi_hz=1800.0, width=0.45)
    buf = 0.055 * room

    # Organic rhythmic chopping phrases (4 clusters across 12s, natural tempo & gathering pauses)
    phrases = [
        (0.35, 7, 0.24),
        (3.25, 6, 0.26),
        (6.10, 8, 0.22),
        (9.15, 6, 0.25),
    ]
    for p_start, count, interval in phrases:
        for i in range(count):
            t_hit = p_start + i * interval + rng.uniform(-0.014, 0.014)
            vel = rng.uniform(0.70, 1.05) * (0.88 if i == 0 else 1.0)
            c_n = int(0.085 * SR)
            ct = np.arange(c_n, dtype=np.float64) / SR
            # Crisp diced-fruit / candy slice transient preceding wood impact by ~6ms
            imp_slice = rng.standard_normal(c_n) * np.exp(-ct / 0.0045)
            slice_crunch = butter_bandpass(imp_slice, 1900.0, 4800.0, order=2) * 0.26

            # Maple chopping board dual wood-body formant resonances (340 Hz & 920 Hz)
            imp_wood = np.zeros(c_n, dtype=np.float64)
            w_off = int(0.005 * SR)
            w_len = c_n - w_off
            wt = np.arange(w_len, dtype=np.float64) / SR
            raw_knock = rng.standard_normal(w_len) * np.exp(-wt / 0.0022)
            f1 = 340.0 * rng.uniform(0.96, 1.04)
            f2 = 920.0 * rng.uniform(0.96, 1.04)
            wood1 = biquad_bandpass_resonator(raw_knock, f1, 6.5) * 0.85 + 0.30 * np.sin(TAU * f1 * wt) * np.exp(-wt / 0.014)
            wood2 = biquad_bandpass_resonator(raw_knock, f2, 7.5) * 0.55 + 0.16 * np.sin(TAU * f2 * wt) * np.exp(-wt / 0.008)
            imp_wood[w_off:] = wood1 + wood2

            chop = (slice_crunch + imp_wood) * vel * 0.42
            pan = rng.uniform(-0.18, 0.18)
            mix_add_circular(buf, chop, int(t_hit * SR), pan=pan)

        # Gentle knife-blade wooden sweep gathering ingredients after each cluster
        sw_t = p_start + count * interval + 0.28
        sw_n = int(0.24 * SR)
        swt = np.arange(sw_n, dtype=np.float64) / SR
        sw_env = np.sin(math.pi * swt / 0.24) ** 1.3
        sw = butter_bandpass(rng.standard_normal(sw_n), 450.0, 2200.0, order=2) * sw_env * 0.085
        mix_add_circular(buf, sw, int(sw_t * SR), pan=rng.uniform(-0.25, 0.25))

    buf = apply_stereo_reverb(buf, wet=0.16, rt_sec=1.1, room_size=0.65, damp=0.58, predelay_ms=7.0, circular=True)
    return master_stereo(buf, target_lufs=-18.0, peak_ceiling_db=-3.5, warm_drive=1.08, circular=True, lowpass_hz=5600.0)


def synth_asmr_soda_fizz() -> np.ndarray:
    """Delicate sparkling sugar-soda micro-effervescence in a pastel glass."""
    rng = np.random.default_rng(20606)
    dur = 12.0
    n = int(dur * SR)
    t = np.arange(n, dtype=np.float64) / SR

    # Fine silky micro-effervescence noise bed (bright yet velvety, never harsh)
    fizz_hi = stereo_periodic_noise(n, rng, slope=0.35, lo_hz=1800.0, hi_hz=9200.0, width=0.72)
    fizz_mid = stereo_periodic_noise(n, rng, slope=1.1, lo_hz=260.0, hi_hz=2200.0, width=0.45)
    swell = (0.86 + 0.14 * np.sin(TAU * (2.0 / dur) * t + 0.5))[:, None]
    buf = (0.14 * fizz_hi + 0.06 * fizz_mid) * swell

    # 1,400 tiny sparkling CO2 surface micro-pops across stereo glass
    for _ in range(1400):
        start = int(rng.integers(0, n))
        pn = int(rng.uniform(0.0022, 0.0075) * SR)
        pt = np.arange(pn, dtype=np.float64) / SR
        fc = rng.uniform(2600.0, 8200.0)
        pop = (0.65 * np.sin(TAU * fc * pt) + 0.35 * rng.standard_normal(pn)) * np.exp(-pt / rng.uniform(0.00045, 0.0014))
        pop = biquad_bandpass_resonator(pop, fc, rng.uniform(2.5, 6.0))
        mix_add_circular(buf, pop * rng.uniform(0.04, 0.16), start, pan=rng.uniform(-0.82, 0.82))

    # 90 delicate rising carbonation micro-bubbles (small radius 0.9..1.8mm)
    for _ in range(90):
        bub = render_minnaert_bubble(rng.uniform(0.9, 1.8), rng.uniform(0.015, 0.045), rng, viscous_scale=1.0)
        mix_add_circular(buf, bub, int(rng.integers(0, n)), pan=rng.uniform(-0.65, 0.65))

    buf = apply_stereo_reverb(buf, wet=0.14, rt_sec=1.0, room_size=0.64, damp=0.50, predelay_ms=5.0, circular=True)
    return master_stereo(buf, target_lufs=-18.5, peak_ceiling_db=-3.8, warm_drive=1.04, circular=True, lowpass_hz=8600.0)


def synth_asmr_wind_chimes() -> np.ndarray:
    """Soft glass & hollow bamboo bakery wind chimes swaying gently in a summer breeze."""
    rng = np.random.default_rng(20707)
    dur = 14.0
    n = int(dur * SR)
    t = np.arange(n, dtype=np.float64) / SR

    # Soft bakery veranda breeze
    breeze = stereo_periodic_noise(n, rng, slope=1.45, lo_hz=80.0, hi_hz=2200.0, width=0.68)
    gust = (0.68 + 0.32 * np.sin(TAU * (2.0 / dur) * t - 0.6) ** 2)[:, None]
    buf = 0.12 * breeze * gust

    # Pentatonic C6/G5 glass chime pitches & warm bamboo tube resonances
    glass_freqs = [1046.50, 1174.66, 1318.51, 1567.98, 1760.00, 2093.00]
    bamboo_freqs = [392.00, 440.00, 523.25, 587.33]

    # 3 gentle breeze gusts across 14s
    gust_centers = [1.8, 6.4, 11.1]
    for gc in gust_centers:
        # 5-7 delicate glass chime tinkles per gust
        for _ in range(int(rng.integers(5, 8))):
            t_hit = (gc + rng.uniform(-1.1, 1.5)) % dur
            f0 = float(rng.choice(glass_freqs)) * rng.uniform(0.996, 1.004)
            gn = int(rng.uniform(1.4, 2.3) * SR)
            gt = np.arange(gn, dtype=np.float64) / SR
            atk = 1.0 - np.exp(-gt / 0.0018)
            # Authentic cylindrical glass bell partials (1.0, 2.756, 5.404)
            chime = (
                1.00 * np.exp(-gt / 0.85) * np.sin(TAU * f0 * gt)
                + 0.24 * np.exp(-gt / 0.32) * np.sin(TAU * (f0 * 2.756) * gt + 0.5)
                + 0.06 * np.exp(-gt / 0.12) * np.sin(TAU * (f0 * 5.404) * gt + 1.2)
            ) * atk
            # Tiny glass clapper tap
            tap_n = min(gn, int(0.008 * SR))
            tt = np.arange(tap_n, dtype=np.float64) / SR
            chime[:tap_n] += 0.16 * np.sin(TAU * 4200.0 * tt) * np.exp(-tt / 0.0015)
            mix_add_circular(buf, chime * rng.uniform(0.06, 0.14), int(t_hit * SR), pan=rng.uniform(-0.72, 0.72))

        # 2-3 hollow bamboo knock resonances per gust
        for _ in range(int(rng.integers(2, 4))):
            t_hit = (gc + rng.uniform(-0.9, 1.3)) % dur
            f0 = float(rng.choice(bamboo_freqs))
            bn = int(0.45 * SR)
            bt = np.arange(bn, dtype=np.float64) / SR
            bam = (
                0.82 * np.exp(-bt / 0.11) * np.sin(TAU * f0 * bt)
                + 0.30 * np.exp(-bt / 0.038) * np.sin(TAU * (f0 * 2.42) * bt + 0.4)
            )
            kn = biquad_bandpass_resonator(rng.standard_normal(bn) * np.exp(-bt / 0.004), f0 * 1.5, 4.5)
            mix_add_circular(buf, (bam + 0.35 * kn) * rng.uniform(0.08, 0.16), int(t_hit * SR), pan=rng.uniform(-0.55, 0.55))

    buf = apply_stereo_reverb(buf, wet=0.38, rt_sec=2.6, room_size=0.84, damp=0.42, predelay_ms=14.0, circular=True)
    return master_stereo(buf, target_lufs=-18.0, peak_ceiling_db=-3.8, warm_drive=1.05, circular=True, lowpass_hz=6800.0)


def synth_asmr_pond_ripples() -> np.ndarray:
    """Tranquil koi pond water laps & soft Minnaert droplet plops across stereo."""
    rng = np.random.default_rng(20808)
    dur = 12.0
    n = int(dur * SR)
    t = np.arange(n, dtype=np.float64) / SR

    # Undulating gentle koi pond water lap bed (two slow phase-offset stereo streams)
    w1 = stereo_periodic_noise(n, rng, slope=1.35, lo_hz=140.0, hi_hz=1450.0, width=0.58)
    w2 = stereo_periodic_noise(n, rng, slope=1.75, lo_hz=70.0, hi_hz=620.0, width=0.35)
    lap_l = 0.72 + 0.28 * np.sin(TAU * (3.0 / dur) * t)
    lap_r = 0.72 + 0.28 * np.sin(TAU * (3.0 / dur) * t + 1.35)
    lap_env = np.stack([lap_l, lap_r], axis=-1)
    buf = (0.14 * w1 + 0.12 * w2) * lap_env

    # 85 serene water droplet plops (Minnaert bubbles + tiny ripple splash)
    for _ in range(85):
        start = int(rng.integers(0, n))
        pan = rng.uniform(-0.78, 0.78)
        r_mm = rng.uniform(1.7, 3.8)
        plop = render_minnaert_bubble(r_mm, rng.uniform(0.05, 0.15), rng, viscous_scale=rng.uniform(0.65, 1.05))
        mix_add_circular(buf, plop, start, pan=pan)

    # 7 gentle koi-tail surface ripple swooshes
    for _ in range(7):
        start = int(rng.integers(0, n))
        pan = rng.uniform(-0.65, 0.65)
        rn = int(rng.uniform(0.28, 0.55) * SR)
        rt = np.arange(rn, dtype=np.float64) / SR
        env = np.sin(math.pi * rt / (rn / SR)) ** 1.5
        rip = butter_bandpass(rng.standard_normal(rn), 320.0, 1450.0, order=2) * env * rng.uniform(0.08, 0.16)
        mix_add_circular(buf, rip, start, pan=pan)

    buf = apply_stereo_reverb(buf, wet=0.28, rt_sec=2.0, room_size=0.78, damp=0.50, predelay_ms=11.0, circular=True)
    return master_stereo(buf, target_lufs=-18.0, peak_ceiling_db=-3.8, warm_drive=1.06, circular=True, lowpass_hz=4800.0)


# ==============================================================================
# PART 3: 24 TACTILE ACOUSTIC FOLEY SFX CLIPS (0.09-0.82s STEREO)
# ==============================================================================


def _sfx_buf(dur: float) -> np.ndarray:
    return np.zeros((int(round(dur * SR)), 2), dtype=np.float64)


def _elastic_bubble(f0: float, f1: float, dur: float, amp: float = 0.5) -> np.ndarray:
    n = int(dur * SR)
    t = np.arange(n, dtype=np.float64) / SR
    r = t / max(1e-5, dur)
    # Smooth quadratic pitch glide for elastic soap/sugar bubble feel
    curve = r * r if f1 > f0 else (1.0 - (1.0 - r) ** 2)
    freqs = f0 + (f1 - f0) * curve
    ph = np.cumsum(TAU * freqs / SR)
    env = np.sin(math.pi * np.minimum(1.0, r * 1.05)) * np.exp(-r * 1.9)
    return (0.84 * np.sin(ph) + 0.14 * np.sin(2.0 * ph) * np.exp(-r * 3.5)) * env * amp


def build_all_sfx() -> dict[str, np.ndarray]:
    rng = np.random.default_rng(30303)
    out: dict[str, np.ndarray] = {}

    # 1. click.wav — soft tactile maple wood click
    b = _sfx_buf(0.10)
    n = b.shape[0]
    t = np.arange(n) / SR
    wood = (
        0.52 * np.sin(TAU * 587.33 * t) * np.exp(-t / 0.018)
        + 0.24 * np.sin(TAU * 1380.0 * t) * np.exp(-t / 0.007)
        + 0.26 * biquad_bandpass_resonator(rng.standard_normal(n) * np.exp(-t / 0.003), 980.0, 5.0)
    )
    wood *= 1.0 - np.exp(-t / 0.0012)
    mix_add_linear(b, wood, 0, pan=0.0)
    out["click"] = master_stereo(b, -15.0, -3.0, 1.08, circular=False)

    # 2. pop_open.wav — elastic rising pop + soft storybook page breath
    b = _sfx_buf(0.18)
    mix_add_linear(b, _elastic_bubble(310.0, 740.0, 0.13, 0.56), 0, pan=-0.05)
    bn = int(0.055 * SR)
    bt = np.arange(bn) / SR
    breath = butter_bandpass(rng.standard_normal(bn), 900.0, 3200.0, 2) * np.sin(math.pi * bt / 0.055) * 0.12
    mix_add_linear(b, breath, 0, pan=0.10)
    b = apply_stereo_reverb(b, 0.14, 0.65, 0.60, 0.50, 4.0, circular=False)
    out["pop_open"] = master_stereo(b, -14.5, -2.5, 1.08, circular=False)

    # 3. pop_close.wav — soft elastic descending pop
    b = _sfx_buf(0.15)
    mix_add_linear(b, _elastic_bubble(620.0, 250.0, 0.12, 0.52), 0, pan=0.04)
    b = apply_stereo_reverb(b, 0.12, 0.55, 0.58, 0.55, 4.0, circular=False)
    out["pop_close"] = master_stereo(b, -15.0, -2.8, 1.08, circular=False)

    # 4. pop.wav — cheerful elastic sugar bubble pop
    b = _sfx_buf(0.14)
    mix_add_linear(b, _elastic_bubble(340.0, 780.0, 0.11, 0.58), 0, pan=0.0)
    mix_add_linear(b, render_celesta_note(1318.51, 0.06, 0.22, rng, musicbox=True)[: int(0.09 * SR)], int(0.04 * SR), pan=0.12)
    out["pop"] = master_stereo(b, -14.0, -2.5, 1.08, circular=False)

    # 5. coin.wav — warm wooden marimba + bright twin gold-coin chime
    b = _sfx_buf(0.36)
    mix_add_linear(b, render_marimba_note(659.25, 0.10, 0.72, rng), 0, pan=-0.12)
    mix_add_linear(b, render_celesta_note(1318.51, 0.14, 0.78, rng, musicbox=True), int(0.045 * SR), pan=0.14)
    mix_add_linear(b, render_celesta_note(1975.53, 0.18, 0.64, rng, musicbox=True), int(0.095 * SR), pan=-0.06)
    b = apply_stereo_reverb(b, 0.18, 0.9, 0.68, 0.45, 6.0, circular=False)
    out["coin"] = master_stereo(b, -13.5, -2.5, 1.08, circular=False)

    # 6. coin_drop.wav — tactile ceramic/marimba coin bounce & settle
    b = _sfx_buf(0.45)
    for onset, hz, vel, pn in [(0.0, 1567.98, 0.78, -0.18), (0.095, 1760.0, 0.62, 0.14), (0.165, 1975.53, 0.48, -0.06), (0.22, 2093.0, 0.34, 0.08)]:
        mix_add_linear(b, render_celesta_note(hz, 0.14, vel, rng, musicbox=True), int(onset * SR), pan=pn)
        mix_add_linear(b, render_marimba_note(hz * 0.25, 0.06, vel * 0.55, rng), int(onset * SR), pan=-pn * 0.5)
    b = apply_stereo_reverb(b, 0.20, 1.0, 0.70, 0.48, 7.0, circular=False)
    out["coin_drop"] = master_stereo(b, -13.5, -2.5, 1.08, circular=False)

    # 7. tray_sell.wav — porcelain saucer set-down + joyful coin-marimba cascade
    b = _sfx_buf(0.48)
    cn = int(0.06 * SR)
    ct = np.arange(cn) / SR
    saucer = (0.45 * np.sin(TAU * 1840.0 * ct) + 0.28 * np.sin(TAU * 2890.0 * ct)) * np.exp(-ct / 0.008)
    mix_add_linear(b, saucer, 0, pan=-0.10)
    for onset, hz, pn in [(0.03, 523.25, -0.18), (0.08, 659.25, 0.0), (0.13, 783.99, 0.16), (0.18, 1046.50, -0.08)]:
        mix_add_linear(b, render_marimba_note(hz, 0.12, 0.70, rng), int(onset * SR), pan=pn)
        mix_add_linear(b, render_celesta_note(hz * 2.0, 0.16, 0.58, rng, musicbox=True), int((onset + 0.01) * SR), pan=-pn)
    b = apply_stereo_reverb(b, 0.22, 1.1, 0.72, 0.45, 7.0, circular=False)
    out["tray_sell"] = master_stereo(b, -13.5, -2.5, 1.08, circular=False)

    # 8. sparkle.wav — shimmering candy glass celesta arpeggio
    b = _sfx_buf(0.58)
    for idx, hz in enumerate([1046.50, 1318.51, 1567.98, 1975.53, 2093.00, 2637.02]):
        pn = -0.35 + idx * 0.14
        mix_add_linear(b, render_celesta_note(hz, 0.22, 0.65 - idx * 0.04, rng, musicbox=True), int(idx * 0.042 * SR), pan=pn)
    b = apply_stereo_reverb(b, 0.30, 1.4, 0.78, 0.40, 8.0, circular=False)
    out["sparkle"] = master_stereo(b, -14.0, -2.5, 1.06, circular=False)

    # 9. reward.wav — joyful pastel harp + celesta Maj9 chime cascade
    b = _sfx_buf(0.68)
    for idx, hz in enumerate([523.25, 659.25, 783.99, 987.77, 1174.66, 1567.98]):
        pn = -0.32 + idx * 0.13
        mix_add_linear(b, render_karplus_strong_note(hz, 0.30, 0.68, rng, mode="harp"), int(idx * 0.048 * SR), pan=pn)
        mix_add_linear(b, render_celesta_note(hz * 2.0, 0.24, 0.48, rng, musicbox=False), int((idx * 0.048 + 0.01) * SR), pan=-pn * 0.7)
    b = apply_stereo_reverb(b, 0.28, 1.5, 0.78, 0.42, 8.0, circular=False)
    out["reward"] = master_stereo(b, -13.5, -2.5, 1.08, circular=False)

    # 10. unlock.wav — triumphant cozy felt-piano + harp + celesta 5-note fanfare
    b = _sfx_buf(0.82)
    fanfare = [(0.00, "C5"), (0.08, "E5"), (0.16, "G5"), (0.24, "B5"), (0.33, "C6")]
    for onset, nm in fanfare:
        hz = note_to_hz(nm)
        mix_add_linear(b, render_felt_piano_note(hz * 0.5, 0.38, 0.76, rng), int(onset * SR), pan=-0.18)
        mix_add_linear(b, render_karplus_strong_note(hz, 0.38, 0.64, rng, mode="harp"), int(onset * SR), pan=0.22)
        mix_add_linear(b, render_celesta_note(hz, 0.35, 0.68, rng, musicbox=False), int((onset + 0.008) * SR), pan=0.04)
    b = apply_stereo_reverb(b, 0.30, 1.7, 0.80, 0.42, 10.0, circular=False)
    out["unlock"] = master_stereo(b, -13.0, -2.5, 1.08, circular=False)

    # 11. camera_shutter.wav — mechanical Polaroid leaf-shutter + film roller whirr + cute ding
    b = _sfx_buf(0.45)
    # Leaf shutter double-click (0ms & 19ms)
    for click_t, fc in [(0.0, 2100.0), (0.019, 1650.0)]:
        sn = int(0.022 * SR)
        st = np.arange(sn) / SR
        mech = biquad_bandpass_resonator(rng.standard_normal(sn) * np.exp(-st / 0.0022), fc, 2.5) * 0.75
        mech += 0.25 * np.sin(TAU * fc * st) * np.exp(-st / 0.003)
        mix_add_linear(b, mech, int(click_t * SR), pan=-0.05)
    # Polaroid film-eject roller whirr (50..280ms)
    wn = int(0.23 * SR)
    wt = np.arange(wn) / SR
    w_env = np.sin(math.pi * wt / 0.23) ** 0.85
    motor = 0.14 * np.sin(TAU * (225.0 + 48.0 * wt / 0.23) * wt) + 0.07 * np.sin(TAU * 465.0 * wt)
    paper = butter_bandpass(rng.standard_normal(wn), 650.0, 3400.0, 2) * 0.22
    mix_add_linear(b, (motor + paper) * w_env, int(0.048 * SR), pan=0.06)
    # Warm ready chime
    mix_add_linear(b, render_celesta_note(1567.98, 0.20, 0.45, rng, musicbox=False), int(0.18 * SR), pan=0.12)
    b = apply_stereo_reverb(b, 0.14, 0.8, 0.64, 0.52, 5.0, circular=False)
    out["camera_shutter"] = master_stereo(b, -14.0, -2.5, 1.08, circular=False)

    # 12. water_pour.wav — liquid syrup/water Minnaert glug-glug pour into glass cup
    b = _sfx_buf(0.64)
    pn = b.shape[0]
    pt = np.arange(pn) / SR
    stream_env = np.sin(math.pi * pt / 0.64) ** 0.8
    # Liquid stream noise sweeping gently upward as glass fills
    liq = butter_bandpass(rng.standard_normal(pn), 480.0, 2600.0, 2) * stream_env * 0.20
    mix_add_linear(b, liq, 0, pan=0.0)
    for idx in range(18):
        onset = 0.02 + idx * 0.031 + rng.uniform(-0.008, 0.008)
        # Rising pitch as glass fills!
        r_mm = max(1.3, 3.6 - idx * 0.11 + rng.uniform(-0.25, 0.25))
        bub = render_minnaert_bubble(r_mm, rng.uniform(0.18, 0.36), rng, viscous_scale=0.68)
        mix_add_linear(b, bub, int(onset * SR), pan=rng.uniform(-0.22, 0.22))
    b = apply_stereo_reverb(b, 0.16, 0.9, 0.66, 0.50, 5.0, circular=False)
    out["water_pour"] = master_stereo(b, -14.5, -2.5, 1.06, circular=False)

    # 13. fish_splash.wav — fishing bobber water plop + sparkling stereo droplet splash
    b = _sfx_buf(0.54)
    # Deep resonant bobber plop
    mix_add_linear(b, render_minnaert_bubble(4.8, 0.68, rng, viscous_scale=0.45), 0, pan=0.0)
    # Splash spray
    sn = int(0.32 * SR)
    st = np.arange(sn) / SR
    spray_env = np.sin(math.pi * np.minimum(1.0, st / 0.05)) * np.exp(-st / 0.11)
    spray_l = butter_bandpass(rng.standard_normal(sn), 800.0, 4600.0, 2) * spray_env * 0.36
    spray_r = butter_bandpass(rng.standard_normal(sn), 800.0, 4600.0, 2) * spray_env * 0.36
    mix_add_linear(b, np.stack([spray_l, spray_r], axis=-1), int(0.035 * SR))
    # Dancing droplets falling back onto pond
    for onset, r_mm, pn in [(0.11, 2.8, -0.35), (0.17, 2.3, 0.32), (0.24, 2.0, -0.22), (0.31, 1.7, 0.28), (0.38, 1.5, -0.10)]:
        mix_add_linear(b, render_minnaert_bubble(r_mm, 0.28, rng, viscous_scale=0.88), int(onset * SR), pan=pn)
    b = apply_stereo_reverb(b, 0.22, 1.1, 0.72, 0.48, 6.0, circular=False)
    out["fish_splash"] = master_stereo(b, -14.0, -2.5, 1.06, circular=False)

    # 14. claw_grab.wav — pastel mechanical crane servo whirr + pincer click + plush grip pop
    b = _sfx_buf(0.40)
    mn = int(0.18 * SR)
    mt = np.arange(mn) / SR
    m_env = np.sin(math.pi * mt / 0.18)
    servo = (0.30 * np.sin(TAU * (240.0 + 130.0 * mt / 0.18) * mt) + 0.14 * np.sin(TAU * 520.0 * mt)) * (0.75 + 0.25 * np.sin(TAU * 46.0 * mt))
    mix_add_linear(b, servo * m_env, 0, pan=-0.10)
    # Mechanical latch click
    kn = int(0.03 * SR)
    kt = np.arange(kn) / SR
    latch = biquad_bandpass_resonator(rng.standard_normal(kn) * np.exp(-kt / 0.0025), 1450.0, 4.5) * 0.65
    mix_add_linear(b, latch, int(0.145 * SR), pan=0.05)
    # Rubbery plush grab confirmation pop
    mix_add_linear(b, _elastic_bubble(300.0, 660.0, 0.15, 0.55), int(0.17 * SR), pan=0.10)
    b = apply_stereo_reverb(b, 0.14, 0.8, 0.64, 0.52, 5.0, circular=False)
    out["claw_grab"] = master_stereo(b, -14.0, -2.5, 1.08, circular=False)

    # 15. gift_open.wav — silk ribbon unwrap swish + lid pop + joyful celesta gift chime
    b = _sfx_buf(0.68)
    rn = int(0.12 * SR)
    rt = np.arange(rn) / SR
    ribbon = butter_bandpass(rng.standard_normal(rn), 1600.0, 6200.0, 2) * np.sin(math.pi * rt / 0.12) * 0.24
    mix_add_linear(b, ribbon, 0, pan=-0.16)
    mix_add_linear(b, _elastic_bubble(280.0, 700.0, 0.11, 0.44), int(0.075 * SR), pan=0.0)
    for idx, nm in enumerate(["D5", "F#5", "A5", "D6", "F#6"]):
        mix_add_linear(b, render_celesta_note(note_to_hz(nm), 0.26, 0.64, rng, musicbox=False), int((0.11 + idx * 0.052) * SR), pan=-0.25 + idx * 0.12)
    b = apply_stereo_reverb(b, 0.28, 1.4, 0.76, 0.42, 8.0, circular=False)
    out["gift_open"] = master_stereo(b, -13.5, -2.5, 1.08, circular=False)

    # 16. fever_on.wav — radiant uplifting Cmaj9 cooking-fever bloom
    b = _sfx_buf(0.78)
    for idx, nm in enumerate(["C4", "G4", "B4", "D5", "E5", "G5", "C6"]):
        hz = note_to_hz(nm)
        t_on = idx * 0.042
        pn = -0.36 + idx * 0.12
        mix_add_linear(b, render_karplus_strong_note(hz, 0.36, 0.68, rng, mode="harp"), int(t_on * SR), pan=pn)
        mix_add_linear(b, render_celesta_note(hz * 2.0 if idx < 4 else hz, 0.32, 0.56, rng, musicbox=True), int((t_on + 0.01) * SR), pan=-pn * 0.7)
    b = apply_stereo_reverb(b, 0.32, 1.6, 0.80, 0.40, 8.0, circular=False)
    out["fever_on"] = master_stereo(b, -13.0, -2.5, 1.08, circular=False)

    # 17. upgrade.wav — warm ascending wood-marimba + celesta wood-bell chime
    b = _sfx_buf(0.50)
    for idx, (nm, pn) in enumerate([("C5", -0.18), ("E5", 0.0), ("G5", 0.18), ("C6", 0.0)]):
        hz = note_to_hz(nm)
        mix_add_linear(b, render_marimba_note(hz * 0.5, 0.15, 0.74, rng), int(idx * 0.058 * SR), pan=pn)
        mix_add_linear(b, render_celesta_note(hz, 0.20, 0.58, rng, musicbox=False), int((idx * 0.058 + 0.008) * SR), pan=-pn)
    b = apply_stereo_reverb(b, 0.22, 1.1, 0.72, 0.46, 6.0, circular=False)
    out["upgrade"] = master_stereo(b, -13.5, -2.5, 1.08, circular=False)

    # 18. build.wav — cozy warm wood placement thud + cheerful 2-note marimba confirm
    b = _sfx_buf(0.42)
    tn = int(0.11 * SR)
    tt = np.arange(tn) / SR
    thud_f = 185.0 * np.exp(-tt / 0.032) + 78.0
    thud_ph = np.cumsum(TAU * thud_f / SR)
    thud = 0.62 * np.sin(thud_ph) * np.exp(-tt / 0.024) + 0.26 * biquad_bandpass_resonator(rng.standard_normal(tn) * np.exp(-tt / 0.005), 340.0, 4.5)
    mix_add_linear(b, thud, 0, pan=0.0)
    mix_add_linear(b, render_marimba_note(523.25, 0.14, 0.68, rng), int(0.055 * SR), pan=-0.12)
    mix_add_linear(b, render_marimba_note(783.99, 0.18, 0.76, rng), int(0.125 * SR), pan=0.14)
    b = apply_stereo_reverb(b, 0.18, 0.9, 0.68, 0.50, 6.0, circular=False)
    out["build"] = master_stereo(b, -13.5, -2.5, 1.08, circular=False)

    # 19. door_open.wav — cozy wooden bakery door creak + overhead brass shop bell chime
    b = _sfx_buf(0.58)
    # Soft warm wood latch & short cozy creak (0..180ms)
    dn = int(0.18 * SR)
    dt = np.arange(dn) / SR
    creak_f = 240.0 + 75.0 * np.sin(TAU * 4.5 * dt)
    creak_ph = np.cumsum(TAU * creak_f / SR)
    creak = (0.28 * np.sin(creak_ph) + 0.14 * np.sin(2.0 * creak_ph)) * np.sin(math.pi * dt / 0.18) ** 1.4
    creak = biquad_bandpass_resonator(creak, 420.0, 2.2)
    mix_add_linear(b, creak, 0, pan=-0.18)
    # Overhead sweet brass bakery bell double-tinkle
    mix_add_linear(b, render_celesta_note(1396.91, 0.30, 0.76, rng, musicbox=True), int(0.10 * SR), pan=0.22)
    mix_add_linear(b, render_celesta_note(1760.00, 0.32, 0.64, rng, musicbox=True), int(0.21 * SR), pan=0.12)
    b = apply_stereo_reverb(b, 0.26, 1.3, 0.75, 0.45, 7.0, circular=False)
    out["door_open"] = master_stereo(b, -14.0, -2.5, 1.08, circular=False)

    # 20. error.wav — gentle muffled hollow wood-bonk (soft descending third, never harsh)
    b = _sfx_buf(0.28)
    mix_add_linear(b, render_marimba_note(293.66, 0.08, 0.64, rng), 0, pan=-0.08)
    mix_add_linear(b, render_marimba_note(246.94, 0.12, 0.56, rng), int(0.085 * SR), pan=0.08)
    b = butter_lowpass(b, 1450.0, order=2)
    out["error"] = master_stereo(b, -15.0, -3.0, 1.06, circular=False)

    # 21. balloon_pop.wav — crisp pastel rubber balloon pop + airy burst + tiny confetti rustle
    b = _sfx_buf(0.26)
    # Punchy rubber snap impulse
    pn = int(0.065 * SR)
    pt = np.arange(pn) / SR
    pop_body = 0.72 * np.sin(TAU * (165.0 * np.exp(-pt / 0.012) + 65.0) * pt) * np.exp(-pt / 0.011)
    pop_crack = butter_bandpass(rng.standard_normal(pn), 600.0, 5200.0, 2) * np.exp(-pt / 0.0065) * 0.95
    mix_add_linear(b, pop_body + pop_crack, 0, pan=0.0)
    # Tiny pastel confetti flutter tail
    cn = int(0.18 * SR)
    ct = np.arange(cn) / SR
    conf = butter_bandpass(rng.standard_normal(cn), 2200.0, 6800.0, 2) * np.sin(math.pi * ct / 0.18) * np.exp(-ct / 0.09) * 0.14
    mix_add_linear(b, conf, int(0.03 * SR), pan=0.14)
    b = apply_stereo_reverb(b, 0.16, 0.85, 0.66, 0.52, 5.0, circular=False)
    out["balloon_pop"] = master_stereo(b, -14.0, -2.5, 1.12, circular=False)

    # 22. eat_crunch.wav — cute caramelized sugar candy crunch nom-nom
    b = _sfx_buf(0.46)
    for bite_t, pan in [(0.02, -0.10), (0.21, 0.10)]:
        # Each bite = 5 micro-crystal fractures clustered within ~65ms + soft jaw resonance
        for k in range(6):
            sub_t = bite_t + k * 0.011 + rng.uniform(0.0, 0.006)
            fn = int(0.022 * SR)
            ft = np.arange(fn) / SR
            cr = butter_bandpass(rng.standard_normal(fn), rng.uniform(1400.0, 2800.0), rng.uniform(4400.0, 7400.0), 2)
            cr *= np.exp(-ft / rng.uniform(0.0018, 0.0045)) * rng.uniform(0.32, 0.62)
            mix_add_linear(b, cr, int(sub_t * SR), pan=pan + rng.uniform(-0.12, 0.12))
        mn = int(0.09 * SR)
        mt = np.arange(mn) / SR
        chew = biquad_bandpass_resonator(rng.standard_normal(mn) * np.sin(math.pi * mt / 0.09), 480.0, 3.5) * 0.34
        mix_add_linear(b, chew, int(bite_t * SR), pan=pan)
    b = apply_stereo_reverb(b, 0.10, 0.65, 0.60, 0.60, 4.0, circular=False)
    out["eat_crunch"] = master_stereo(b, -14.5, -2.8, 1.08, circular=False)

    # 23. event.wav — magical bakery bell + celesta chime notification
    b = _sfx_buf(0.60)
    mix_add_linear(b, render_celesta_note(1046.50, 0.28, 0.78, rng, musicbox=False), 0, pan=-0.16)
    mix_add_linear(b, render_celesta_note(1567.98, 0.34, 0.74, rng, musicbox=False), int(0.095 * SR), pan=0.16)
    mix_add_linear(b, render_celesta_note(2093.00, 0.36, 0.56, rng, musicbox=True), int(0.185 * SR), pan=0.0)
    b = apply_stereo_reverb(b, 0.30, 1.5, 0.78, 0.42, 8.0, circular=False)
    out["event"] = master_stereo(b, -13.5, -2.5, 1.06, circular=False)

    # 24. gacha_roll.wav — tactile gacha crank click-clack + capsule tumble + hopeful sparkle
    b = _sfx_buf(0.74)
    # 3 rotary mechanical crank ratchet clicks
    for idx, ct_s in enumerate([0.0, 0.075, 0.15]):
        rn = int(0.028 * SR)
        rt = np.arange(rn) / SR
        ck = biquad_bandpass_resonator(rng.standard_normal(rn) * np.exp(-rt / 0.003), 1200.0 + idx * 140.0, 4.0) * 0.55
        ck += 0.22 * np.sin(TAU * (620.0 + idx * 80.0) * rt) * np.exp(-rt / 0.007)
        mix_add_linear(b, ck, int(ct_s * SR), pan=-0.15 + idx * 0.10)
    # Hollow pastel plastic capsule tumble & bounce
    for bt_s, f_b, vel, pn in [(0.25, 420.0, 0.56, -0.14), (0.35, 510.0, 0.44, 0.16), (0.43, 590.0, 0.34, -0.06)]:
        bn = int(0.065 * SR)
        bt = np.arange(bn) / SR
        cap = (0.65 * np.sin(TAU * f_b * bt) + 0.35 * np.sin(TAU * f_b * 1.62 * bt)) * np.exp(-bt / 0.016) * vel
        mix_add_linear(b, cap, int(bt_s * SR), pan=pn)
    # Hopeful tiny sparkle chime at end
    mix_add_linear(b, render_celesta_note(1318.51, 0.20, 0.52, rng, musicbox=True), int(0.46 * SR), pan=-0.10)
    mix_add_linear(b, render_celesta_note(1975.53, 0.24, 0.58, rng, musicbox=True), int(0.53 * SR), pan=0.14)
    b = apply_stereo_reverb(b, 0.22, 1.1, 0.72, 0.48, 6.0, circular=False)
    out["gacha_roll"] = master_stereo(b, -13.5, -2.5, 1.08, circular=False)

    return out


# ==============================================================================
# PART 4: 8 ADORABLE FORMANT-SYNTHESIZED CUTE BUNNY VOCAL CHIRPS
# ==============================================================================


def _render_bunny_syllable(
    dur: float,
    f0_points: list[tuple[float, float]],
    formants: tuple[float, float, float],
    breathiness: float,
    rng: np.random.Generator,
    vibrato_hz: float = 5.5,
    vibrato_depth: float = 0.014,
) -> np.ndarray:
    """
    Adorable non-robotic plush animal vocal syllable (Animal Crossing / Usagi Shima aesthetic):
    - Soft rounded glottal harmonic source (warm fundamental + gentle 2nd/3rd + soft breath aspiration)
    - Smooth piecewise-cosine F0 pitch glide
    - 3 parallel resonant vocal-tract formant filters scaled for tiny cute bunny voice
    """
    n = max(64, int(round(dur * SR)))
    t = np.arange(n, dtype=np.float64) / SR
    r = t / max(1e-5, dur)

    # Interpolate smooth pitch contour
    xs = np.array([p[0] for p in f0_points], dtype=np.float64)
    ys = np.array([p[1] for p in f0_points], dtype=np.float64)
    f0 = np.interp(r, xs, ys)
    # Gentle organic micro-vibrato
    f0 = f0 * (1.0 + vibrato_depth * np.sin(TAU * vibrato_hz * t) * np.sin(math.pi * r))

    # Instantaneous phase & warm soft glottal excitation (zero harsh buzz)
    ph = np.cumsum(TAU * f0 / SR)
    glottal = (
        0.64 * np.sin(ph)
        + 0.24 * np.sin(2.0 * ph + 0.2)
        + 0.09 * np.sin(3.0 * ph + 0.5)
        + 0.03 * np.sin(4.0 * ph + 0.9)
    )
    # Plush breathy aspiration
    breath = butter_bandpass(rng.standard_normal(n), 900.0, 4200.0, order=2) * breathiness
    src = glottal + breath

    # 3 parallel miniature vocal-tract formants (warm & silky Q)
    f1, f2, f3 = formants
    y = (
        0.58 * biquad_bandpass_resonator(src, f1, 4.2)
        + 0.30 * biquad_bandpass_resonator(src, f2, 5.5)
        + 0.12 * biquad_bandpass_resonator(src, f3, 6.5)
        + 0.32 * glottal  # direct fundamental warmth keeps cute squeak pure & cozy
    )

    # Smooth silky syllable envelope
    env = (np.sin(math.pi * r) ** 0.85) * (1.0 - np.exp(-t / 0.008))
    y = butter_lowpass(y * env, 4600.0, order=2)
    return y


def build_all_voices() -> dict[str, np.ndarray]:
    rng = np.random.default_rng(40404)
    out: dict[str, np.ndarray] = {}

    def assemble(syllables: list[tuple[float, np.ndarray, float]], total_dur: float) -> np.ndarray:
        b = _sfx_buf(total_dur)
        for onset, wav, pan in syllables:
            mix_add_linear(b, wav, int(onset * SR), pan=pan)
        b = apply_stereo_reverb(b, wet=0.16, rt_sec=0.85, room_size=0.64, damp=0.55, predelay_ms=5.0, circular=False)
        return master_stereo(b, target_lufs=-14.5, peak_ceiling_db=-3.0, warm_drive=1.05, circular=False)

    # 1. bunny_hello.wav — welcoming bright two-syllable "pyu-pyu!"
    s1 = _render_bunny_syllable(0.11, [(0.0, 560), (0.55, 840), (1.0, 740)], (640, 2100, 3400), 0.14, rng)
    s2 = _render_bunny_syllable(0.14, [(0.0, 640), (0.60, 980), (1.0, 900)], (680, 2450, 3600), 0.16, rng)
    out["bunny_hello"] = assemble([(0.01, s1, -0.06), (0.14, s2, 0.06)], 0.35)

    # 2. bunny_happy.wav — bubbly 3-chirp bouncing "pii-po-pii!"
    s1 = _render_bunny_syllable(0.095, [(0.0, 620), (0.6, 880), (1.0, 780)], (620, 2500, 3500), 0.12, rng)
    s2 = _render_bunny_syllable(0.085, [(0.0, 560), (0.5, 720), (1.0, 650)], (580, 1450, 3100), 0.12, rng)
    s3 = _render_bunny_syllable(0.14, [(0.0, 680), (0.55, 1040), (1.0, 940)], (660, 2650, 3700), 0.15, rng)
    out["bunny_happy"] = assemble([(0.01, s1, -0.08), (0.115, s2, 0.0), (0.215, s3, 0.08)], 0.42)

    # 3. bunny_eat.wav — adorable cozy "mnyam-mnyam-pyu!"
    s1 = _render_bunny_syllable(0.09, [(0.0, 480), (0.5, 590), (1.0, 520)], (520, 1280, 2800), 0.18, rng)
    s2 = _render_bunny_syllable(0.09, [(0.0, 510), (0.5, 620), (1.0, 540)], (540, 1340, 2850), 0.18, rng)
    s3 = _render_bunny_syllable(0.12, [(0.0, 600), (0.65, 860), (1.0, 800)], (600, 2150, 3300), 0.14, rng)
    out["bunny_eat"] = assemble([(0.01, s1, -0.04), (0.12, s2, 0.04), (0.24, s3, 0.0)], 0.43)

    # 4. bunny_sleepy.wav — dreamy breathy sighing yawn "fuwaaa~"
    s1 = _render_bunny_syllable(0.13, [(0.0, 460), (0.6, 610), (1.0, 570)], (480, 1180, 2650), 0.24, rng, vibrato_hz=4.5)
    s2 = _render_bunny_syllable(0.32, [(0.0, 580), (0.35, 520), (0.75, 420), (1.0, 360)], (560, 1320, 2750), 0.28, rng, vibrato_hz=4.2, vibrato_depth=0.018)
    out["bunny_sleepy"] = assemble([(0.01, s1, -0.04), (0.13, s2, 0.04)], 0.52)

    # 5. bunny_cheese.wav — upbeat cheerful camera pose "pii-su!"
    s1 = _render_bunny_syllable(0.15, [(0.0, 680), (0.5, 960), (1.0, 920)], (640, 2650, 3650), 0.14, rng)
    s2 = _render_bunny_syllable(0.11, [(0.0, 820), (0.5, 760), (1.0, 860)], (560, 1750, 3250), 0.20, rng)
    out["bunny_cheese"] = assemble([(0.01, s1, -0.05), (0.17, s2, 0.05)], 0.36)

    # 6. bunny_yay.wav — joyful celebratory rising trill "pyaaa-y!"
    s1 = _render_bunny_syllable(0.08, [(0.0, 600), (1.0, 820)], (760, 1850, 3300), 0.13, rng)
    s2 = _render_bunny_syllable(0.24, [(0.0, 740), (0.45, 1080), (0.80, 1020), (1.0, 960)], (820, 2250, 3550), 0.16, rng, vibrato_hz=7.2, vibrato_depth=0.022)
    out["bunny_yay"] = assemble([(0.01, s1, -0.06), (0.085, s2, 0.06)], 0.40)

    # 7. bunny_cozy.wav — warm affectionate humming purr-coo "muuu~pyu"
    s1 = _render_bunny_syllable(0.24, [(0.0, 440), (0.45, 510), (1.0, 470)], (450, 1080, 2550), 0.22, rng, vibrato_hz=6.0, vibrato_depth=0.018)
    s2 = _render_bunny_syllable(0.13, [(0.0, 540), (0.60, 760), (1.0, 690)], (560, 1950, 3200), 0.16, rng)
    out["bunny_cozy"] = assemble([(0.01, s1, -0.05), (0.24, s2, 0.05)], 0.44)

    # 8. bunny_giggle.wav — adorable sparkling 4-note bunny titter "hi-hi-hi-hii!"
    giggles = []
    for idx, (base_f, dur_g) in enumerate([(720, 0.070), (790, 0.070), (860, 0.075), (930, 0.105)]):
        sg = _render_bunny_syllable(
            dur_g,
            [(0.0, base_f), (0.55, base_f * 1.24), (1.0, base_f * 1.08)],
            (620, 2550, 3600),
            0.20,
            rng,
        )
        giggles.append((0.01 + idx * 0.082, sg, -0.10 + idx * 0.065))
    out["bunny_giggle"] = assemble(giggles, 0.44)

    return out


# ==============================================================================
# MAIN STUDIO PIPELINE
# ==============================================================================


def main() -> int:
    t0 = time.perf_counter()
    records: list[dict[str, Any]] = []

    print("=== Candy Bunny Tower: Physical-Model ASMR & Felt-Piano Studio ===")
    print(f"Output root: {AUDIO_ROOT}")

    # 1. Generate 12 Healing Cozy BGM Tracks
    print("\n[1/4] Rendering 12 Healing Cozy BGM Tracks (44.1kHz Stereo, -14 LUFS)...")
    for spec in build_bgm_specs():
        st = synthesize_bgm_track(spec)
        info = write_wav_stereo(BGM_DIR / f"{spec['id']}.wav", st)
        info["cat"] = "bgm"
        records.append(info)
        print(
            f"  + bgm/{info['path'].name:<28} {info['dur']:5.2f}s | "
            f"peak={info['peak']:.3f} | {info['lufs']:5.1f} LUFS | seam={info['seam']:.4f} | {info['bytes']/1024:6.1f} KB"
        )

    # 2. Generate 8 True Physical-Model Stereo ASMR Ambient Loops
    print("\n[2/4] Rendering 8 Physical-Model Stereo ASMR Ambient Loops (44.1kHz Stereo)...")
    ambient_builders = [
        ("asmr_simmer_pot", synth_asmr_simmer_pot),
        ("asmr_rain_window", synth_asmr_rain_window),
        ("asmr_hearth_crackle", synth_asmr_hearth_crackle),
        ("asmr_night_crickets", synth_asmr_night_crickets),
        ("asmr_chopping_board", synth_asmr_chopping_board),
        ("asmr_soda_fizz", synth_asmr_soda_fizz),
        ("asmr_wind_chimes", synth_asmr_wind_chimes),
        ("asmr_pond_ripples", synth_asmr_pond_ripples),
    ]
    for name, fn in ambient_builders:
        st = fn()
        info = write_wav_stereo(AMBIENT_DIR / f"{name}.wav", st)
        info["cat"] = "ambient"
        records.append(info)
        print(
            f"  + ambient/{info['path'].name:<24} {info['dur']:5.2f}s | "
            f"peak={info['peak']:.3f} | {info['lufs']:5.1f} LUFS | seam={info['seam']:.4f} | {info['bytes']/1024:6.1f} KB"
        )

    # 3. Generate 24 Tactile Acoustic Foley SFX Clips
    print("\n[3/4] Rendering 24 Tactile Acoustic Foley SFX Clips (44.1kHz Stereo)...")
    for name, st in build_all_sfx().items():
        info = write_wav_stereo(SFX_DIR / f"{name}.wav", st)
        info["cat"] = "sfx"
        records.append(info)
        print(
            f"  + sfx/{info['path'].name:<28} {info['dur']:5.2f}s | "
            f"peak={info['peak']:.3f} | {info['lufs']:5.1f} LUFS | {info['bytes']/1024:5.1f} KB"
        )

    # 4. Generate 8 Adorable Cute Bunny Vocal Chirps
    print("\n[4/4] Rendering 8 Cute Formant-Synthesized Bunny Vocal Chirps (44.1kHz Stereo)...")
    for name, st in build_all_voices().items():
        info = write_wav_stereo(VOICE_DIR / f"{name}.wav", st)
        info["cat"] = "voice"
        records.append(info)
        print(
            f"  + voice/{info['path'].name:<26} {info['dur']:5.2f}s | "
            f"peak={info['peak']:.3f} | {info['lufs']:5.1f} LUFS | {info['bytes']/1024:5.1f} KB"
        )

    elapsed = time.perf_counter() - t0
    total_bytes = sum(r["bytes"] for r in records)
    counts = {c: sum(1 for r in records if r["cat"] == c) for c in ("bgm", "ambient", "sfx", "voice")}
    max_peak = max(r["peak"] for r in records)
    max_loop_seam = max(r["seam"] for r in records if r["cat"] in ("bgm", "ambient"))

    print("\n=== STUDIO RENDER COMPLETE ===")
    print(
        f"Generated {len(records)} WAV files "
        f"(BGM={counts['bgm']}, Ambient={counts['ambient']}, SFX={counts['sfx']}, Voice={counts['voice']})"
    )
    print(f"Total size: {total_bytes / (1024 * 1024):.2f} MB | Elapsed: {elapsed:.2f}s")
    print(f"Global Max Peak: {max_peak:.4f} (< 0.99 OK) | Max Loop Seam Delta: {max_loop_seam:.5f}")

    # Strict self-verification pass: reopen every WAV header & verify PCM integrity
    bad = 0
    for r in records:
        p: Path = r["path"]
        with wave.open(str(p), "rb") as wf:
            ch, sw, fr, nf = wf.getnchannels(), wf.getsampwidth(), wf.getframerate(), wf.getnframes()
            raw = wf.readframes(nf)
        arr = np.frombuffer(raw, dtype="<i2").astype(np.float64) / 32768.0
        pk = float(np.max(np.abs(arr))) if arr.size else 0.0
        rms = float(np.sqrt(np.mean(arr * arr))) if arr.size else 0.0
        if ch != 2 or sw != 2 or fr != SR or nf <= 0 or not np.all(np.isfinite(arr)) or pk >= 0.99 or rms < 1e-4:
            print(f"  [FAIL] {p}: ch={ch} sw={sw} fr={fr} nf={nf} pk={pk} rms={rms}", file=sys.stderr)
            bad += 1
    if bad > 0:
        print(f"VERIFICATION FAILED: {bad} files invalid!", file=sys.stderr)
        return 1
    print(f"ALL {len(records)} WAV FILES PASSED HEADER, PEAK, RMS & FINITE-SAMPLE VERIFICATION!")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
