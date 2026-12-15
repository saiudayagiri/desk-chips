#!/usr/bin/env python3
"""Makes DeskChips' chimes from scratch (pure Python, no samples), so they're ours to share under MIT.

    python3 tools/make_chimes.py

Writes Resources/Sounds/<name>.wav for the app and docs/sounds/<name>.wav for the website.
"""
import math, os, struct, wave

RATE = 44100
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

def note(name):
    """'C5' -> Hz."""
    steps = {"C": -9, "D": -7, "E": -5, "F": -4, "G": -2, "A": 0, "B": 2}
    letter, sharp, octave = name[0], name[1:-1] == "#", int(name[-1])
    return 440 * 2 ** ((steps[letter] + sharp + 12 * (octave - 4)) / 12)

def tone(freq, length, partials, decay, attack=0.004):
    """A struck tone: sine partials (ratio, level) that fade out together."""
    n = int(RATE * length)
    out = []
    for i in range(n):
        t = i / RATE
        env = min(t / attack, 1) * math.exp(-t / decay)
        out.append(env * sum(level * math.sin(2 * math.pi * freq * ratio * t) for ratio, level in partials))
    return out

MARIMBA = [(1, 1.0), (4, 0.25), (9.9, 0.05)]
BELL = [(1, 1.0), (2.0, 0.45), (2.76, 0.3), (5.4, 0.12), (8.9, 0.05)]
PLUCK = [(1, 1.0), (2, 0.5), (3, 0.25), (4, 0.12)]
SOFT = [(1, 1.0), (2, 0.15)]

def melody(events, length):
    """events: (start seconds, freq, partials, decay, level)."""
    buf = [0.0] * int(RATE * length)
    for start, freq, partials, decay, level in events:
        s = tone(freq, length - start, partials, decay)
        o = int(start * RATE)
        for i, v in enumerate(s):
            if o + i < len(buf):
                buf[o + i] += v * level
    return buf

CHIMES = {
    # A rising three-note marimba: the default.
    "Rise": melody([(0.00, note("C5"), MARIMBA, 0.35, 1), (0.16, note("E5"), MARIMBA, 0.35, 1),
                    (0.32, note("G5"), MARIMBA, 0.6, 1)], 1.3),
    # Two notes down, like a doorbell.
    "Ding-dong": melody([(0.00, note("E5"), BELL, 0.5, 1), (0.42, note("C5"), BELL, 0.8, 1)], 1.6),
    # One clear bell strike.
    "Bell": melody([(0.00, note("A5"), BELL, 0.7, 1)], 1.4),
    # A quick, bright four-note run.
    "Sparkle": melody([(0.00, note("G5"), MARIMBA, 0.25, 0.9), (0.09, note("B5"), MARIMBA, 0.25, 0.9),
                       (0.18, note("D6"), MARIMBA, 0.25, 0.9), (0.27, note("G6"), MARIMBA, 0.45, 0.9)], 1.1),
    # Two plucked notes, low and gentle.
    "Pluck": melody([(0.00, note("A4"), PLUCK, 0.22, 1), (0.20, note("E5"), PLUCK, 0.35, 1)], 1.0),
    # A soft, slow pair for quiet rooms.
    "Soft": melody([(0.00, note("F5"), SOFT, 0.5, 0.8), (0.30, note("C6"), SOFT, 0.7, 0.7)], 1.5),
}

def write(path, samples, peak=0.6):
    top = max(abs(v) for v in samples) or 1
    fade = int(RATE * 0.03)
    for i in range(fade):   # no click at the end
        samples[-1 - i] *= i / fade
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with wave.open(path, "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(v / top * peak * 32767)) for v in samples))

if __name__ == "__main__":
    for name, samples in CHIMES.items():
        file = name.lower().replace(" ", "-") + ".wav"
        for folder in ("Resources/Sounds", "docs/sounds"):
            write(os.path.join(ROOT, folder, file), list(samples))
        print("wrote", file)
