"""Synthesized soundtrack, timed to render.TIMELINE.

Usage: python3 audio.py out.wav
Everything is generated procedurally with numpy/scipy (no samples).
"""
import math
import sys

import numpy as np
from scipy.signal import butter, sosfilt

import physics as P
import render as R

SR = 48000
RNG = np.random.default_rng(7)
IMPACT_GAIN = {20: 0.38, 40: 0.58, 80: 0.85, 100: 1.0}


def bp(x, lo, hi, order=2):
    return sosfilt(butter(order, [lo, hi], btype='band', fs=SR, output='sos'), x)


def lp(x, fc, order=2):
    return sosfilt(butter(order, fc, btype='low', fs=SR, output='sos'), x)


def hp(x, fc, order=2):
    return sosfilt(butter(order, fc, btype='high', fs=SR, output='sos'), x)


def tvec(dur):
    return np.arange(int(dur * SR)) / SR


def noise(dur):
    return RNG.normal(0, 1, int(dur * SR))


def env_ad(t, a, d):
    """Attack (linear) then exponential decay with time-constant d."""
    e = np.where(t < a, t / max(a, 1e-4), np.exp(-(t - a) / d))
    return e


class Mix:
    def __init__(self, total):
        self.n = int(total * SR) + SR
        self.L = np.zeros(self.n)
        self.R = np.zeros(self.n)

    def add(self, sig, t0, gain=1.0, pan=0.0):
        i0 = int(round(t0 * SR))
        if i0 >= self.n:
            return
        if i0 < 0:
            sig = sig[-i0:]
            i0 = 0
        sig = sig[:self.n - i0]
        th = (pan + 1) * math.pi / 4
        self.L[i0:i0 + len(sig)] += gain * math.cos(th) * sig
        self.R[i0:i0 + len(sig)] += gain * math.sin(th) * sig

    def add_st(self, l, r, t0, gain=1.0):
        self.add(l, t0, gain, -1.0)
        self.add(r, t0, gain, 1.0)


# ---------------------------------------------------------------- sound recipes
def tick(freq=1800, dur=0.05):
    t = tvec(dur)
    return np.sin(2 * math.pi * freq * t) * np.exp(-t / 0.012)


def blip(freq, dur=0.18):
    t = tvec(dur)
    s = np.sin(2 * math.pi * freq * t) + 0.3 * np.sin(4 * math.pi * freq * t)
    return s * env_ad(t, 0.004, 0.05)


def car_approach(kmh, dur):
    """Tyre roar + engine tone, crescendo into the impact; ends abruptly."""
    t = tvec(dur)
    x = t / dur
    v = kmh / 100
    roar = bp(noise(dur), 250 + 500 * v, 2200 + 2500 * v)
    f = 35 + 75 * v + 25 * v * x
    ph = 2 * math.pi * np.cumsum(f) / SR
    engine = lp(np.sign(np.sin(ph)) * 0.6 + np.sin(2 * ph) * 0.4, 600)
    e = x ** 2.2
    s = (0.55 * roar / (np.std(roar) + 1e-9) + 0.35 * engine) * e
    s[-int(0.004 * SR):] *= np.linspace(1, 0, int(0.004 * SR))
    return s * (0.35 + 0.65 * v)


def impact(kmh, dur=2.2):
    """Real-time crash: thump + crunch + metal ring (+ glass at high speed)."""
    t = tvec(dur)
    v = kmh / 100
    f = 34 + 70 * np.exp(-t / 0.06)
    thump = np.sin(2 * math.pi * np.cumsum(f) / SR) * env_ad(t, 0.002, 0.22 + 0.15 * v)
    crunch = bp(noise(dur), 180, 6000) * env_ad(t, 0.001, 0.05 + 0.10 * v)
    crunch /= np.max(np.abs(crunch)) + 1e-9
    # crackle: sparse grains over the crush period
    crackle = np.zeros_like(t)
    n_gr = int(30 + 160 * v)
    for _ in range(n_gr):
        i = int(abs(RNG.normal(0, 0.06 + 0.06 * v)) * SR)
        if i < len(t) - 400:
            g = RNG.normal(0, 1, 400) * np.exp(-np.arange(400) / 60) * RNG.uniform(0.3, 1.0)
            crackle[i:i + 400] += g
    crackle = bp(crackle, 600, 7000) * 0.5
    ring = np.zeros_like(t)
    for fr, tau, a in ((410, 0.45, 1.0), (623, 0.35, 0.7), (1187, 0.25, 0.5), (1731, 0.2, 0.4), (2650, 0.12, 0.3)):
        ring += a * np.sin(2 * math.pi * fr * (1 + 0.004 * np.sin(2 * math.pi * 5 * t)) * t + RNG.uniform(0, 6.3)) * \
            np.exp(-t / tau)
    ring *= 0.12 * (0.5 + v)
    s = 1.0 * thump + 0.55 * crunch + 0.6 * crackle + ring
    if kmh >= 80:
        glass = np.zeros_like(t)
        for _ in range(int(40 * v)):
            i = int(RNG.uniform(0.02, 0.6) * SR)
            fr = RNG.uniform(3000, 8000)
            n = int(0.06 * SR)
            if i + n < len(t):
                tt = np.arange(n) / SR
                glass[i:i + n] += np.sin(2 * math.pi * fr * tt) * np.exp(-tt / 0.012) * RNG.uniform(0.2, 0.6)
        s += 0.35 * glass
    return s


def slow_boom(kmh, dur=3.0, bright=1.0):
    """Time-stretched impact: deep boom + low metal groan."""
    t = tvec(dur)
    v = kmh / 100
    boom = lp(noise(dur), 140 + 120 * bright, 4) * env_ad(t, 0.04, 0.55 + 0.6 * v)
    boom /= np.max(np.abs(boom)) + 1e-9
    sub = np.sin(2 * math.pi * (26 + 10 * np.exp(-t / 0.4)) * t) * env_ad(t, 0.03, 0.9 + 0.6 * v)
    groan = np.zeros_like(t)
    for fr in (62, 93, 141):
        wob = 1 + 0.03 * np.sin(2 * math.pi * (0.7 + RNG.uniform(0, 0.6)) * t)
        groan += np.sin(2 * math.pi * fr * wob * t * (1 - 0.08 * t / dur))
    groan = lp(groan, 400) * env_ad(t, 0.25, 0.9) * 0.18 * v
    return 0.9 * boom + 0.55 * sub + groan


def airbag_whump(dur=1.2, muffle=1.0):
    t = tvec(dur)
    s = lp(noise(dur), 260 + 700 * muffle, 2) * env_ad(t, 0.02, 0.18)
    s /= np.max(np.abs(s)) + 1e-9
    hiss = bp(noise(dur), 1500, 6000) * env_ad(t, 0.01, 0.35) * 0.15 * muffle
    pop = np.sin(2 * math.pi * 70 * t) * env_ad(t, 0.005, 0.12)
    return 0.8 * s + hiss + 0.5 * pop


def pretensioner(dur=0.25):
    t = tvec(dur)
    return hp(noise(dur), 1800) * env_ad(t, 0.005, 0.04) * 0.6


def pad(dur, freqs, lfo=0.13):
    t = tvec(dur)
    s = np.zeros_like(t)
    for j, f in enumerate(freqs):
        s += np.sin(2 * math.pi * f * t + j) * (0.6 + 0.4 * np.sin(2 * math.pi * lfo * (j + 1) * t + j))
    a = np.minimum(1, np.minimum(t / 0.8, (dur - t) / 0.8))
    return lp(s / len(freqs), 1200) * np.clip(a, 0, 1)


def riser(dur):
    t = tvec(dur)
    x = t / dur
    s = bp(noise(dur), 400, 5000) * x ** 3
    return s / (np.std(s) + 1e-9) * 0.25


# ---------------------------------------------------------------- build
def build(total):
    m = Mix(total)
    # 1. lab ambience for the whole film (decorrelated brown noise + hum)
    amb_l = lp(np.cumsum(noise(total + 1)) * 0.02, 180)
    amb_r = lp(np.cumsum(noise(total + 1)) * 0.02, 180)
    amb_l -= lp(amb_l, 15)
    amb_r -= lp(amb_r, 15)
    k = 0.05 / (np.std(amb_l) + 1e-9)
    m.add_st(amb_l * k, amb_r * k, 0.0)
    th = tvec(total + 1)
    hum = 0.012 * (np.sin(2 * math.pi * 50 * th) + 0.4 * np.sin(2 * math.pi * 100 * th))
    m.add(hum, 0.0)

    for s0, dur, fn, kw in R.TIMELINE:
        name = fn.__name__
        kmh = kw.get('kmh')
        if name != 'scene_ext_slow':
            m.add(tick(), s0 + 0.02, 0.10, pan=0.3)
        if name == 'scene_title':
            m.add(pad(dur + 0.5, [55, 82.4, 110, 164.8]), s0, 0.10)
            m.add(slow_boom(40, 3.0, 0.3), s0 + 0.25, 0.30)
        elif name == 'scene_setup':
            m.add(pad(dur, [55, 73.4, 110, 146.8]), s0, 0.07)
            for j in range(4):
                m.add(blip(440 * 2 ** (j * 4 / 12)), s0 + 3.0 + j * 0.35, 0.06, pan=-0.3 + 0.2 * j)
        elif name == 'scene_approach':
            t_imp = s0 + dur - 0.40
            pre = 1.45
            m.add(car_approach(kmh, pre), t_imp - pre, 0.55, pan=-0.15)
            g = IMPACT_GAIN[kmh]
            m.add(impact(kmh), t_imp, 0.95 * g, pan=0.15)
            m.add(riser(0.7), t_imp - 0.7, 0.10 * g)
        elif name == 'scene_ext_slow':
            T0, T1, run = -0.004, 0.140, dur - 0.25
            lt0 = (0 - T0) / (T1 - T0) * run
            g = IMPACT_GAIN[kmh]
            m.add(slow_boom(kmh, 3.2), s0 + lt0, 0.75 * g, pan=0.2)
            td = P.Scenario(kmh).t_deploy
            if td is not None:
                m.add(airbag_whump(muffle=0.4), s0 + (td - T0) / (T1 - T0) * run, 0.35)
        elif name == 'scene_cabin':
            T0, T1, run = -0.010, 0.190, dur - 0.2
            g = IMPACT_GAIN[kmh]
            m.add(slow_boom(kmh, 4.0, 0.6), s0 + (0 - T0) / (T1 - T0) * run, 0.55 * g)
            m.add(pretensioner(), s0 + (0.008 - T0) / (T1 - T0) * run, 0.25, pan=-0.4)
            td = P.Scenario(kmh).t_deploy
            if td is not None:
                m.add(airbag_whump(muffle=1.0), s0 + (td - T0) / (T1 - T0) * run, 0.55, pan=0.25)
        elif name == 'scene_anatomy':
            g = IMPACT_GAIN[kmh]
            m.add(slow_boom(kmh, 3.5, 0.15), s0 + 0.03, 0.40 * g)
            m.add(pad(dur, [110, 164.8, 220], lfo=0.4), s0, 0.05)
            # sonar-like scan pings
            for j in range(3):
                m.add(blip(1320, 0.5) * 0.6, s0 + 0.6 + j * 1.3, 0.04, pan=0.5 - 0.5 * j)
        elif name == 'scene_grid':
            m.add(pad(dur + 0.3, [55, 82.4, 110, 130.8]), s0, 0.09)
            for kk in P.SPEEDS:
                m.add(slow_boom(kk, 3.0, 0.2), s0 + 0.5 + 0.03 * P.SPEEDS.index(kk), 0.14 * IMPACT_GAIN[kk])
        elif name == 'scene_chart':
            m.add(pad(dur + 0.3, [55, 82.4, 110, 146.8]), s0, 0.08)
            for j in range(5):
                for i in range(4):
                    m.add(blip(330 * 2 ** ((i * 3 + j) / 12), 0.12), s0 + 0.6 + j * 0.25 + i * 0.12,
                          0.035, pan=-0.6 + 0.3 * j)
        elif name == 'scene_end':
            m.add(pad(dur, [55, 82.4, 110, 164.8, 220]), s0, 0.10)

    L, Rr = m.L[:int(total * SR)], m.R[:int(total * SR)]
    # master: fades, soft clip, normalize
    n = len(L)
    fade_in = np.clip(np.arange(n) / (0.8 * SR), 0, 1)
    fade_out = np.clip((n - np.arange(n)) / (2.0 * SR), 0, 1)
    L *= fade_in * fade_out
    Rr *= fade_in * fade_out
    peak = max(np.max(np.abs(L)), np.max(np.abs(Rr)))
    L, Rr = L / peak * 1.4, Rr / peak * 1.4
    L, Rr = np.tanh(L), np.tanh(Rr)
    peak = max(np.max(np.abs(L)), np.max(np.abs(Rr)))
    return np.stack([L, Rr], 1) / peak * 0.89


def write_wav(path, x):
    import wave
    pcm = (np.clip(x, -1, 1) * 32767).astype('<i2')
    with wave.open(path, 'wb') as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


if __name__ == '__main__':
    out = sys.argv[1] if len(sys.argv) > 1 else 'soundtrack.wav'
    x = build(R.TOTAL)
    write_wav(out, x)
    print(f"wrote {out}: {len(x) / SR:.1f}s, rms {np.sqrt(np.mean(x ** 2)):.3f}")
