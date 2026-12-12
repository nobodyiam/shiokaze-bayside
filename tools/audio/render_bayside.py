"""Render the two original harbour scores and phase-locked racing parts.

python -m pip install numpy scipy 'soundfile>=0.13' pyloudnorm
python tools/audio/render_bayside.py --out music

Time values in the arrangements are in beats, except the lead sheets
(sixteenths). All oscillators, percussion, noise and room responses are
synthesised here. No sample packs, sound fonts or MIDI files are required.
"""
import argparse
from functools import lru_cache
from pathlib import Path

import numpy as np
import pyloudnorm as pyln
import soundfile as sf
from scipy import ndimage, signal

SR = 44100
TAU = np.pi * 2
TITLES = {"afterglow-run": (146, 100), "night-current": (172, 112)}


def timebase(seconds):
    return np.arange(round(seconds * SR), dtype=np.float32) / SR


def shape(t, *knots):
    return np.interp(t, knots[::2], knots[1::2]).astype("f")


def clip(x):
    return np.minimum(1, np.maximum(0, x))


def filter_audio(x, hz, kind="low", order=2):
    sections = signal.butter(order, hz, btype=kind, fs=SR, output="sos")
    return signal.sosfilt(sections.astype("f"), x, axis=0)


def peak(x):
    return np.max(np.abs(x))


def stereo(x, pan=0):
    return x[:, None] * np.sqrt(np.array([1 - pan, 1 + pan], dtype="f"))


def phase(hz):
    return (np.cumsum(hz, dtype=np.float64) / SR).astype("f")


def saw(p, step):
    # Polynomial correction at each reset keeps the bright notes in band.
    v = p - np.floor(p)
    return 2*v - 1 + clip(1 - v/step)**2 - clip(1 - (1-v)/step)**2


def unison(t, hz, width, count, rng, vibrato=0, pulse=0):
    result = np.zeros((len(t), 2), "f")
    motion = np.sin(TAU*5.7*t)*clip((t-0.09)*4.5)
    p = phase(hz*(1 + vibrato*motion + 0.006*np.exp(-110*t)))
    for i, offset in enumerate(np.linspace(-1, 1, count)):
        # Keep a solid centre. Detuned oscillators alternate across the field.
        width_factor = 1 + float(offset)*width
        osc = p*width_factor + rng.uniform()
        voice = saw(osc, hz/SR)
        if pulse:
            voice -= pulse*saw(osc + 0.39 + 0.045*np.sin(TAU*1.7*t), hz/SR)
        pan = float(offset)*(0.88 if i % 2 else -0.8)
        result += stereo(voice, pan)
    return result / np.sqrt(count)


@lru_cache(maxsize=256)
def instrument(name, note, ticks):
    hz = 440 * 2 ** ((note-69)/12)
    length = ticks/1000
    release = {"keys": 0.48, "pad": 0.38, "bell": 0.40, "arc": 0.135, "lead": 0.13,
               "flare": 0.19, "pluck": 0.14, "reese": 0.064}.get(name, 0.04)
    t = timebase(length+release)
    rng = np.random.default_rng(127+note*13+len(name))
    a = TAU*hz*t
    attack = 0.002
    if name == "bass":
        # A mono sub and a separate, short pluck above it.
        p = hz*t + 0.065*(1-np.exp(-170*t))
        x = np.sin(TAU*p) + 0.45*np.sin(2*TAU*p)
        click = filter_audio(saw(p*2.002, 2*hz/SR), 1150)
        x = stereo(np.tanh(x*1.47) + click*0.91*np.exp(-23*t))
        env = 0.87+0.13*np.exp(-32*t)
    elif name == "reese":
        voices = unison(t, 2*hz, 0.029, 5, rng, pulse=0.46)
        voices += unison(t, 3*hz, 0.011, 3, rng)*0.45
        body = filter_audio(np.tanh(voices*1.88), 750)
        growl = filter_audio(voices, 1450)
        lfo = (0.25+0.55*np.exp(-9*t)+0.23*np.sin(2*TAU*t))[:, None]
        x = stereo(1.02*np.sin(a)) + 0.53*body + growl*lfo*0.42
        env = 1
        attack = 0.005
    elif name == "arc":
        # A bowed, slightly bent centre between two detuned pulse waves.
        hz_curve = hz*(1-0.032*np.exp(-56*t)+0.004*np.sin(TAU*5.9*t)*clip(t*4.8))
        core = TAU*phase(hz_curve)
        hollow = np.sin(core+0.60*np.sin(2.004*core))+0.17*np.sin(3*core)
        surround = unison(t,hz,0.0065,5,rng,vibrato=0.003,pulse=0.81)
        edge = np.sin(2*core+1.1*np.sin(core))*np.exp(-5.4*t)
        x = stereo(hollow+0.38*edge)+0.61*filter_audio(surround,4400)
        x = np.tanh(x*1.68)
        env = 0.77+0.23*np.exp(-12*t)
        attack = 0.013
    elif name in ("keys", "bell"):
        # Inharmonic tines, felt attack, a soft hammer and a beating octave.
        fm = (0.9 if name == "keys" else 1.65)*np.exp(-5.3*t)*np.sin(2.006*a)
        core = np.sin(a+fm) + 0.32*np.sin(2.001*a) + 0.14*np.sin(3.008*a)*np.exp(-6*t)
        x = stereo(core) + stereo(np.sin(a*1.003+0.37), -0.77)*0.45
        x += stereo(np.sin(a*0.997+0.08), 0.77)*0.45
        x += stereo(np.sin(5.017*a+0.45*np.sin(2*a))*np.exp(-14*t))*0.23
        env = 0.63*np.exp(-4.2*t)+0.37*np.exp(-1.35*t)
    elif name in ("pad", "flare", "lead"):
        pad = name == "pad"
        lead = name == "lead"
        voices = unison(t,hz,0.012 if pad else 0.009,7,rng,
                         vibrato=0.0023 if lead else 0.0007,pulse=0.39 if lead else 0.13)
        if lead:
            bright = unison(t,hz*2,0.008,3,rng,vibrato=0.0019)
            # Round core keeps the hook audible below the engine.
            voices += 0.24*bright + stereo(0.52*np.sin(a-0.23))
        x = filter_audio(voices, 2100 if pad else (6900 if lead else 5120))
        body = filter_audio(x, 850 if pad else 2430)
        x = 0.86*body + (x-body)*(0.34+0.66*np.exp(-t*6.3))[:, None]
        x = np.tanh(x*1.35)
        env = 0.75+0.25*np.exp(-6*t)
        attack = 0.088 if pad else (0.009 if lead else 0.004)
    else:
        bright = unison(t,hz,0.006,3,rng,pulse=0.73)
        x = filter_audio(bright, 6200)
        soft = filter_audio(x, 1050)
        x = soft + (x-soft)*np.exp(-19*t)[:, None] + stereo(np.sin(a))*0.42
        env = np.exp(-9*t)
    envelope = clip(t/attack)*env*clip(1-(t-length)/release)**2
    return (x*envelope[:, None]).astype("f")


@lru_cache(maxsize=72)
def drum(name, variation=0):
    rng = np.random.default_rng(83+variation+sum(map(ord, name)))
    length = {"cymbal": 2.45, "wash": 1.05, "ride": 0.59, "snare": 0.35,
              "kick": 0.42, "break": 0.28, "tom": 0.42}.get(name,0.32)
    t = timebase(length)
    noise = rng.standard_normal((len(t),2), dtype="f")
    if name in ("kick", "break"):
        club = name == "kick"
        hz = (48 if club else 55)+108*np.exp(-46*t)+410*np.exp(-320*t)
        tone = np.sin(TAU*phase(hz))
        body = np.tanh(1.84*tone) * shape(t,0,1,0.035,0.86,0.10,0.56,0.19,0.195,0.34,0)
        attack = filter_audio(noise[:,0], [1200,8200], "band")
        x = stereo(body+0.42*attack*np.exp(-t*290))
        if not club:
            x *= clip(1-(t-0.049)/0.146)[:, None]
    elif name in ("snare", "clap"):
        body = np.sin(TAU*phase(192+109*np.exp(-47*t)+270*np.exp(-500*t)))
        snap = filter_audio(noise, [1080,11300], "band")
        paper = filter_audio(noise, [740,2050], "band")
        if name == "snare":
            x = stereo(np.tanh(1.65*body)*np.exp(-23*t))
            x += (0.41*paper+0.52*snap)*np.exp(-15*t)[:, None]
            x = np.tanh(x*1.38)
        else:
            burst = sum(clip((t-start)*5000)*np.exp(-125*np.maximum(t-start,0))
                        for start in [0,0.009,0.019,0.029])
            x = (1.3*paper+0.22*snap)*(burst+0.44*np.exp(-13*t))[:, None]
    elif name == "tom":
        x = stereo(np.sin(TAU*phase(81+variation*27+92*np.exp(-24*t))))*np.exp(-11*t)[:, None]
    elif name == "rim":
        x = stereo((np.sin(TAU*425*t)+0.52*np.sin(TAU*844*t))*np.exp(-65*t))
        x += filter_audio(noise, [1600,3800], "band")*np.exp(-58*t)[:, None]
    else:
        # Inharmonic metal through a separate band of air.
        metal = sum(np.sin(TAU*f*t+0.77*np.sin(TAU*f*1.402*t))
                    for f in [4297,5724,7230,9195,10873])
        air = filter_audio(noise,[6650,15800],"band")
        fizz = filter_audio(noise,[3900,12600],"band")
        x = air+0.32*fizz+0.09*stereo(metal,0.33)
        decay = {"hat":72,"open":18,"ride":8,"cymbal":2.7,"wash":4.1,"shaker":48}[name]
        if name in ("cymbal","wash","ride"):
            x += fizz*0.88+stereo(metal)*0.13
        x *= np.exp(-decay*t)[:, None]
        if name=="shaker":
            x *= clip(t/0.042)[:, None]
        if name=="wash":
            x = x[::-1]
    x = x/peak(x)
    return (x*(clip(t/0.0004)*clip((length-t)/0.023))[:,None]).astype("f")


def reverb(x, length, lowpass):
    # A stereo plate with a 23 ms predelay. De-correlated tails avoid
    # pulling a central note to one side when the radio is heard in mono.
    rng = np.random.default_rng(59)
    t = timebase(length)
    response = rng.standard_normal((len(t), 2), dtype="f")
    response *= (np.exp(-5*t/length)*clip((t-0.023)/0.014))[:, None]
    response /= np.sqrt((response**2).sum(axis=0))
    y = signal.oaconvolve(x, response, axes=0)[:len(x)]
    return filter_audio(filter_audio(y, 330, "high"), lowpass)


def echo(x, beat):
    tail = np.zeros_like(x)
    for i, count in enumerate([0.75,1,1.5,2.25,3,3.75]):
        n = round(count*beat*SR)
        volume = np.array([0.26,0.095], dtype="f")[::1 if i%2 else -1]
        tail[n:] += x[:-n,::-1] * (volume*0.68**i)
    return filter_audio(filter_audio(tail, 4400), 255, "high")


class Session:
    def __init__(self, track, bars):
        bpm, total = TITLES[track]
        self.beat = 60/bpm
        self.bars = min(bars or total, total)
        self.n = round((self.bars*4*self.beat+2.25)*SR)
        self.rng = np.random.default_rng(262)
        self.bus = {bus: np.zeros((self.n,2), "f")
                    for bus in ("kit","low","band","solo","race","room")}
        self.pump = np.ones(self.n, "f")
        self.trance = track=="afterglow-run"
        self.bar = 0

    def position(self, beat):
        return round((4*self.bar+beat)*self.beat*SR)

    def mix(self, bus, when, wave, gain, pan=0, room=0):
        i = self.position(when)
        end = min(i+len(wave), self.n)
        if i<0 or i>=end:
            return
        scale = np.sqrt(np.array([1-pan,1+pan], dtype="f"))*gain
        segment = wave[:end-i]*scale
        self.bus[bus][i:end] += segment
        if room:
            self.bus["room"][i:end] += segment*room

    def play(self, sound, note, at, duration, volume, pan=0, bus="band"):
        wave = instrument(sound,note,round(duration*self.beat*1000))
        self.mix(bus, at, wave, volume, pan)

    def hit(self, sound, at, gain, pan=0, bus="kit", variation=0):
        if sound in ("snare","clap","rim","tom"):
            send = 0.21 if sound=="clap" else 0.13
        else:
            send = 0.0
        if sound in ("kick","break"):
            i = self.position(at)
            t = timebase(self.beat*0.87)
            pump = shape(t,0,1,0.003,0.21,0.045,0.25,0.116,0.71,0.176,0.91,0.25,1)
            part = self.pump[i:i+len(pump)]
            part[:] = np.minimum(part,pump[:len(part)])
        elif not variation:
            variation = int(self.rng.integers(0,4))
        self.mix(bus, at, drum(sound,variation), gain, pan, send)

    def lift(self, bars, start=0):
        t = timebase(self.beat*bars*4)
        progress = t/t[-1]
        noise = self.rng.standard_normal((len(t),2), dtype="f")
        wind = filter_audio(noise, [550,5800],"band")
        pilot = np.sin(TAU*phase(137*2**(progress*3.0)))
        pulse = clip(np.cos(TAU*4*t/self.beat)*0.46+0.58)
        surge = (stereo(pilot)*0.27+wind)*(progress**2*(1+pulse*0.39))[:,None]
        surge *= clip((t[-1]-t)/0.056)[:,None]
        self.mix("band", start, surge, 0.148, room=0.36)

    def chord(self, sound, notes, beat, length, gain, bus="band", spread=0.45):
        for i,note in enumerate(notes):
            pan = (i/(len(notes)-1)-0.5)*2*spread*(-1 if i%2 else 1)
            self.play(sound,note,beat+i*0.006,length,gain,pan,bus)

    def tune(self, sound, sheet, gain, shift=0, bus="solo"):
        for when, note, duration in sheet:
            accent = (1.0 if when%4==0 else 0.84)*self.rng.uniform(0.94,1.05)
            late = self.rng.uniform(0,0.014) if when%4 else 0
            self.play(sound,note+shift,when/4+late,duration*0.235,gain*accent,bus=bus)

    def answer(self, line, scale, tone):
        # A diatonic sixth below selected phrases in the last chorus.
        for at, note, duration in line:
            if duration<3 or note%12 not in scale: continue
            down = note
            for _ in range(5):
                down -= 1
                while down%12 not in scale: down -= 1
            self.play(tone,down,at/4+0.04,duration*0.216,0.099,-0.28,"solo")

    def print_mix(self):
        parts = self.bus
        # Reserve centre space in the low end for the kick and engine.
        kit = parts.pop("kit")
        kit += reverb(parts.pop("room"), 1.12, 6900)
        low = filter_audio(parts.pop("low"), 29, "high")
        core = filter_audio(parts.pop("band"), 155, "high")
        solo = filter_audio(parts.pop("solo"), 235, "high")
        extra = filter_audio(parts.pop("race"), 190, "high")
        core += 0.21*reverb(core, 1.65, 6900)
        solo += echo(solo, self.beat)
        solo += 0.245*reverb(solo, 2.19, 6500)
        extra += 0.14*reverb(extra, 1.34, 6100)
        # A short lookahead softens the transient dip on the first beat.
        p = np.roll(self.pump, -round(0.0025*SR))[:,None]
        extra *= 0.41+0.59*p
        core *= 0.20+0.80*p
        solo *= 0.66+0.34*p
        low *= p
        # Widen the harmonics above the mono bass without delaying one ear.
        for bus in (core,solo,extra):
            side = (bus[:,0]-bus[:,1])*0.227
            bus[:,0] += side
            bus[:,1] -= side
        song = kit+low+core+solo
        del kit, low, core, solo
        song = np.tanh(song*0.99)
        # Both exported parts see the same gain reduction. Switching the
        # racing part in or out cannot re-trigger the master limiter.
        meter = pyln.Meter(SR)
        level = meter.integrated_loudness(song)
        ratio = 10**((-12.85-level)/20)
        song *= ratio
        extra *= 2.23*ratio
        envelope = np.maximum(np.max(np.abs(song),axis=1),np.max(np.abs(song+extra),axis=1))
        maximum = ndimage.maximum_filter1d(envelope,size=1103)
        target = np.minimum(1,0.82/np.maximum(maximum,0.01))
        target = ndimage.uniform_filter1d(target,size=461)
        target[-SR:] *= np.linspace(1,0,SR,dtype="f")
        for stem in (song,extra):
            stem *= target[:,None]
        return song,extra


# AFTERGLOW RUN — F# minor. The upper C# pickup returns over a new bass
# after the piano interlude. Each row gives the bass MIDI key and its voicing.
DAWN = [
    (38,[54,57,61,64]), (40,[56,59,64,66]), (30,[54,57,61,68]), (37,[52,57,61,64]),
    (38,[54,57,61,64]), (35,[54,57,62,66]), (40,[52,56,59,66]), (37,[53,56,61,65])]
BRIDGE = [
    (35,[50,54,57,61]), (37,[52,56,57,61]), (38,[50,54,57,64]), (40,[52,56,59,62]),
    (42,[57,61,64,68]), (40,[56,59,64,68]), (38,[54,57,61,66]), (37,[53,56,61,68])]
SKYLINE = [
    [(0,78,5),(6,81,1),(7,80,2),(10,78,2),(12,76,3)],
    [(0,71,2),(3,73,3),(6,76,3),(10,78,1),(11,76,2),(14,80,2)],
    [(0,73,5),(6,78,2),(8,80,2),(10,81,3),(14,80,2)],
    [(0,76,4),(5,73,3),(8,71,2),(10,69,3),(14,73,2)],
    [(0,74,6),(6,73,2),(8,69,3),(11,73,2),(14,76,2)],
    [(0,78,4),(6,81,2),(8,83,4),(12,81,2),(14,78,2)],
    [(0,80,5),(5,78,1),(6,76,4),(11,73,2),(14,71,2)],
    [(0,73,7),(8,68,2),(11,73,2),(14,77,2)]]
GLIDE = [
    [(0,81,7),(8,78,3),(11,76,2),(14,73,2)],
    [(0,76,3),(3,80,3),(8,83,5),(13,80,1),(14,78,2)],
    [(0,81,6),(6,80,2),(8,78,4),(12,73,2),(14,76,2)],
    [(0,73,7),(10,69,2),(12,71,2),(14,73,2)],
    [(0,74,4),(4,76,3),(8,78,3),(11,81,4)],
    [(2,78,2),(4,74,2),(7,71,3),(10,69,4)],
    [(0,68,2),(2,71,2),(4,76,5),(10,80,3),(14,78,2)],
    [(0,77,7),(8,73,3),(12,68,2),(14,73,2)]]


def afterglow(m, b):
    i = (b-4)%8
    root, notes = (BRIDGE if 36<=b<44 or 68<=b<76 else DAWN)[i]
    chorus = 20<=b<36 or 52<=b<68 or 76<=b<92
    floating = 36<=b<44
    build = 44<=b<52 or 16<=b<20 or 72<=b<76
    fill = b in (3,11,19,27,35,43,51,59,67,75,83,91,97)
    end = b>=98
    if end:
        if b==98:
            m.hit("kick",0,0.87)
            m.hit("cymbal",0,0.20)
            m.play("reese",30,0,2.4,0.32,bus="low")
            m.chord("pad",[54,57,61,68],0,4.2,0.106)
            m.chord("keys",[66,69,73,80],0,4.3,0.105,"solo")
        return
    if b in (0,4,12,20,28,36,44,52,60,68,76,84,92):
        m.hit("cymbal",0,0.24 if chorus else 0.15)
    if b in (16,48,72):
        m.lift(4)
    if fill:
        m.hit("wash",1.43,0.14)
    if not floating:
        for j in range(4):
            if j==3 and fill and b!=27:
                continue
            if (b==0 and j==2) or (b==51 and j>0): continue
            m.hit("kick",j,0.90)
            if j%2:
                m.hit("snare",j,0.40)
                m.hit("clap",j+0.016,0.34,0.09)
            m.hit("open",j+0.50,0.154,-0.22)
            m.hit("hat",j+0.263,0.086,0.52)
            m.hit("shaker",j+0.702,0.108,0.43)
            m.hit("ride",j+0.025,0.089,0.15,"race")
            m.hit("hat",j+0.76,0.083,-0.64,"race")
            if b==51 or (b==0 and j<2): continue
            for k,vel in enumerate([0.217,0.35,0.263]):
                note = root
                if k==2 and j in [1,3]: note+=12
                m.play("bass",note,j+(k+1)/4,0.197,vel,bus="low")
        if fill:
            for j in range(4):
                m.hit("snare",3+j/4,0.22+0.072*j,-0.26+0.14*j)
            if b in [3,11,35,67,97]:
                for j in range(3): m.hit("tom",3+j/4,0.45-j*0.06,0.4-j*0.4,variation=3-j)
        if build:
            n = [4,8,8,16][b%4]
            for j in range(n):
                if j/n>0.70 and fill: break
                m.hit("snare",4*j/n,0.095+j*0.16/n,(-1)**j*0.31)
    else:
        if b>=40:
            for j in [0,2.75]:
                m.hit("break",j,0.70)
            m.hit("clap",2,0.34)
            for j in range(8):
                m.hit("hat",0.5*j,0.111 if j%2 else 0.058,-0.5)
            m.play("reese",root,0,3.8,0.21,bus="low")
        else:
            m.play("bass",root,0,2.5,0.14,bus="low")
    m.chord("pad",notes,0,3.87,0.117 if floating else 0.081)
    if not floating and b!=51:
        for j in range(4):
            if fill and j==3: break
            if chorus or b<12 or b>=76:
                m.chord("flare",notes,j+0.42,0.55,0.083 if chorus else 0.052)
            m.chord("flare",[notes[0]+12,notes[2]+12],j+0.48,0.31,0.045,"race")
    if b!=51:
        walk = [0,2,1,3,2,1,0,2,1,3,0,1,2,1,3,2]
        for j,index in enumerate(walk):
            if j%2 and (floating or b<4): continue
            if fill and j>=13: break
            octaves = 12 if (b//8)%2 or not (j%3) else 0
            m.play("pluck",notes[index]+octaves,j/4,0.37,0.076 if chorus else 0.099,
                   -0.5 if j%2 else 0.50,bus="band")
            if j in (1,4,7,9,13,15):
                m.play("bell",notes[index]+12,j/4,0.26,0.047,0.44 if j%2 else -0.44,"race")
    if chorus:
        line = (SKYLINE if b in range(20,28) or b in range(60,68) or b>=84 else GLIDE)[i]
        m.tune("lead",line,0.206)
        m.tune("keys",line,0.067,-12)
        if b>=60:
            m.tune("flare",line,0.078,-12,"race")
        if b>=76 and i!=7: m.answer(line,[1,2,4,6,8,9,11],"arc")
        if i in (0,2,4,6):
            m.chord("keys",[notes[0]+12,notes[2]+12],0,1.2,0.089)
    elif floating:
        m.tune("keys",GLIDE[i],0.168,-12)
        m.chord("keys",notes,0,2.88,0.081)
        if not i%2: m.play("bell",notes[-1]+12,2.5,1.25,0.074,0.34,"solo")
    elif b<12 or 44<=b<52 or b>=92:
        line = SKYLINE[(b+4)%8]
        m.tune("bell",line,0.119)
        m.tune("pluck",line,0.117,-12)
        if 48<=b<51: m.tune("lead",line,0.113)
    else:
        for j in (0,1.5,2.75):
            m.chord("keys",notes,j,0.85,0.106,"solo")
        m.play("lead",notes[-1]+12,1.5,1.42,0.116,bus="solo")
    if b in [3,19,51,75]:
        m.tune("lead",[(12,68,1),(13,73,1),(14,76,1),(15,77,1)],0.16)


# NIGHT CURRENT — D minor. The break alternates between a straight two-step
# and a pushed kick, with a different turnaround at the end of each phrase.
CHANNEL = [
    (38,[53,57,60,64]), (34,[53,57,62,65]), (29,[53,57,60,67]), (36,[52,55,62,64]),
    (38,[53,57,60,64]), (34,[53,57,62,65]), (31,[53,58,62,69]), (33,[52,55,61,64])]
COVE = [
    (34,[53,57,60,62]), (36,[55,60,62,64]), (33,[52,55,60,64]), (38,[53,57,60,65]),
    (31,[53,58,62,65]), (34,[53,57,62,69]), (36,[55,58,62,64]), (33,[52,55,61,67])]
CURRENT = [
    [(0,69,4),(5,72,2),(7,74,5),(14,76,2)],
    [(0,77,5),(7,74,2),(10,72,2),(12,69,3)],
    [(0,67,3),(3,69,4),(9,72,3),(12,69,1),(14,67,2)],
    [(0,64,5),(6,67,2),(9,64,2),(12,62,3)],
    [(0,65,2),(3,69,4),(7,72,2),(10,74,5)],
    [(0,77,4),(6,81,3),(10,77,2),(12,74,4)],
    [(0,70,6),(7,69,2),(10,67,3),(13,65,2)],
    [(0,64,5),(6,61,5),(12,64,2),(14,67,2)]]
WAKE = [
    [(0,77,5),(7,81,2),(10,77,2),(12,74,3)],
    [(0,76,6),(7,79,2),(10,76,4)],
    [(0,72,4),(4,69,6),(11,67,3)],
    [(0,65,7),(8,69,2),(11,72,3),(14,74,2)],
    [(0,70,5),(6,69,2),(8,67,3),(12,65,3)],
    [(0,69,3),(5,74,3),(8,77,4),(12,74,2),(14,72,2)],
    [(0,76,7),(7,74,4),(13,72,2)],
    [(0,73,4),(6,69,3),(10,67,2),(12,64,4)]]


def night(m, b):
    i = b%8
    second = 32<=b<40 or 48<=b<56 or 80<=b<88 or 96<=b<104
    root, notes = (COVE if second else CHANNEL)[i]
    chorus = 16<=b<40 or 64<=b<80 or 88<=b<104
    fill = i==7 or b%16==3
    half = 40<=b<48 or b<4
    build = b in (13,14,15,53,54,55,62,63,85,86,87)
    if b>=110:
        if b==110:
            m.hit("break",0,0.87)
            m.hit("cymbal",0,0.22)
            m.play("reese",38,0,2.4,0.31,bus="low")
            m.chord("keys",[53,57,60,64],0,4.2,0.106,"solo")
            m.chord("pad",[53,57,60,64],0,4.3,0.12)
        return
    if i==0:
        m.hit("cymbal",0,0.226 if chorus else 0.147)
    if b in (12,52,60,84):
        m.lift(4)
    if i==7:
        m.hit("wash",0.99,0.17)
    if b in (15,63,87):
        m.hit("break",0,0.94)
        for j in range(10):
            m.hit("snare",j/4,0.16+0.039*j,-0.4+0.08*j)
        m.hit("clap",2.5,0.47)
        m.tune("pluck",[(11,69,1),(12,73,2),(14,76,2)],0.22)
        return
    if half:
        m.hit("break",0,0.89)
        m.hit("snare",2,0.55)
        m.hit("clap",2.025,0.24)
        if i%2: m.hit("break",3.25,0.65)
    else:
        for j in [1,3]:
            m.hit("snare",j,0.77)
            m.hit("clap",j+0.009,0.16)
        m.hit("break",0,0.96)
        m.hit("break",2.5 if i not in (2,5) else 2.25,0.86)
        if i in (1,4,6): m.hit("break",1.77,0.59)
        if i in (0,2,5): m.hit("snare",1.784,0.16,-0.34)
        if not fill and i%2: m.hit("break",3.748,0.56)
        for j in range(4):
            m.hit("shaker",j+0.18,0.153,0.32)
            m.hit("hat",j+0.766,0.071,-0.43)
            m.hit("ride",j+0.20,0.092,0.5,"race")
            m.hit("hat",j+0.518,0.075,0.77,"race")
        if i in (1,3,6):
            m.hit("open",2.52,0.161,0.36)
        if fill:
            for j in range(3):
                m.hit("snare",3.25+0.24*j,0.22+0.08*j,-0.2+0.25*j)
            m.hit("rim",2.78,0.36,-0.53)
        else:
            m.hit("rim",3.526,0.19,-0.35)
    for j in range(8):
        if half and j%2==0: continue
        m.hit("hat",j/2+0.014*(j%2),0.118 if j%2 else 0.061,-0.3)
    if build:
        for j in range(8):
            m.hit("snare",0.26+0.50*j,0.108+0.025*j,0.44*(-1)**j)
    if half or 48<=b<56:
        m.play("bass",root,0,2.45,0.28,bus="low")
        m.play("reese",root,2.73,1.08,0.20,bus="low")
    else:
        riff = [[(0,0,1.62),(1.77,0,0.48),(2.5,12,0.38),(3,0,0.78)],
                [(0,0,2.16),(2.5,0,0.67),(3.50,7,0.35)],
                [(0,0,0.96),(1.22,7,0.76),(2.25,12,0.45),(3,0,0.90)],
                [(0,0,1.43),(1.78,0,1.36),(3.53,7,0.29)]][i%4]
        for when, shift, length in riff:
            m.play("reese",root+shift,when,length,0.355 if not shift else 0.237,bus="low")
    m.chord("pad",notes,0,3.8,0.092 if chorus else 0.109)
    m.chord("keys",notes,0,2.65,0.099,"band")
    if half or not chorus:
        m.chord("keys",notes,2.756,0.75,0.093,"band")
    for j in ([1.76,3.52] if i%2==0 else [0.75,2.25,3.77]):
        m.chord("pluck",notes,j,0.29,0.08,"band")
        m.chord("flare",[notes[0]+12,notes[1]+12,notes[2]+12],j,0.30,0.054,"race")
    if not half:
        for j in [0,2,3,6,7,9,10,12,14,15]:
            note = notes[(j+1)%4]
            m.play("pluck",note+12,0.25*j,0.21,0.058,0.6*(-1)**j,"race")
    line = (WAKE if second else CURRENT)[i]
    if chorus:
        m.tune("arc",line,0.245)
        m.tune("keys",line,0.116,-12)
        if b>=32: m.tune("bell",line,0.051,12,"race")
        if b in range(64,72) or b in range(96,104):
            m.answer(line,[0,2,4,5,7,9,10],"lead")
        if b>=88 and i in (0,2,4,6):
            m.hit("open",1.24,0.13,0.28)
            m.hit("break",3.53,0.54)
            m.play("bell",notes[2]+24,3.54,0.60,0.075,0.46,"solo")
    elif b<8 or 40<=b<56 or 80<=b<88 or b>=104:
        m.tune("keys",line,0.148)
        m.tune("arc",line,0.102,-12)
    else:
        for j, index in enumerate([2,0,3,1,2,0,3,1]):
            m.play("bell",notes[index]+12,j*0.50,0.38,0.084,
                   -0.5 if j%2 else 0.50,bus="solo")
        if i%2==0: m.play("arc",notes[1]+12,0,2.67,0.15,bus="solo")


def render(title, args):
    m = Session(title,args.bars)
    for bar in range(m.bars):
        m.bar = bar
        step = afterglow if m.trance else night
        step(m,bar)
    print("Rendering",title,m.bars,"bars",flush=True)
    main, drive = m.print_mix()
    args.out.mkdir(exist_ok=True,parents=True)
    for stem, data in [("",main),("-drive",drive)]:
        path = args.out/(title+stem+".ogg")
        # Some system Vorbis encoders use the stack for the first block.
        with sf.SoundFile(path, "w", SR, 2, compression_level=0.36, subtype="VORBIS") as f:
            for start in range(0,len(data),32768):
                f.write(data[start:start+32768])
        print(path,round(20*np.log10(peak(data)),2),"dBFS",flush=True)
    instrument.cache_clear()


if __name__=="__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out",type=Path,default=Path(__file__).resolve().parents[2]/"music")
    parser.add_argument("--track",choices=TITLES)
    parser.add_argument("--bars",type=int)
    args = parser.parse_args()
    for title in [args.track] if args.track else TITLES:
        render(title,args)
