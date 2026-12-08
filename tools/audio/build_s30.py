"""Rebuild the Z's PCM banks from backpain4's 1977 Datsun 280Z recording.

Usage: uv run --with numpy --with scipy tools/audio/build_s30.py donor.opus
The source link and license are in assets/ATTRIBUTION.md. Requires ffmpeg.
"""

import argparse
import subprocess
from pathlib import Path

import numpy as np
from scipy import ndimage, signal
from scipy.io import wavfile

RATE = 22_050
FIRING_HZ = 210
PERIOD = RATE // FIRING_HZ
CYCLE = 6 * PERIOD
LENGTH = 60 * CYCLE
FADE = 3 * CYCLE

# Time (seconds) and the observed six-cylinder firing line (Hz).
ROAD_LOW = [(304.02, 160), (305.25, 176), (306.58, 191)]
ROAD_HIGH = [(301.10, 189), (302.0, 215), (302.6, 230), (303.04, 241)]
ROAD_STEADY = [(177.75, 141), (178.5, 144), (179.25, 148), (180.25, 147),
               (181.25, 143), (182.25, 139)]
ROAD_PULL = [(228.6, 180), (229.2, 190), (229.8, 196), (230.4, 205),
             (231.0, 211), (231.6, 217)]
ROAD_COAST = [(307.16, 189), (308.5, 174), (309.89, 158)]
# Uninterrupted roadside pass under load. The upper harmonics survive at
# the tailpipe whereas the in-car microphone emphasizes the firing order.
EXTERIOR_PULL = [(129.94, 193), (130.5, 209), (131.25, 231), (132.0, 255),
                 (132.5, 269), (133.0, 277), (133.50, 282)]
EXTERIOR_COAST = [(24.81, 283), (25.2, 254), (25.65, 205), (26.24, 142)]


def stabilize(source, knots, cylinders=6, period=PERIOD):
    times, frequencies = np.array(knots).T
    indices = np.arange(round(times[0] * RATE), round(times[-1] * RATE))
    raw = source[indices]
    predicted = np.cumsum(np.interp(indices / RATE, times, frequencies)) / RATE
    # Demodulate only the moving firing line. Its residual phase corrects the
    # pitch estimate between knots without locking to a neighbouring order.
    baseband = raw * np.exp(-2j * np.pi * predicted)
    low_pass = signal.butter(3, 14, fs=RATE, output="sos")
    carrier = signal.sosfiltfilt(low_pass, baseband)
    phase = predicted + np.unwrap(np.angle(carrier)) / (2 * np.pi)
    phase = ndimage.gaussian_filter1d(phase, 0.0015 * RATE)
    if np.min(np.diff(phase)[400:-400]) * RATE <= 80:
        raise ValueError(f"Lost the firing line in the excerpt at {times[0]} s")

    start = np.ceil(phase[400] / cylinders) * cylinders
    end = np.floor(phase[-400] / cylinders) * cylinders
    aligned = np.arange(round((end - start) * period)) / period + start
    return np.interp(aligned, phase, raw)


def splice(samples):
    weight = 0.5 * (1 - np.cos(np.pi * np.arange(FADE) / FADE))
    result = samples[:-FADE].copy()
    result[:FADE] = samples[-FADE:] * (1 - weight) + samples[:FADE] * weight
    return result


def circular_filter(samples, cutoff, kind):
    sos = signal.butter(3, cutoff, btype=kind, fs=RATE, output="sos")
    padded = signal.sosfiltfilt(sos, np.tile(samples, 3))
    return padded[len(samples):2 * len(samples)]


def rms(samples):
    return np.sqrt(np.mean(samples * samples))


def power_bank(road, edge_level):
    # The source accelerates once. Remove that slow gain ramp before looping,
    # otherwise full throttle at constant rpm repeats a sweep in loudness.
    cycles = road.reshape(-1, CYCLE)
    level = np.sqrt(ndimage.gaussian_filter1d(
        np.mean(cycles**2, axis=1), 2.0, mode="wrap",
    ))
    cycles = cycles * (np.median(level) / np.maximum(level, 1.e-6))[:, None]
    # Average matching crank angles across neighbouring 720-degree cycles.
    # This retains the firing harmonics in the on-road
    # recording while attenuating broadband scrape between the pulses.
    coherent = ndimage.gaussian_filter1d(cycles, 2.5, axis=0, mode="wrap").ravel()
    body = circular_filter(0.18 * cycles.ravel() + 0.82 * coherent, 76, "highpass")
    body = circular_filter(body, 820, "lowpass")
    edge = circular_filter(circular_filter(coherent, 780, "highpass"), 4900, "lowpass")
    # Upper partials from all six firings reinforce each other. Road and
    # driveline noise accidentally retained by the full-cycle average does
    # not. Use symmetric taps around each firing to avoid a phase shift.
    edge *= edge_level / rms(edge)
    teeth = np.arange(-5, 6)
    weights = (6 - np.abs(teeth)) / 36
    firing_edge = sum(weight * np.roll(edge, tooth * PERIOD)
                      for tooth, weight in zip(teeth, weights))
    return body * (0.26 / rms(body)) + 0.77 * firing_edge + 0.23 * edge


def steady_firing(pcm):
    """Reduce the recorded pass's slow level sweep at the firing frequency."""
    pressure = pcm.astype(float) / 32768
    cycles = pressure.reshape(-1, CYCLE)
    carrier = np.exp(2j * np.pi * np.arange(CYCLE) / PERIOD)
    firing = 2 * np.mean(cycles * carrier.conj(), axis=1)
    # Estimate the fundamental over several combustions. Individual cylinder
    # attacks and higher orders carry the character of the recorded engine.
    slow = ndimage.gaussian_filter1d(firing, 2.4, mode="wrap")
    amplitude = np.abs(slow)
    reference = rms(amplitude)
    target = reference * (amplitude / reference) ** 0.26
    target *= reference / rms(target)
    change = slow * (target / np.maximum(amplitude, 1.e-6) - 1)
    centres = (np.arange(len(cycles)) + 0.5) * CYCLE - 0.5
    envelope = np.interp(np.arange(len(pressure)), centres, change, period=len(pressure))
    corrected = pressure + (envelope.reshape(cycles.shape) * carrier).real.ravel()
    corrected *= min(rms(pressure) / rms(corrected), 0.99 / np.max(np.abs(corrected)))
    return np.rint(corrected * 32768).astype("<i2")


def centre_excerpt(source, knots):
    measured = stabilize(source, knots)
    start = ((len(measured) - LENGTH - FADE) // (2*CYCLE)) * CYCLE
    if start < 0:
        raise ValueError("The measured excerpt is too short")
    return splice(measured[start:start + LENGTH + FADE])


def paired_firings(pressure):
    """Keep the repeatable differences between consecutive exhaust pulses."""
    pressure = pressure.reshape(-1, CYCLE)
    coherent = ndimage.gaussian_filter1d(pressure, 1.4, axis=0, mode="wrap")
    # Three firing pairs per engine cycle. Preserve each pair's measured
    # imbalance, with tire and microphone noise rejected by the crank average.
    pair = coherent.reshape(-1, 3, 2*PERIOD).mean(axis=1)
    unequal = 0.5 * (pair - np.roll(pair, PERIOD, axis=1))
    # Keep the low beat of the firing pairs. The upper attack already comes
    # from the faster pull; splicing two different attacks adds a scratch.
    return circular_filter(np.tile(unequal, (1, 3)).ravel(), 530, "lowpass")


def outlet_bank(source, knots):
    measured = stabilize(source, knots)
    cycles = measured.reshape(-1, CYCLE)
    # Remove the moving microphone distance, retaining the pressure shape
    # within each firing. Following the crank rejects wind and road rumble.
    energy = ndimage.gaussian_filter1d(np.mean(cycles**2, axis=1), 2.8)
    normalized = cycles / np.sqrt(np.maximum(energy, 1.e-7))[:, None]
    coherent = ndimage.gaussian_filter1d(normalized, 1.15, axis=0)
    # The driver hears one engine revolution rate at every viewing angle.
    # Place the firing fundamental on the same phase as the cabin banks.
    body = splice((0.89*coherent+0.11*normalized).ravel())
    body = circular_filter(circular_filter(body, 55, "highpass"), 4900, "lowpass")
    # Use a broad tilt rather than rebuilding the authentic upper orders
    # from harmonics of a sinusoid. The pass already contains all six cylinders.
    upper = circular_filter(body, 375, "highpass")
    body = body + 0.72*upper
    # Above the sixth firing harmonic, discard turbulence that is unrelated
    # to the valves. Pitching that part of a moving mic up sounds like a whistle.
    air = circular_filter(body, 1260, "highpass")
    weights = (7 - np.abs(np.arange(-6, 7))) / 49
    harmonic_air = sum(weight*np.roll(air, tap*PERIOD)
                       for tap, weight in zip(range(-6, 7), weights))
    body += 0.88*(harmonic_air - air)
    return np.int16(32767 * np.tanh((body - body.mean()) * (0.32 / rms(body))))


def build(source, destination):
    decoded = subprocess.check_output([
        "ffmpeg", "-v", "error", "-i", str(source), "-ar", str(RATE),
        "-ac", "1", "-f", "s16le", "-",
    ])
    mono = np.frombuffer(decoded, dtype="<i2").astype(float) / 32768
    if len(mono) <= RATE * ROAD_COAST[-1][0]:
        raise ValueError("The source must contain the complete driving excerpt")
    band = signal.butter(4, [47, 7600], btype="bandpass", fs=RATE, output="sos")
    mono = signal.sosfiltfilt(band, mono)
    destination.mkdir(parents=True, exist_ok=True)
    steady = centre_excerpt(mono, ROAD_STEADY)
    cruise = power_bank(steady, 0.025)
    cruise_pcm = np.int16(32767 * np.tanh(cruise - cruise.mean()))
    wavfile.write(destination / "z-cruise.wav", RATE, steady_firing(cruise_pcm))
    wavfile.write(destination / "z-outlet.wav", RATE, steady_firing(outlet_bank(mono, EXTERIOR_PULL)))
    # Keep the decelerating exhaust's own pulse shapes and residual gas
    # noise. The mixer sets its level from throttle and shaft speed.
    wavfile.write(destination / "z-outlet-coast.wav", RATE, outlet_bank(mono, EXTERIOR_COAST))
    for name, road, edge_level in [
        ("pull", ROAD_LOW, 0.037), ("runout", ROAD_HIGH, 0.046),
        ("overrun", ROAD_COAST, 0.059),
    ]:
        measured = stabilize(mono, road)
        body = splice(measured[:LENGTH + FADE])
        if len(body) != LENGTH:
            raise ValueError(f"The {name} bank is shorter than 60 engine cycles")
        if name == "overrun":
            coast = stabilize(mono, EXTERIOR_COAST)
            body = circular_filter(circular_filter(body, 76, "highpass"), 960, "lowpass")
            detail = splice(np.resize(splice(coast), LENGTH + FADE))
            detail = circular_filter(detail, 790, "highpass")
            mixed = body * (0.26 / rms(body)) + detail * (edge_level / rms(detail))
        else:
            mixed = power_bank(body, edge_level)
            if name == "runout":
                # The last dozen measured cycles contain the high-load cabin
                # resonance missing from the first sixty-cycle road excerpt.
                # Transfer its complex second to fourth firing orders while
                # keeping individual cylinder variation and broadband attacks.
                loaded = np.fft.rfft(measured[-12*CYCLE:].reshape(-1, PERIOD).mean(axis=0))
                current = np.fft.rfft(mixed.reshape(-1, PERIOD).mean(axis=0))
                correction = np.zeros_like(loaded)
                correction[2:5] = 0.66*(loaded[2:5]*abs(current[1]/loaded[1])-current[2:5])
                pressure = np.tile(np.fft.irfft(correction, n=PERIOD), LENGTH//PERIOD)
                mixed = (mixed+pressure)*(rms(mixed)/rms(mixed+pressure))
                driven = centre_excerpt(mono, ROAD_PULL)
                # Match firing pressure between the two microphone passages
                # before bringing across their measured alternating pulse shape.
                reference = np.fft.rfft(driven.reshape(-1, PERIOD).mean(axis=0))
                with_pairs = mixed + paired_firings(driven) * abs(current[1] / reference[1])
                mixed = with_pairs * (rms(mixed)/rms(with_pairs))
        pcm = np.int16(32767 * np.tanh(mixed - mixed.mean()))
        wavfile.write(destination / f"z-{name}.wav", RATE, steady_firing(pcm) if name == "runout" else pcm)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("--out", type=Path, default=Path(__file__).resolve().parents[2] / "assets/audio")
    args = parser.parse_args()
    build(args.source, args.out)
