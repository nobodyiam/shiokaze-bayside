"""Printed dial faces and odometer digits shared by four instrument clusters."""
from math import cos, radians, sin
from pathlib import Path
import sys

from PIL import Image, ImageDraw, ImageFont

font_path = sys.argv[1] if len(sys.argv)>1 else "/System/Library/Fonts/Supplemental/DIN Alternate Bold.ttf"
tile = 256
atlas = Image.new("RGB",(5*tile,4*tile+64))
pen = ImageDraw.Draw(atlas)
styles = [("TURBO","efdfc3","f97448",440,8000,6450),("GT-R","d4e5e9","fc654b",400,9000,7650),
          ("MR","e4e9cb","ffa328",440,9000,7300),("CLUB 16","d2ebcf","f87e59",360,9000,7650)]

def text(point,value,size,color):
    pen.text(point,str(value),font=ImageFont.truetype(font_path,size),anchor="mm",fill=color)

for row,(badge,ink,accent,top,rev,limit) in enumerate(styles):
    white,red="#"+ink,"#"+accent
    small = [("THR %",range(0,101,20),4),("LAT G",("-1.5","-1","-.5","0",".5","1","1.5"),4),
             ("SEC",range(0,61,10),5)]
    if row==1:
        small = [("BOOST bar",("-0.8","0","0.8"),4),("OIL °C",(50,100,150),5),
                 ("VOLT",(8,12,16),4)]
    for kind,(label,numbers,minor) in enumerate([
        ("km/h",range(0,top+1,40),4),("RPM x 1000",range(rev//1000+1),5),*small]):
        cx,cy=kind*tile+128,row*tile+128
        pen.ellipse((cx-126,cy-126,cx+126,cy+126),fill=("#141719","#15171c","#192023","#1d2222")[row])
        def at(v,r):
            angle=radians(135+270*v)
            return (cx+r*cos(angle),cy+r*sin(angle))
        outer=118
        if kind==1:
            pen.arc((cx-outer,cy-outer,cx+outer,cy+outer),135+270*limit/rev,405,fill=red,width=7)
        ticks=(len(numbers)-1)*minor
        for i in range(ticks+1):
            main=i%minor==0
            c=red if kind==1 and i/ticks>=limit/rev else white
            pen.line((at(i/ticks,95 if main else 107),at(i/ticks,116)),fill=c,width=3 if main else 2)
            if main: text(at(i/ticks,80),numbers[i//minor],16 if kind==0 else 20,c)
        text((cx,cy+30),label,13,white)
        if kind==0:
            text((cx,cy+62),badge,15,red)
        if kind==1:
            pen.rounded_rectangle((cx-17,cy+50,cx+17,cy+83),3,fill="#090d0d",outline=white,width=1)
for i in range(7):
    text((i*48+24,4*tile+32),i or "N",46,"#ffe7ba")
atlas.save(Path(__file__).resolve().parents[2]/"assets/garage/club-dials.png",optimize=True)
