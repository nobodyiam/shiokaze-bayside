"""Generate the backlit instrument faces. Pass a TrueType font path to override."""

import sys
from math import cos, radians, sin
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

font = sys.argv[1] if len(sys.argv) > 1 else "/System/Library/Fonts/Supplemental/DIN Alternate Bold.ttf"
image = Image.new("RGB", (1536, 1024))
draw = ImageDraw.Draw(image)
white, red = "#ffe4a0", "#ff5129"


def label(p, value, size, ink=white):
    draw.text(p, str(value), fill=ink, font=ImageFont.truetype(font, size), anchor="mm")


for i, (name, labels, ticks) in enumerate(
    (
        ("SEC", range(0, 61, 10), 5),
        ("LOAD %", range(0, 101, 20), 5),
        ("LAT G", ("0", ".5", "1", "1.5"), 5),
        ("km/h", range(0, 301, 30), 6),
        ("x1000 RPM", range(9), 5),
    )
):
    x, y = i % 3 * 512 + 256, i // 3 * 512 + 256

    def at(v, r, x=x, y=y):
        a = radians(v * 270 + 135)
        return x + r * cos(a), y + r * sin(a)

    draw.arc((x - 231, y - 231, x + 231, y + 231), 135, 405, fill="#947345", width=2)
    if i == 4:
        draw.arc((x - 233, y - 233, x + 233, y + 233), 135 + 270 * 0.83125, 405, fill=red, width=16)
    count = (len(labels) - 1) * ticks
    for j in range(count + 1):
        v = j / count
        major = j % ticks == 0
        draw.line((at(v, 190 if major else 207), at(v, 226)), fill=white, width=9 if major else 4)
        if major:
            label(
                at(v, 150), labels[j // ticks], 34 if i == 3 else 55, red if i == 4 and v > 0.831 else white
            )
    label((x, y + 72), name, 29 if i >= 3 else 37)
    if i == 3:
        label((x, y + 142), "S 3 0", 29, "#d48241")
    if i == 4:
        draw.rounded_rectangle((x - 32, y + 103, x + 32, y + 187), 7, outline="#956333", width=3)
for gear in range(8):
    label((1056 + gear * 64, 768), gear or "N", 72)
image.save(Path(__file__).resolve().parents[2] / "assets/garage/s30-dials.png")
