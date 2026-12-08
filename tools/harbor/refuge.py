"""Build the three emergency placards with 'uv run --with pillow tools/harbor/refuge.py'.

Pass a local Japanese sans-serif font path to use another typeface.
"""

from pathlib import Path
import sys

from PIL import Image, ImageDraw, ImageFont

FACE = sys.argv[1] if len(sys.argv)>1 else "/System/Library/Fonts/ヒラギノ角ゴシック W7.ttc"
out = Path(__file__).resolve().parents[2] / "assets/harbor/refuge.png"
atlas = Image.new("L",(1024,1024))
for row in range(3):
    tile = Image.new("L",(1024,256))
    d = ImageDraw.Draw(tile)
    # A runner crossing a doorway. The sign over the door uses the whole
    # row, while the projecting light box only shows the square pictogram.
    d.rectangle((57,25,200,225), fill=255)
    d.ellipse((104,45,137,78), fill=0)
    d.line(((81,115),(95,89),(125,89),(143,107),(175,107)),fill=0,width=12)
    d.line(((125,83),(106,133)),fill=0,width=27)
    d.line(((101,127),(98,158),(71,158)),fill=0,width=16)
    d.line(((108,128),(147,179),(159,181)),fill=0,width=16)
    d.polygon(((57,224),(87,188),(200,188),(200,224)),fill=0)
    d.line(((55,224),(207,224)),fill=255,width=4)
    if row!=1:
        tile.paste(tile.crop((0,0,256,256)).transpose(Image.Transpose.FLIP_LEFT_RIGHT),(0,0))
    for xy,caption,size in [((449,89),"非常口",103),((452,196),"EMERGENCY EXIT",41),
                            ((856,132),f"{row+1:02}",143)]:
        d.text(xy,caption,255,ImageFont.truetype(FACE,size),anchor="mm")
    d.line(((690,35),(690,220)),fill=255,width=5)
    atlas.paste(tile,(0,row*256))
atlas.save(out)
