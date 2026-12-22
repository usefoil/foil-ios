"""Reproducible steady background noise at a measured digital mix ratio."""
import array
import math
from pathlib import Path
import subprocess
import wave


TAIL_SECONDS = 5
RATE = 22050


def samples(*args):
    data = subprocess.run(["ffmpeg", "-loglevel", "error", *args, "-ac", "1", "-ar", str(RATE),
                           "-f", "f32le", "pipe:1"], check=True, capture_output=True, timeout=10)
    return array.array("f", data.stdout)


def rms(values):
    return math.sqrt(sum(x*x for x in values) / len(values))


def mix(path, snr):
    """Match RMS over the phrase file including pauses. Never raise peak volume."""
    speech = samples("-i", path)
    size = len(speech) + TAIL_SECONDS * RATE
    noise = samples("-f", "lavfi", "-i", f"anoisesrc=color=pink:r={RATE}:seed=42",
                    "-t", str(1 + size // RATE))[:size]
    gain = rms(speech) / (rms(noise[:len(speech)]) * 10**(snr/20))
    peak = max(map(abs, speech))
    mixed = [x*gain + (speech[i] if i < len(speech) else 0) for i,x in enumerate(noise)]
    scale = min(1, peak / max(map(abs, mixed)))
    output = str(Path(path).with_suffix(".mixed.wav"))
    with wave.open(output, "wb") as wav:
        wav.setparams((1, 2, RATE, 0, "NONE", ""))
        wav.writeframes(array.array("h", (round(32767*x*scale) for x in mixed)).tobytes())
    return output
