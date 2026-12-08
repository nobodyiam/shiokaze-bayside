"""Paint the enameled hood panels and number plates of the port's centre-cab diesel."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
import random

root = Path(__file__).resolve().parents[2]
canvas = Image.new("RGB", (1024, 256), "#843a32")
pen = ImageDraw.Draw(canvas)
font = ImageFont.truetype("Helvetica.ttc", 30)
small = ImageFont.truetype("Helvetica.ttc", 14)
rng = random.Random(504)
# The relief is baked in the painted panel, allowing the fins to filter down at a distance.
for x in range(canvas.width):
    fade = 1.8 * rng.random()
    pen.line((x, 0, x, 255), fill=(int(151 + fade), int(60 + fade), int(47 + fade)))
pen.rectangle((0, 144, 1024, 166), fill="#e0d2b5")
pen.rectangle((0, 167, 1024, 171), fill="#b78c68")
for x in range(13, 1018, 126):
    pen.rounded_rectangle((x, 12, x+111, 233), radius=3, outline="#68372f", width=2)
    for y in range(30, 124, 9):
        pen.rectangle((x+10, y, x+100, y+5), fill="#593832")
        pen.line((x+11, y, x+99, y), fill="#a16b59", width=2)
    for offset in (24, 202):
        pen.ellipse((x+4, offset, x+7, offset+3), fill="#bb8570")
    pen.line((x+96, 188, x+96, 202), fill="#332b28", width=3)
pen.rounded_rectangle((650, 54, 877, 124), radius=4, fill="#293533", outline="#ae9b77", width=3)
pen.text((763, 78), "D 504", fill="#e6d9bb", font=font, anchor="mm", stroke_width=1)
pen.text((764, 109), "SHIOKAZE RAIL", fill="#ccc3b2", font=small, anchor="mm")
canvas.save(root / "assets/harbor/shunter-side.png", optimize=True)

plaque = Image.new("RGB", (768, 128), "#d8d0b4")
letter = ImageDraw.Draw(plaque)
letter.rounded_rectangle((5, 5, 762, 122), radius=9, outline="#45544d", width=4)
jp_font = next(Path("/System/Library/Fonts").glob("*角*W6.ttc"))
letter.text((301, 57), "汐 風 臨 港 線", font=ImageFont.truetype(str(jp_font), 57),
            fill="#233e37", anchor="mm")
letter.text((303, 101), "S H I O K A Z E    P O R T    R A I L W A Y",
            font=ImageFont.truetype("Helvetica.ttc", 17), fill="#49564c", anchor="mm")
letter.rounded_rectangle((575, 17, 747, 110), radius=3, fill="#344b45")
letter.text((662, 63), "04", font=ImageFont.truetype("Helvetica.ttc", 69), fill="#e1dcc5", anchor="mm")
for x in (16, 752):
    for y in (16, 112):
        letter.ellipse((x-3, y-3, x+3, y+3), fill="#6c7369")
plaque.save(root / "assets/harbor/railway-plate.png", optimize=True)
