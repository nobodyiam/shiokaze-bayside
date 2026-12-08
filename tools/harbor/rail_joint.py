"""Render a single wheelset passing a bolted joint on a steel railway bridge."""
from array import array
from math import exp, pi, sin, tanh
from pathlib import Path
from random import Random
import sys
import wave

rate = 32000
rng = Random(3188)
signal = array("h")
slow = fast = 0.0
# Contact excites the rail head first, then the lower, longer-lived cross girder.
modes = [(68, .15, .16), (119, .23, .115), (181, .12, .077), (327, .22, .051),
         (542, .13, .031), (879, .09, .018), (1330, .045, .012)]
for i in range(round(rate * .68)):
    t = i / rate
    sample = 0.0
    for start, weight in [(0, 1.0), (.007, .42), (.026, .18)]:
        u = t - start
        if u >= 0:
            sample += weight * (1-exp(-u/.0011)) * sum(
                a * exp(-u/tau) * sin(2*pi*f*u) for f,a,tau in modes)
    noise = rng.uniform(-1, 1)
    slow += .06 * (noise-slow)
    fast += .33 * (noise-fast)
    sample += (.63*exp(-t/.010)+.12*exp(-t/.043))*(fast-slow)*(1-exp(-t/.0005))
    sample *= min(1.0,(.68-t)*80.0)
    signal.append(round(32760*tanh(1.12*sample)))
if sys.byteorder != "little":
    signal.byteswap()
out = Path(__file__).resolve().parents[2] / "assets/audio/port-rail-joint.wav"
with wave.open(str(out), "wb") as stream:
    stream.setparams((1,2,rate,0,"NONE","not compressed"))
    stream.writeframes(signal.tobytes())
