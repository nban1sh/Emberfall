"""Makes assets/audio/opening/bell.ogg, the chapel bell of the opening movie, from nothing: a low bell is a few
sine waves that fade at different speeds.   python3 bell.py ../../assets/audio/opening/bell.ogg   (needs numpy, ffmpeg)"""
import subprocess
import sys
import numpy as np
SR = 44100
rng = np.random.default_rng(3)
t = np.arange(int(SR * 7)) / SR
PARTS = [(0.5, .5, 5.5), (1, 1, 4.5), (1.183, .7, 3.2), (1.506, .5, 2.6), (2, .8, 2.2), (2.514, .4, 1.6), (2.662, .35, 1.4), (3.011, .3, 1.1), (4.166, .25, .7), (5.43, .18, .45)]
x = sum(a * np.sin(2 * np.pi * 131 * r * t + rng.random() * 6) * np.exp(-t / d * 1.6) for r, a, d in PARTS)
x[:60] *= np.linspace(0, 1, 60)
x[-SR:] *= np.linspace(1, 0, SR)
x = (x / np.abs(x).max() * 0.8 * 32767).astype("<i2")
subprocess.run(["ffmpeg", "-y", "-v", "error", "-f", "s16le", "-ar", str(SR), "-ac", "1", "-i", "-", "-c:a", "libvorbis", "-q:a", "4", sys.argv[1]], input=x.tobytes(), check=True)
