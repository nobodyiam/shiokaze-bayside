"""Draw fictitious private-car plates. Pass a Japanese font path to override."""
from pathlib import Path
import sys
from PIL import Image, ImageFont, ImageDraw

face = sys.argv[1] if len(sys.argv) > 1 else str(next(Path("/System/Library/Fonts").glob("*W6.ttc")))
ink = "#17382b"
sheet = Image.new("RGB", (2048, 128), "#bdc4bf")
for i, number in enumerate(("57-26", "・3 12", "24-65", "78-58", "15-89", "46-17", "82-32", "39-04")):
    p = Image.new("RGB", (512, 256), "#dcdcd0")
    d = ImageDraw.Draw(p)
    d.rounded_rectangle((4, 4, 507, 251), 14, outline="#a5afa8", width=6)
    for x in (96, 416):
        d.ellipse((x-8, 44, x+8, 60), fill="#8f958d")
        d.line((x-5,56,x+5,49), fill=ink, width=2)
    for text, x, y, size in (("横浜 30"+str(i), 256, 49, 59), ("さぬつねらなすむ"[i], 48, 153, 53)):
        d.text((x, y), text, font=ImageFont.truetype(face, size), fill=ink, anchor="mm")
    stamp = Image.new("RGB", (712, 168), "#dcdcd0")
    d = ImageDraw.Draw(stamp)
    d.text((356, 80), number, font=ImageFont.truetype(face, 162), fill=ink, anchor="mm")
    p.paste(stamp.resize((412,151)),(79,87))
    sheet.paste(p.resize((256,128),Image.Resampling.LANCZOS),(i*256,0))
sheet.save("assets/garage/registrations.png")
