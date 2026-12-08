"""Prepare mono emitters from the three CC0 field recordings listed in ATTRIBUTION.md.

Pass the truck idle, saloon at medium rpm and wet pass in that order. Decode
each input to mono 22050 Hz WAV first. The listener supplies the pass-by motion.
"""
import argparse
from pathlib import Path

import numpy as np
from scipy import signal
from scipy.io import wavfile

RATE = 22050
DEST = Path(__file__).resolve().parents[2] / "assets/audio"


def read(path):
    rate, pcm = wavfile.read(path)
    if rate != RATE or pcm.ndim != 1 or pcm.dtype != np.int16:
        raise ValueError(f"{path} must be mono 22050 Hz signed 16-bit PCM")
    return pcm.astype(float) / 32768


def band(samples, low, high):
    corners = signal.butter(3, (low, high), btype="bandpass", fs=RATE, output="sos")
    return signal.sosfiltfilt(corners, samples)


def loop_at(samples, start, duration, seam):
    first, count, join = (round(value * RATE) for value in (start, duration, seam))
    # Match the phase at the beginning of the overlap, then blend both sides.
    overlap = samples[first:first + join]
    search = samples[first + count - 300:first + count + join + 300]
    best = first + count - 300 + np.argmax(signal.correlate(search, overlap, mode="valid"))
    loop = samples[first:best].copy()
    fade = 0.5 - 0.5 * np.cos(np.pi * np.arange(join) / join)
    loop[:join] = samples[best:best + join] * (1 - fade) + overlap * fade
    return loop


def level_pcm(samples, rms):
    level = min(rms / np.sqrt(np.mean(samples**2)), 0.94 / np.max(np.abs(samples)))
    return np.rint(samples * level * 32767).astype("<i2")


def split_motor(name, pcm, firing_hz):
    """Split a circular recording into exhaust orders and mechanical sound.

    Both paths retain the phase and the period of the source. The raw integer
    sum reconstructs the original loop at unity, before spatial attenuation.
    """
    hz = np.fft.rfftfreq(len(pcm), 1 / RATE)
    order = np.maximum(1, np.rint(hz / firing_hz))
    spread = 1.8 + 0.025 * order * firing_hz
    mask = 0.93 * np.exp(-0.5 * ((hz - order * firing_hz) / spread) ** 2)
    mask /= 1 + (hz / 540.0) ** 4
    outlet = np.rint(np.fft.irfft(np.fft.rfft(pcm) * mask, n=len(pcm))).astype(np.int32)
    # Guarantee int16 headroom on both recordings without clipping their sum.
    outlet = np.clip(outlet, np.maximum(-32768, pcm.astype(np.int32) - 32767),
                     np.minimum(32767, pcm.astype(np.int32) + 32768))
    wavfile.write(DEST / (name + "-outlet.wav"), RATE, outlet.astype("<i2"))
    wavfile.write(DEST / (name + ".wav"), RATE, (pcm - outlet).astype("<i2"))


def build(diesel, saloon, water):
    truck = loop_at(band(read(diesel), 32, 4900), 6.0, 3.8, 0.13)
    car = loop_at(band(read(saloon), 46, 5700), 0.12, 2.4, 0.12)
    split_motor("traffic-diesel", level_pcm(truck, 0.19), 42.6)
    split_motor("traffic-saloon", level_pcm(car, 0.17), 67.2)
    # Keep the near-side contact texture. Strip the passing engine and the
    # slower microphone-distance envelope before separating the water band.
    surface = band(read(water), 340, 8200)
    energy = np.convolve(surface**2, np.ones(2205) / 2205, mode="same")
    surface /= np.sqrt(np.maximum(energy, np.percentile(energy, 24)))
    texture = loop_at(surface, 1.90, 2.46, 0.18)
    # Filter a circular extension to preserve continuity through the loop point.
    tiled = np.tile(texture, 3)
    middle = slice(texture.size, 2 * texture.size)
    wavfile.write(DEST / "road-contact.wav", RATE, level_pcm(band(tiled, 350, 1150)[middle], 0.16))
    wavfile.write(DEST / "road-water.wav", RATE, level_pcm(band(tiled, 1550, 6800)[middle], 0.17))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for source in ("diesel", "saloon", "water"):
        parser.add_argument(source, type=Path)
    args = parser.parse_args()
    build(args.diesel, args.saloon, args.water)
