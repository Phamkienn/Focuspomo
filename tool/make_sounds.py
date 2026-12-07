#!/usr/bin/env python3
"""Makes Pomo's sounds (assets/sounds/*.wav) from scratch.

Every sound is synthesized here: soft marimba and bell tones with short
decays, no samples or third-party audio. Run it again after changing a
sound:

    python3 tool/make_sounds.py

Output: 22.05 kHz, mono, 16-bit WAV (plays everywhere: Android SoundPool,
iOS AVAudioPlayer, Windows PlaySound).
"""

import math
import os
import struct
import wave

RATE = 22050
OUT = os.path.join(os.path.dirname(__file__), '..', 'assets', 'sounds')

# Note frequencies (Hz).
D4, G4, C5, E5, G5, A5, B5 = 293.66, 392.00, 523.25, 659.25, 783.99, 880.00, 987.77
C6, E6 = 1046.50, 1318.51


def silence(seconds):
    return [0.0] * int(seconds * RATE)


def marimba(freq, seconds, decay=0.22):
    """A soft mallet: the note, a quick bright overtone and a little body."""
    n = int(seconds * RATE)
    out = []
    for i in range(n):
        t = i / RATE
        attack = min(1.0, t / 0.004)
        v = (
            math.exp(-t / decay) * math.sin(2 * math.pi * freq * t)
            + 0.30 * math.exp(-t / (decay * 0.18)) * math.sin(2 * math.pi * 3.98 * freq * t)
            + 0.12 * math.exp(-t / (decay * 0.6)) * math.sin(2 * math.pi * 2.0 * freq * t)
        )
        out.append(attack * v)
    return out


def bell(freq, seconds, decay=0.7):
    """A small glass bell: slightly stretched partials, a long ring."""
    n = int(seconds * RATE)
    partials = [(1.0, 1.0, 1.0), (2.01, 0.45, 0.55), (3.02, 0.22, 0.35), (4.17, 0.10, 0.2)]
    out = []
    for i in range(n):
        t = i / RATE
        attack = min(1.0, t / 0.003)
        v = sum(
            amp * math.exp(-t / (decay * life)) * math.sin(2 * math.pi * ratio * freq * t)
            for ratio, amp, life in partials
        )
        out.append(attack * v)
    return out


def mix(length, *parts):
    """Each part: (start in seconds, samples, gain)."""
    out = [0.0] * int(length * RATE)
    for start, samples, gain in parts:
        offset = int(start * RATE)
        for i, v in enumerate(samples):
            if offset + i < len(out):
                out[offset + i] += gain * v
    return out


def room(samples, delay=0.075, gain=0.16):
    """One soft echo, so the tones don't sound dry."""
    d = int(delay * RATE)
    out = list(samples)
    for i in range(d, len(out)):
        out[i] += gain * samples[i - d]
    return out


def fade_out(samples, seconds=0.05):
    n = int(seconds * RATE)
    for i in range(n):
        samples[-1 - i] *= i / n
    return samples


def write(name, samples, peak_db):
    samples = fade_out(room(samples))
    peak = max(abs(v) for v in samples) or 1.0
    scale = 10 ** (peak_db / 20) / peak
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, f'{name}.wav')
    with wave.open(path, 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(
            b''.join(
                struct.pack('<h', max(-32767, min(32767, int(v * scale * 32767))))
                for v in samples
            )
        )
    print(f'{path}: {len(samples) / RATE:.2f} s')


def main():
    # A focus starts: two notes up, light.
    write('start', mix(0.6, (0, marimba(E5, 0.5), 1), (0.09, marimba(B5, 0.5), 1)), -9)
    # Pause: the same idea, down and quieter.
    write('pause', mix(0.5, (0, marimba(C6, 0.4), 1), (0.08, marimba(G5, 0.4), 1)), -12)
    # Back from a pause: up again.
    write('resume', mix(0.5, (0, marimba(G5, 0.4), 1), (0.08, marimba(C6, 0.4), 1)), -11)
    # Stopped early: low and soft, not a reproach.
    write('stop', mix(0.8, (0, marimba(G4, 0.7, 0.3), 1), (0.12, marimba(D4, 0.7, 0.3), 1)), -10)
    # A break starts: three notes down, unhurried.
    write(
        'break_start',
        mix(
            1.1,
            (0, marimba(E5, 0.8, 0.3), 1),
            (0.14, marimba(C5, 0.8, 0.3), 1),
            (0.28, marimba(G4, 0.8, 0.35), 1),
        ),
        -9,
    )
    # A focus cycle is done: a bright chime up the major chord.
    write(
        'focus_done',
        mix(
            1.9,
            (0, bell(C5, 1.6), 0.9),
            (0.12, bell(E5, 1.6), 0.85),
            (0.24, bell(G5, 1.6), 0.8),
            (0.36, bell(C6, 1.5), 0.75),
        ),
        -3,
    )
    # The whole chain is done: higher, then the chord rings together.
    write(
        'all_done',
        mix(
            2.8,
            (0, bell(C5, 1.2), 0.8),
            (0.11, bell(E5, 1.2), 0.8),
            (0.22, bell(G5, 1.2), 0.75),
            (0.33, bell(C6, 1.2), 0.7),
            (0.44, bell(E6, 1.2), 0.6),
            (0.8, bell(C5, 2.0, 1.0), 0.55),
            (0.8, bell(E5, 2.0, 1.0), 0.5),
            (0.8, bell(G5, 2.0, 1.0), 0.45),
            (0.8, bell(C6, 2.0, 1.0), 0.4),
        ),
        -3,
    )
    # A break (or a pause) is over: "ding, ding", back to work.
    write(
        'break_over',
        mix(1.5, (0, bell(A5, 1.1, 0.5), 1), (0.3, bell(A5, 1.1, 0.5), 1), (0.3, bell(E6, 1.0, 0.35), 0.35)),
        -3,
    )


if __name__ == '__main__':
    main()
