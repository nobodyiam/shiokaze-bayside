"""Render an original Shiokaze Bayside track.
Usage: python3 tools/render_score.py mix.wav [redline-tide|quay-lights|blue-current]
No samples, tracks or melody borrowed from an existing recording.
"""
import math
import sys
import wave
import numpy as np

sample_rate=32000
track = sys.argv[2] if len(sys.argv) > 2 else "redline-tide"
scores = {"redline-tide": (154, 16), "quay-lights": (112, 32), "blue-current": (140, 32)}
bpm, bars = scores[track]
beat=60/bpm
seconds=bars*4*beat
n=round(seconds*sample_rate)
mix=np.zeros((n,2),dtype=np.float64)
rng=np.random.default_rng(37507)
tau=2*math.pi

def time(d): return np.arange(round(sample_rate*d))/sample_rate
def hz(m): return 440*2**((m-69)/12)
def wave_saw(freq,t,phase=0,count=6):
    return sum(np.sin(tau*freq*j*t+phase*j)/j for j in range(1,count+1))*0.58
def note_env(t,a=.010,r=.048):
    return np.minimum(t/a,1)*np.minimum(np.maximum(0,(t[-1]-t)/r),1)
def put(pos,y,gain,pan=0):
    ix=(round(pos*sample_rate)+np.arange(len(y)))%n
    p=math.pi*(min(1,max(-1,pan))+1)*.25
    mix[ix,0]+=gain*y*math.cos(p)
    mix[ix,1]+=gain*y*math.sin(p)
def hats(t,decay):
    x=rng.normal(0.0,1.0,len(t)+1)
    noise=np.diff(x)*.69
    return (0.80*noise+.23*np.sin(tau*8133*t))*np.exp(-t/decay)*np.minimum(t/.0018,1)
def kick(t):
    p=tau*(47*t+116*.0205*(1-np.exp(-t/.0205)))
    click=rng.normal(0,1,len(t))*np.exp(-t/.006)
    return (np.sin(p)*np.exp(-t/.114)+.22*click)*np.minimum(t/.002,1)
def clap(t):
    q=rng.normal(0,1,len(t)+1)
    burst=np.exp(-t/.049)
    for k in (0.011,.023,.032):
        burst+=0.62*np.exp(-np.maximum(t-k,0)/.007)*(t>=k)
    return (np.diff(q)*.55+.25*np.sin(tau*178*t))*burst*np.minimum(t/.002,1)
def bass(m,d,pos):
    t=time(d)
    f=hz(m)
    y=.68*wave_saw(f,t,count=5)+.46*np.sin(tau*f*t*.5)
    put(pos,y*note_env(t,.004,.027)*(.53+.47*np.exp(-t/.079)),.19)
def pad(chord,pos):
    t=time(4*beat)
    pump=1-.53*np.exp(-np.remainder(t,beat)/.09)
    e=note_env(t,.034,.18)*pump
    for i,m in enumerate(chord):
        f=hz(m)
        for side in (-1,1):
            y=(wave_saw(f*(1+side*.0038),t,phase=side*.16,count=4)+.35*np.sin(tau*f*t*.5))
            put(pos,y*e,.041,side*(.35+.10*i))
def lead(m,d,pos,gain=.13):
    t=time(d)
    f=hz(m)
    mod=.0019*np.sin(tau*5.2*t)
    env=note_env(t,.008,.06)*(.81+.19*np.exp(-t/.064))
    for k,det in enumerate((-.0079,-.0025,.0017,.0088)):
        ph=.75*k
        q=sum(np.sin(tau*(f*t*(1+det+mod))*j+ph)/j for j in range(1,8))*0.55
        put(pos,q*env,gain*.41,(-.7,-.26,.28,.7)[k])
        put(pos+beat*.75,q*env,gain*.10,(-.62,.45,-.35,.67)[k])
def arp(m,pos):
    t=time(beat*.235)
    f=hz(m)
    y=(.63*np.sin(tau*f*t)+.21*np.sin(tau*f*2*t)+.18*np.sin(tau*f*3*t))*note_env(t,.004,.047)*np.exp(-t/.11)
    put(pos,y,.068,.37 if m%2 else -.37)

# F# minor. Four-bar hook is repeated in a second register and then answered.
chords=[(42,(54,57,61,66)),(38,(50,57,62,66)),(45,(57,61,64,69)),(40,(52,56,59,64))]
A=[
[(0,78,.75),(1,76,.35),(1.5,73,.55),(2.25,69,.62),(3,73,.42),(3.5,76,.38)],
[(0,74,.86),(1,73,.39),(1.5,69,.68),(2.5,66,.42),(3,69,.40),(3.5,73,.38)],
[(0,76,.60),(0.75,81,.57),(1.5,78,.64),(2.5,76,.35),(3.0,73,.78)],
[(0,71,.52),(0.75,73,.44),(1.5,76,.70),(2.5,68,.40),(3,71,.82)]]
B=[
[(0,78,.48),(0.65,81,.56),(1.35,85,.60),(2.1,83,.36),(2.6,81,.45),(3.25,78,.68)],
[(0,78,.64),(0.85,74,.85),(1.85,73,.45),(2.55,69,.65),(3.4,71,.43)],
[(0,73,.50),(0.66,76,.47),(1.3,81,.72),(2.25,83,.47),(2.91,81,.89)],
[(0,80,.54),(0.72,76,.55),(1.5,73,.66),(2.45,71,.53),(3.12,68,.78)]]
def redline_tide():
    for bar in range(16):
        pos=bar*4*beat
        root,ch=chords[bar%4]
        pad(ch,pos)
        for j in range(4):
            b=pos+j*beat
            put(b,kick(time(.25)),.52)
            put(b+beat*.52,hats(time(.12),.030 if j%2 else .022),.12,.41 if j%2 else -.38)
            put(b+beat*.76,hats(time(.09),.016),.056,-.45)
            if j%2: put(b,clap(time(.16)),.24,.05)
            for k,off in enumerate((.20,.50,.75)):
                bass(root+(12 if k==1 and (j+bar)%3==0 else (7 if k==2 and j==3 else 0)),beat*.225,b+beat*off)
            for k in range(4):
                arp(ch[(j+k)%len(ch)]+12,b+beat*k/4)
        if bar%4==3:
            for i in range(5): put(pos+beat*(3+.175*i),clap(time(.1)),.065+i*.018,(-1)**i*.26)
        motifs=B if 8<=bar<12 or bar==15 else A
        for b,m,d in motifs[bar%4]:
            lead(m,beat*d,pos+beat*b,.138 if 4<=bar<12 else .114)
def keys(midi, beats, start, gain, pan=0):
    # A decaying FM tine gives the electric piano a bright attack and soft tail.
    t = time(beats * beat)
    phase = tau * hz(midi) * t
    tine = np.sin(phase + 2.4 * np.exp(-t / .12) * np.sin(phase * 2))
    voice = tine * np.exp(-t / .52) * note_env(t, .005, .07)
    put(start, voice, gain, pan)
    put(start + beat * .75, voice, gain * .16, -pan)


def quay_lights():
    # A syncopated electric-piano groove. The middle eight answers in G minor.
    verse = [(41, (57, 60, 64, 67)), (38, (53, 57, 60, 64)),
             (43, (58, 62, 65, 69)), (36, (52, 58, 62, 67))]
    bridge = [(43, (55, 58, 62, 65)), (46, (57, 62, 65, 69)),
              (45, (55, 61, 64, 67)), (38, (53, 57, 60, 65))]
    hook = [(0.5, 76), (1.25, 72), (2.5, 69), (3.25, 67)]
    for bar in range(bars):
        start = bar * 4 * beat
        root, chord = (bridge if 16 <= bar < 24 else verse)[bar % 4]
        for offset in (0, 1.75, 2.5):
            put(start + offset * beat, kick(time(.25)), .48)
        for offset in (1, 3):
            put(start + offset * beat, clap(time(.16)), .21)
        for j in range(8):
            put(start + (j * .5 + .055 * (j % 2)) * beat, hats(time(.13), .030), .09, .3)
        for offset, interval, length in [(0, 0, .66), (.80, 12, .23), (1.5, 7, .32), (2.25, 0, .64), (3.5, 7, .31)]:
            bass(root + interval, length * beat, start + offset * beat)
        for offset in (.5, 1.75, 3):
            for i, midi in enumerate(chord):
                keys(midi, .64, start + offset * beat, .077, (i - 1.5) * .28)
        if bar % 4 in (0, 2):
            for offset, midi in hook:
                keys(midi + (5 if 16 <= bar < 24 else 0), .72, start + offset * beat, .19, -.22)
        elif bar % 4 == 3:
            for j, midi in enumerate(reversed(chord)):
                keys(midi + 12, .65, start + (1 + j * .67) * beat, .16, .18)


def blue_current():
    # A half-time breakbeat, sustained low bass and a repeating call and response.
    changes = [(40, (55, 59, 64, 66)), (36, (55, 59, 62, 64)),
               (43, (55, 59, 62, 69)), (38, (54, 57, 62, 64))]
    calls = [(0, 71, 1.3), (1.75, 67, .55), (2.75, 66, .90)]
    answers = [(.5, 62, .60), (1.5, 66, .75), (3, 64, .90)]
    for bar in range(bars):
        start = bar * 4 * beat
        root, chord = changes[(bar // 2) % 4]
        pad(chord, start)
        bass(root, 1.45 * beat, start)
        bass(root + (7 if bar % 2 else 0), .90 * beat, start + 2.75 * beat)
        for offset in (0, 1.5, 3.25) if bar % 2 else (0, 2.75):
            put(start + offset * beat, kick(time(.29)), .54)
        put(start + 2 * beat, clap(time(.2)), .29)
        if bar % 4 == 3:
            put(start + 3.75 * beat, clap(time(.09)), .10)
        for j in range(8):
            put(start + j * .5 * beat, hats(time(.14), .04 if j % 2 else .015), .10, -.34)
        for offset, midi, duration in (calls if bar % 2 == 0 else answers):
            if 16 <= bar < 24:
                arp(chord[int(offset) % 4] + 12, start + offset * beat)
            else:
                lead(midi + (12 if bar >= 24 else 0), duration * beat, start + offset * beat, .14)


{"redline-tide": redline_tide, "quay-lights": quay_lights, "blue-current": blue_current}[track]()
mix=np.tanh(mix*1.94)*.90
if track != "redline-tide":
    fade = np.linspace(0, 1, round(.015 * sample_rate))[:, None]
    mix[:len(fade)] *= fade
    mix[-len(fade):] *= fade[::-1]
with wave.open(sys.argv[1],"wb") as w:
    w.setnchannels(2);w.setsampwidth(2);w.setframerate(sample_rate)
    w.writeframes((mix*32767).astype("<i2").tobytes())
