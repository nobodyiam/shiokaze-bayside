"""Generate a black pine bough, evergreen spray, susuki and trailing vine.

uv run --with pillow python tools/harbor/shore_plants.py
"""
from math import cos, sin, sqrt, pi
from pathlib import Path
from random import Random

from PIL import Image, ImageDraw


rng = Random(75311)
rand = rng.uniform
size = 1536
output = Path(__file__).resolve().parents[2] / "assets/harbor/shore-plants.png"


def color(base, value):
    return tuple(min(255, round(x * value)) for x in base)


def point(p):
    return p.real * size, p.imag * size


def polar(angle):
    return complex(cos(angle), sin(angle))


def limb(root, tip, width, tone, bend=0j):
    mid = 0.52*root + 0.48*tip + bend
    across = 0.5j * width * (tip-root) / max(0.001, abs(tip-root))
    draw.polygon([point(p) for p in (root-across, mid-across*0.7, tip,
                                     mid+across*0.7, root+across)], tone)


def pine():
    # Needle whorls on separate candles give broken, wind-combed outer edges.
    limbs = []
    trunk = 0.5+0.92j
    for i in range(12):
        a = i*2.39996
        h = sqrt(i/12)
        limbs.append(0.5+0.51j + complex(cos(a)*0.32, sin(a)*0.20)*h)
    tips = []
    for b in limbs:
        limb(trunk, b, 0.015, (73,58,43), 0.09j)
        for _ in range(14):
            end = b+complex(rand(-0.095,0.095),rand(-0.10,0.10))
            root = b*0.76+trunk*0.24
            limb(root,end,0.007,(89,64,41))
            tips.append((end,rand(0.69,1.16)*(.78+.51*(.66-end.imag))))
    rng.shuffle(tips)
    for p, bright in tips:
        length = rand(0.047,0.089)
        yaw = (p.real-0.5)*1.51 + rand(-0.6,0.6)
        for _ in range(102):
            a = -pi/2 + yaw + rand(-1.8,1.8)
            base = p - 1j*length*rand(0,0.5)
            tip = base + polar(a)*length*rand(0.44,1.34)
            light = bright*rand(0.51,1.34)*(1-0.17*sin(a))
            tone = (119,125,57) if rng.random()<0.16 else (71,99,68)
            limb(base,tip,rand(0.0020,0.0035),color(tone,light),-0.007j)


def leaf(base, axis, light):
    mid = base+axis*(0.57+0.052j)
    end = base+axis
    tone = rng.choice([(79,106,67),(93,110,51),(119,127,69),(58,95,72)])
    for side in (-1,1):
        width = axis*1j*side
        rim = (base,base+0.32*axis+0.21*width,mid+0.25*width,end,mid)
        draw.polygon([point(p) for p in rim],color(tone,light*(1+side*0.19)))
    draw.line([point(base),point(mid),point(end)],color(tone,light*1.34))


def shrub():
    for _ in range(80):
        x = rand(-0.35,0.35)
        y = rand(0.16,0.57)+1.5*x*x
        tip = complex(0.50+x,y)
        base = 0.5+0.98j + x*0.35
        limb(base,tip,0.011,(70,58,47))
        for j in range(14):
            t = 0.20+0.8*j/13
            at = base*(1-t)+tip*t
            a = -1.57+rand(-0.5,0.5)+(-1)**j*rand(0.4,1.15)+x
            leaf(at,polar(a)*rand(0.05,0.095),rand(0.55,1.39)*(1.27-0.76*at.imag))


def grass():
    for _ in range(96):
        x = rand(-0.46,0.46)
        root = complex(0.5+0.32*x+rand(-0.04,0.04),0.99)
        tip = complex(0.49+x,rand(0.18,0.66)+x*x)
        bend = complex(-x*0.107,-0.47*abs(x))
        width = rand(0.004,0.013)
        tone = rng.choice([(130,131,65),(146,118,61),(95,121,63),(194,158,92)])
        bright = rand(0.65,1.18)
        prev = root
        for k in range(1,16):
            t = k/15
            cur = root*(1-t) + tip*t + bend*(4*t*(1-t))
            draw.line([point(prev),point(cur)],color(tone,bright*(0.55+0.54*t)),1+int(size*width*(1-t*t)))
            prev = cur
    for _ in range(10):
        tip = complex(rand(0.24,0.77),rand(0.11,0.29))
        limb(0.5+0.91j,tip,0.006,(186,159,95),-0.034)
        bright = rand(0.64,1.15)
        for j in range(52):
            start = tip + (1j-0.29)*j*0.0021
            length = 0.056+0.0009*j
            end = start + complex(rand(0.1,1.0),rand(-0.9,-0.4))*length
            limb(start,end,0.0026,color((226,211,175),bright*rand(0.74,1.11)),-0.019j)


def vine():
    for _ in range(20):
        x = rand(-0.35,0.35)
        y = rand(0.35,0.95)-1.89*x*x
        p = complex(0.49+x,0.012)
        for k in range(round(y*22)):
            q = p+complex(rand(-0.013,0.013),0.044)
            draw.line([point(p),point(q)],(80,61,42),4)
            leaf(q,polar(pi*0.5 + (-1)**k*rand(0.41,1.3))*rand(0.052,0.081),rand(0.43,1.12))
            p = q


if __name__ == "__main__":
    atlas = Image.new("RGBA",(1024,1024))
    for i, paint in enumerate((pine,shrub,grass,vine)):
        tile = Image.new("RGBA",(size,size))
        draw = ImageDraw.Draw(tile)
        paint()
        atlas.paste(tile.resize((512,512),Image.Resampling.LANCZOS),(512*(i%2),512*(i//2)))
    atlas.save(output)
