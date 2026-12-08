"""Bake unbranded molded markings and their circular shutter integrals."""
from pathlib import Path
import sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont

WIDTH, HEIGHT = 2048, 96
face = sys.argv[1] if len(sys.argv)>1 else "/System/Library/Fonts/Supplemental/DIN Alternate Bold.ttf"
font = ImageFont.truetype(face, 20)
small = ImageFont.truetype(face, 12)
def encode(art):
    height = np.asarray(art, dtype=float)/255
    mean = height.mean(axis=1, keepdims=True)
    integral = (np.cumsum(height-mean, axis=1)-0.5*(height-mean))/WIDTH
    # Pair of linear 8-bit channels stores a signed 16-bit antiderivative.
    code = np.rint((integral*4+0.5)*65535).astype(int)
    assert code.min()>=0 and code.max()<=65535
    return np.stack((np.rint(height*255), code//256, code%256,
                          np.broadcast_to(np.rint(mean*254+1),height.shape)), axis=2).astype("uint8")


rows = []
for fit in ("215/55 R15", "215/50 R17", "245/45 R17", "215/45 R17"):
    art = Image.new("L", (WIDTH, HEIGHT))
    draw = ImageDraw.Draw(art)
    for x, text in ((220, fit), (722, "RADIAL"), (1210, fit), (1660, "TUBELESS")):
        draw.text((x, 43), text, font=font, anchor="mm", fill=225, stroke_width=0)
    for x in (480, 1480):
        draw.text((x, 43), "ROTATION", font=small, anchor="mm", fill=160)
        draw.line([(x + 38, 42), (x + 77, 42), (x + 66, 38)], fill=180, width=2)
    for x in range(0, WIDTH, 9):
        draw.line((x, 70, x+4, 83), fill=91, width=2)
    for y, h in ((9, 125), (13, 69), (65, 87), (87, 130)):
        draw.line((0, y, WIDTH-1, y), fill=h, width=2)
    rows.append(encode(art))
Image.fromarray(np.concatenate(rows)).save(Path(__file__).resolve().parents[2]/"assets/garage/tire-molds.png")

# Truck shoulders bound a broader sidewall and carry the commercial casing
# size. Store it separately to preserve the passenger tyres' four mip rows.
art = Image.new("L", (WIDTH, HEIGHT))
draw = ImageDraw.Draw(art)
truck_font = ImageFont.truetype(face, 31)
for x, word in ((235,"265/55 R19.5"), (736,"BAYSIDE  F-08"),
                (1260,"ALL POSITION"), (1755,"TUBELESS  RADIAL")):
    draw.text((x,46), word, font=truck_font, anchor="mm", fill=236)
for x in (480, 1000, 1490, 2010):
    draw.line((x-17,44,x,35,x+17,44), fill=170, width=3)
    draw.line((x-17,51,x,42,x+17,51), fill=170, width=3)
for y in (10,15,77,85):
    draw.line((0,y,WIDTH-1,y), fill=88, width=2)
Image.fromarray(encode(art)).save(Path(__file__).resolve().parents[2]/"assets/garage/freight-sidewall.png")
