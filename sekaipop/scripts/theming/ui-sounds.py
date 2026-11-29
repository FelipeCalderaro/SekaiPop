#!/usr/bin/env python3
"""Synthesises the keycap sounds UiSounds.qml plays (assets/sounds/ui/<set>/<event>.wav).

    python3 scripts/theming/ui-sounds.py            (run from the sekaipop folder)

Stdlib only, so the sounds are reproducible and tweakable here instead of being
opaque binaries. Each set is one "material"; each event one gesture:

    press    the cap lands on its shadow (a short thock)
    tick     a switch thumb overshoots (a higher click)
    pop      something grows out of its source (pitch rises)
    swallow  it shrinks back in (pitch falls)
    buzz     the phone's notification shake (a short rattle)
"""
import math
import os
import random
import struct
import wave

RATE = 22050
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "sounds", "ui")

# base: pitch multiplier, wave: sine|tri|square, noise: click grit 0..1,
# lp: one-pole low-pass 0..1 (lower = duller), decay: tail length multiplier
SETS = {
    "thock":   dict(base=1.0, wave="sine",   noise=0.35, lp=0.35, decay=1.0),   # Leo/need, VBS, mono, default
    "bubbly":  dict(base=1.6, wave="sine",   noise=0.05, lp=0.8,  decay=1.2),   # MORE MORE JUMP!
    "lofi":    dict(base=0.7, wave="tri",    noise=0.25, lp=0.12, decay=1.4),   # Nightcord at 25:00
    "chip":    dict(base=1.3, wave="square", noise=0.0,  lp=0.5,  decay=0.8),   # Wonderlands×Showtime
    "crystal": dict(base=2.2, wave="sine",   noise=0.02, lp=0.9,  decay=1.6),   # Virtual Singer
}

# (f0 Hz, f1 Hz, ms, gain): a sweep from f0 to f1
EVENTS = {
    "press":   (190, 95, 55, 0.9),
    "tick":    (1250, 1100, 18, 0.45),
    "pop":     (330, 880, 75, 0.55),
    "swallow": (720, 240, 85, 0.5),
    "buzz":    (140, 140, 120, 0.4),
}


def osc(kind, phase):
    s = math.sin(phase)
    if kind == "square":
        return 0.6 if s >= 0 else -0.6
    if kind == "tri":
        return (2 / math.pi) * math.asin(s)
    return s


def render(set_, event):
    f0, f1, ms, gain = EVENTS[event]
    f0 *= set_["base"]
    f1 *= set_["base"]
    n = int(RATE * ms * set_["decay"] / 1000)
    rnd = random.Random(event)          # same grit every run
    out, phase, lp = [], 0.0, 0.0
    for i in range(n):
        t = i / max(1, n - 1)
        f = f0 + (f1 - f0) * (1 - (1 - t) ** 2)
        phase += 2 * math.pi * f / RATE
        env = min(1.0, i / (RATE * 0.002)) * (1 - t) ** 2.5   # 2 ms attack, curved tail
        v = osc(set_["wave"], phase)
        if event == "buzz":
            v *= 0.5 + 0.5 * math.copysign(1, math.sin(2 * math.pi * 30 * i / RATE))   # a 30 Hz rattle
        click = (rnd.random() * 2 - 1) * set_["noise"] * max(0.0, 1 - i / (RATE * 0.008))
        lp += set_["lp"] * ((v + click) - lp)
        out.append(lp * env * gain)
    peak = max(1e-9, max(abs(x) for x in out))
    return [x / peak * gain for x in out]


def main():
    for name, s in SETS.items():
        d = os.path.join(OUT, name)
        os.makedirs(d, exist_ok=True)
        for ev in EVENTS:
            with wave.open(os.path.join(d, ev + ".wav"), "wb") as w:
                w.setnchannels(1)
                w.setsampwidth(2)
                w.setframerate(RATE)
                w.writeframes(b"".join(struct.pack("<h", int(x * 32000)) for x in render(s, ev)))
    # a second of silence: event-volume.sh plays it to set the notification sounds' volume
    with wave.open(os.path.join(OUT, "silence.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"\0\0" * RATE)
    print("wrote", len(SETS) * len(EVENTS), "sounds to", os.path.normpath(OUT))


if __name__ == "__main__":
    main()
