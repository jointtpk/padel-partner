"""Makes the app's notification sound: two soft, rising wooden notes.

Every sample is computed here, so the sound is our own and free to publish.
Run `python3 tool/make_tone.py` from the project folder after changing it.
Android keeps a channel's sound for good, so a new sound also needs new channel
ids in MainActivity.kt and functions/src/push.js.
"""
import math
import struct
import wave

RATE = 44100
LENGTH = 0.85  # seconds
PEAK = 0.4  # well below the loudest possible
NOTES = [(0.0, 783.99, 0.8), (0.13, 1046.50, 1.0)]  # start, Hz (G5, C6), strength
# Multiple of the note, strength, seconds to fade. The second gives the wooden tap.
PARTIALS = [(1, 1.0, 0.17), (3.9, 0.10, 0.035), (2, 0.08, 0.10)]
OUTPUTS = ['android/app/src/main/res/raw/padel_tone.wav', 'ios/Runner/padel_tone.wav']


def sample(t):
    total = 0.0
    for start, hz, strength in NOTES:
        at = t - start
        if at < 0:
            continue
        attack = min(at / 0.006, 1)  # no click at the start
        total += strength * attack * sum(
            level * math.exp(-at / fade) * math.sin(2 * math.pi * hz * multiple * at)
            for multiple, level, fade in PARTIALS)
    return total * min((LENGTH - t) / 0.08, 1)  # nor at the end


samples = [sample(i / RATE) for i in range(int(RATE * LENGTH))]
scale = PEAK * 32767 / max(abs(s) for s in samples)
data = b''.join(struct.pack('<h', round(s * scale)) for s in samples)
for path in OUTPUTS:
    with wave.open(path, 'wb') as out:
        out.setnchannels(1)
        out.setsampwidth(2)
        out.setframerate(RATE)
        out.writeframes(data)
