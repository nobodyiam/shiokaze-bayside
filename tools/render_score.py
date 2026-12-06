"""Generate 'Redline Tide', the original Shiokaze Bayside synth track.
Usage: python3 tools/render_score.py mix.wav
No samples, tracks or melody borrowed from an existing recording.
"""
import math
import sys
import wave
import numpy as np

sample_rate=32000
bpm=154.0
beat=60/bpm
seconds=16*4*beat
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
mix=np.tanh(mix*1.94)*.90
with wave.open(sys.argv[1],"wb") as w:
    w.setnchannels(2);w.setsampwidth(2);w.setframerate(sample_rate)
    w.writeframes((mix*32767).astype("<i2").tobytes())
