#!/usr/bin/env python3
"""Makes Sotto's sounds from scratch (Resources/Sounds). Run it again after changing a note.

Everything is in A major, built from soft sine "glass" tones, so the sounds
belong together: `start` rises, `stop` answers it, `wake` is the welcome.
"""
import array, math, os, subprocess, sys, tempfile, wave

RATE = 44_100
OUT = os.path.join(os.path.dirname(__file__), "..", "Resources", "Sounds")
TAU = 2 * math.pi


def silence(seconds):
    return [0.0] * int(seconds * RATE)


def tone(buf, at, freq, gain, decay, attack=0.004, length=None):
    """A struck glass tone: a sine with two quick, quiet overtones."""
    first = int(at * RATE)
    n = min(len(buf) - first, int((length or decay * 7) * RATE))
    for i in range(max(0, n)):
        t = i / RATE
        rise = 0.5 - 0.5 * math.cos(math.pi * min(1, t / attack))
        body = math.sin(TAU * freq * t) * math.exp(-t / decay)
        body += 0.22 * math.sin(TAU * freq * 2.003 * t) * math.exp(-t / (decay * 0.45))
        body += 0.07 * math.sin(TAU * freq * 3.01 * t) * math.exp(-t / (decay * 0.2))
        buf[first + i] += gain * rise * body


def room(buf, size=1.0, wet=0.25, feedback=0.72):
    """A small reverb: four damped echoes at unrelated lengths."""
    out = list(buf)
    for ms in (29.7, 37.1, 41.1, 43.7):
        d = int(ms * size / 1000 * RATE)
        line, low = [0.0] * d, 0.0
        for i, x in enumerate(buf):
            y = line[i % d]
            low += 0.35 * (y - low)
            line[i % d] = x + low * feedback
            out[i] += y * wet / 2
    return out


def fade(buf, seconds):
    n = int(seconds * RATE)
    for i in range(n):
        buf[-1 - i] *= 0.5 - 0.5 * math.cos(math.pi * i / n)
    return buf


def save(name, channels, peak, compress=False):
    top = max(max(abs(s) for s in c) for c in channels) or 1
    frames = array.array("h", (int(s / top * peak * 32767) for frame in zip(*channels) for s in frame))
    if sys.byteorder == "big":
        frames.byteswap()
    wav = os.path.join(tempfile.mkdtemp() if compress else OUT, f"{name}.wav")
    with wave.open(wav, "wb") as f:
        f.setnchannels(len(channels)); f.setsampwidth(2); f.setframerate(RATE)
        f.writeframes(frames.tobytes())
    if compress:
        subprocess.run(["afconvert", "-f", "m4af", "-d", "aac", "-b", "128000", wav,
                        os.path.join(OUT, f"{name}.m4a")], check=True)


A4, CS5, E5, B5, A5, E6 = 440.0, 554.37, 659.26, 987.77, 880.0, 1318.51

# Listening: two quick notes up. Short, so it's over before you speak.
b = silence(0.30); tone(b, 0, E5, 0.8, 0.045); tone(b, 0.055, A5, 1, 0.06)
save("start", [fade(b, 0.05)], 0.5)

# Done: the same two notes, coming home.
b = silence(0.42); tone(b, 0, A5, 0.8, 0.05); tone(b, 0.06, E5, 1, 0.085)
save("stop", [fade(b, 0.08)], 0.5)

# A step done in the welcome.
b = silence(0.9); tone(b, 0, A5, 0.8, 0.09); tone(b, 0.07, E6, 0.7, 0.16)
save("step", [fade(room(b), 0.2)], 0.4)

# Your first dictation: a small arpeggio that rings.
b = silence(2.4)
for i, f in enumerate((A4, CS5, E5, A5, E6)):
    tone(b, i * 0.075, f, 0.9 - i * 0.1, 0.42)
save("success", [fade(room(b, 1.4, 0.35, 0.8), 0.6)], 0.5, compress=True)

# The welcome. A low hum swells for 4.2 s while the line wakes up, then the
# logo lands on a chord. The app's animation is timed to HIT.
HIT, LENGTH = 4.2, 7.8
sides = []
for side in (-1, 1):
    b = silence(LENGTH)
    voices = [(110.0, 0.9, 0.0), (164.81, 0.55, 0.5), (220.0, 0.5, 1.0), (329.63, 0.32, 1.6), (440.0, 0.22, 2.4), (659.26, 0.14, 3.0)]
    for f, g, enter in voices:
        f *= 1 + side * 0.0016  # slightly apart left and right, so it feels wide
        for i in range(int(enter * RATE), int((HIT + 1.6) * RATE)):
            t = i / RATE
            swell = min(1, (t - enter) / (HIT - enter)) ** 2.2
            after = 1 if t < HIT else math.exp(-(t - HIT) / 0.38)
            b[i] += g * swell * after * math.sin(TAU * f * t + 0.5 * math.sin(TAU * 0.35 * t + side))
    for i, f in enumerate((110.0, 220.0, A4, CS5, E5, B5, E6)):
        tone(b, HIT + i * 0.012, f * (1 + side * 0.0008), (1.5, 1.1, 0.9, 0.7, 0.7, 0.4, 0.22)[i], 0.9 - i * 0.05, attack=0.012)
    sides.append(fade(room(b, 1.7 + side * 0.05, 0.4, 0.82), 1.4))
save("wake", sides, 0.6, compress=True)
print("made", ", ".join(sorted(os.listdir(OUT))))
