"""Rebuild the two club-car exhausts from the recordings in assets/ATTRIBUTION.md.

uv run --with numpy --with scipy tools/audio/build_club.py gtv6.opus rallye.opus
Each PCM bank holds 40 complete 720-degree cycles at a reference 4200 rpm.
"""
import argparse
import subprocess
from pathlib import Path

import numpy as np
from scipy import ndimage
from scipy.io import wavfile

from build_s30 import RATE, circular_filter, rms, stabilize

CYCLE = 630
CYCLES = 40
JOIN = 3
# Observed firing lines in Hz versus time in the uncut original recordings.
MR = [
    [(20.9, 200), (22.0, 208), (23.3, 218), (24.1, 225)],
    [(7.80, 214), (8.65, 240), (9.65, 268), (10.72, 297)],
    [(34.1, 177), (35.2, 172), (36.2, 168), (37.2, 166), (38.2, 162)],
]
HATCH = [
    [(0.12, 118), (1.15, 124), (2.15, 131), (2.82, 136)],
    [(6.04, 133), (6.65, 139), (7.65, 147), (8.38, 153)],
    [(9.55, 150), (10.6, 145), (11.6, 139), (12.50, 131)],
]


def make_loop(raw, knots, cylinders):
    tracked = stabilize(raw, knots, cylinders, CYCLE / cylinders)
    rows = tracked[:(CYCLES + JOIN) * CYCLE].reshape(-1, CYCLE)
    if len(rows) < CYCLES + JOIN:
        raise ValueError(f"Short order-tracked excerpt at {knots[0]}")
    # Remove the recorded acceleration in level before closing the seam.
    level = ndimage.gaussian_filter1d(np.mean(rows**2, axis=1), 2)**0.5
    rows *= (np.median(level) / np.maximum(level, 1.e-6))[:, None]
    fusion = 0.5 - 0.5 * np.cos(np.pi * np.arange(JOIN * CYCLE) / (JOIN * CYCLE))
    bank = rows[:CYCLES].ravel().copy()
    bank[:len(fusion)] = rows[-JOIN:].ravel()*(1-fusion) + bank[:len(fusion)]*fusion
    # Average nearby firings at matching crank angles. Keep some combustion
    # variation below 700 Hz while attenuating wind, road hiss and microphone buffeting.
    sync = ndimage.gaussian_filter1d(bank.reshape(-1, CYCLE), 1.8, axis=0, mode="wrap").ravel()
    low = circular_filter(bank-sync, 700, "lowpass")
    bank = circular_filter(sync+0.19*low+0.035*(bank-sync-low), 61, "highpass")
    return circular_filter(bank, 5100, "lowpass")


def build(source, name, cylinders, regions, out):
    decoded = subprocess.check_output([
        "ffmpeg", "-v", "error", "-i", str(source), "-ac", "1",
        "-ar", str(RATE), "-f", "f32le", "-",
    ])
    raw = np.frombuffer(decoded, dtype="<f4").astype(float)
    ref = None
    for kind, knots in zip(("pull", "runout", "overrun"), regions):
        bank = make_loop(raw, knots, cylinders)
        # Match the phase of the exhaust body between microphones/load states.
        # The same crank drives all three streams, including in the AI car.
        cycle = circular_filter(bank, 950, "lowpass").reshape(-1, CYCLE).mean(axis=0)
        if ref is None:
            ref = cycle
        else:
            alignment = np.fft.irfft(np.fft.rfft(ref)*np.fft.rfft(cycle).conj(), n=CYCLE)
            bank = np.roll(bank, int(np.argmax(alignment)))
        level = 0.205 if kind == "overrun" else 0.255
        bank *= min(level/rms(bank), 0.95/np.max(np.abs(bank)))
        wavfile.write(out/f"{name}-{kind}.wav", RATE, np.round(bank*32767).astype("<i2"))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("gtv6", type=Path)
    parser.add_argument("rallye", type=Path)
    parser.add_argument("--out", type=Path, default=Path(__file__).resolve().parents[2]/"assets/audio")
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    build(args.gtv6, "mr-v6", 6, MR, args.out)
    build(args.rallye, "club-four", 4, HATCH, args.out)
