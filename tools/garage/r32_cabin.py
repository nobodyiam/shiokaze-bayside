"""BNR32-inspired wraparound instrument panel, door caps and three-spoke wheel."""
from math import cos, pi, sin

import bpy
from mathutils import Matrix, Vector

from geometry import box, curve, material, mesh, seq, surface, tube
from profiles import R
from s30_dash import lace_rim


def panel_frame(yaw=0.0, rake=0.0):
    right = Vector((cos(yaw), sin(yaw), 0))
    forward = Vector((-sin(yaw), cos(yaw), 0))
    up = Vector((0, 0, 1))
    return Matrix((right, forward*cos(rake)-up*sin(rake), forward*sin(rake)+up*cos(rake))).transposed()


def perimeter(width, height, radius):
    half_w, half_h = width/2, height/2
    radius = min(half_w, half_h, radius)
    points = []
    for corner, (x, z) in enumerate(((1,1),(-1,1),(-1,-1),(1,-1))):
        for a in seq(corner*pi/2, (corner+1)*pi/2, 7):
            points.append((x*(half_w-radius)+radius*cos(a), z*(half_h-radius)+radius*sin(a)))
    return points


def bezel(name, centre, frame, sections, finish, backing=None):
    """From outside to inside, each contour gives width, height, corner and relief."""
    rows = [[centre+frame @ Vector((x,-depth,z)) for x,z in perimeter(w,h,r)] for w,h,r,depth in sections]
    surface(name, rows, finish, wrap=True)
    if backing:
        mesh(name+" back", rows[-1], [tuple(range(len(rows[-1])))], backing, False)


def legend(text, position, frame, size, ink):
    data = bpy.data.curves.new("Mould legend", "FONT")
    data.body, data.size, data.align_x, data.align_y = text, size, "CENTER", "CENTER"
    obj = bpy.data.objects.new("Legend "+text, data)
    bpy.context.scene.collection.objects.link(obj)
    data.materials.append(ink)
    obj.location = position
    obj.rotation_euler = (frame @ Matrix.Rotation(pi/2,3,"X")).to_euler()


def vent(centre, frame, width, height, black, trim):
    bezel("Recessed air register", centre, frame, [(width+.008,height+.008,.009,-.005),
          (width+.006,height+.006,.008,.003),(width,height,.006,.003),
          (width-.003,height-.004,.005,-.009)], trim, black)
    for i in range(5):
        z = (i-2)*(height-.009)/5
        blade = box("Cambered register blade",centre+frame @ Vector((0,.004,z)),
                    (width-.005,.014,.0025),trim,.001)
        blade.rotation_euler = (frame @ Matrix.Rotation(-.19,3,"X")).to_euler()
    tab = box("Register direction tab",centre+frame @ Vector((width*.16,-.003,0)),(.014,.007,.006),trim,.0018)
    tab.rotation_euler = frame.to_euler()


def dashboard(trim, black, satin, lens, instrument):
    ink = material("Instrument legends",(.40,.44,.44),0,.72)
    insert = material("Carbon grey console finish",(.024,.029,.033),.04,.47)
    pad = []
    for y,z in [(.259,.744),(.253,.790),(.250,.848),(.254,.865),(.271,.878),
                (.296,.883),(.38,.875),(.52,.858),(.66,.834),(.757,.804)]:
        row=[]
        for x in seq(-.755,.755,65):
            roll = (abs(x)/.755)**6
            row.append((x,y-.068*roll,z-.027*roll))
        pad.append(row)
    surface("Full width crash pad",pad,trim)
    # The cluster is recessed into a separate hood. Its lip overhangs the
    # scale faces and the sculpted side cheeks join the surrounding fascia.
    frame = panel_frame(0,.22)
    cluster = Vector((.353,.264,.920))
    bezel("Instrument hood",cluster,frame,[(.445,.171,.071,-.145),(.490,.206,.078,-.059),
          (.502,.214,.083,-.008),(.499,.212,.080,.016),(.484,.196,.075,.025),
          (.466,.177,.068,.019),(.448,.165,.062,-.023)],trim,insert)
    face_center = cluster+frame @ Vector((0,.008,0))
    faces = [instrument(k,*(face_center+frame @ Vector((dx,0,0))),.065,black,satin,lens)
             for k,dx in [(0,-.077),(1,.077)]]
    # Shoulder switches are recessed into each flank of the instrument mask.
    for sign, marks in [(-1,("FAN","A/C")),(1,("LIGHT","FOG"))]:
        for row,mark in enumerate(marks):
            p = cluster+frame @ Vector((sign*.190,-.007,.035-.046*row))
            bezel("Cluster rocker",p,frame,[(.040,.033,.005,0),(.037,.030,.004,.003),
                  (.032,.025,.003,.004)],black,insert)
            legend(mark,p+frame @ Vector((0,-.0046,0)),frame,.0055,ink)

    # The stack leans back and turns towards the right-hand seat. Its rear
    # flange intersects the dash pad while the controls sit in front of it.
    stack = panel_frame(.21,.17)
    centre = Vector((.002,.225,.817))
    bezel("Centre stack shell",centre,stack,[(.224,.273,.014,-.050),(.221,.270,.013,-.009),
          (.216,.265,.012,.002),(.208,.256,.009,.006)],trim,insert)
    for side in (-1,1):
        vent(centre+stack @ Vector((side*.049,-.013,.105)),stack,.088,.035,black,trim)
    aux = centre+stack @ Vector((0,-.013,.051))
    bezel("Triple meter cassette",aux,stack,[(.200,.063,.005,-.002),(.197,.061,.005,.003),
          (.188,.053,.004,0)],black,insert)
    for j,k in enumerate([4,3,2]):
        p = aux+stack @ Vector(((j-1)*.063,-.004,0))
        faces.append(instrument(k,*p,.0235,black,satin,lens,yaw=.21,rake=.17))
    climate = centre+stack @ Vector((0,-.008,-.020))
    bezel("Heater control",climate,stack,[(.197,.049,.004,0),(.193,.045,.003,.002)],black,insert)
    for j,mark in enumerate(("AUTO","OFF","MODE")):
        p = climate+stack @ Vector((.004+.030*j,-.003,-.002))
        bezel("Heater key",p,stack,[(.029,.026,.002,0),(.026,.023,.002,.0015)],trim,black)
        legend(mark,p+stack @ Vector((0,-.002,0)),stack,.006,ink)
    bezel("Heater display",climate+stack @ Vector((-.059,-.004,0)),stack,
          [(.062,.025,.003,0),(.057,.020,.002,-.001)],black,insert)
    legend("22.0",climate+stack @ Vector((-.058,-.0041,0)),stack,.014,ink)
    for x in (-.64,.654):
        side_frame=panel_frame(.12 if x<0 else -.20,.16)
        vent(Vector((x,.212,.831)),side_frame,.090,.042,black,trim)
    # Two long demister slots parallel the base of the windscreen. The
    # louvers sit below the raised lips and cast their own narrow shadows.
    top = panel_frame(0,1.43)
    for side in (-1,1):
        c = Vector((side*.337,.577,.852))
        bezel("Screen demister duct",c,top,[(.360,.029,.013,0),(.356,.027,.012,.002),
              (.345,.018,.008,.002),(.341,.016,.007,-.002)],trim,black)
        for k in range(17):
            slat=box("Demister vane",c+top @ Vector(((k-8)*.020,-.0009,0)),(.002,.003,.017),trim,.0006)
            slat.rotation_euler=top.to_euler()
    return faces


def door_caps(trim, black):
    cloth=material("Woven door insert",(.053,.063,.071),0,.88)
    def waist(y):
        wb,wt,belt,roof=curve(R.cabin,y)
        height=.086
        return wb*(1-height)+wt*height+.027*sin(pi*height), belt+(roof-.035-belt)*height
    for side in (-1,1):
        rows=[]
        for inset,drop in [(.003,-.004),(.012,-.007),(.022,-.003),(.031,.005),(.045,.018),
                           (.054,.035),(.059,.076),(.058,.093),(.042,.102),(.041,.185),(.056,.210)]:
            row=[]
            for y in seq(-.53,.67,49):
                width,belt=waist(y)
                row.append((side*(width-inset),y,belt-drop))
            rows.append(row)
        surface("Door waist and inner panel",rows,trim,reverse=side<0)
        surface("Door cloth inset",[[Vector(p)+Vector((-.001*side,0,0)) for p in row] for row in rows[8:10]],
                cloth,reverse=side<0)
        tube("Inner glass scraper",rows[1],black,.003,False,8)
        # The sail meets the bottom of the A-pillar at its forward tip;
        # its back surface follows the window rather than cutting across it.
        sail=[]
        for y,rise in [(.447,.004),(.452,.093),(.458,.105),(.471,.103),(.56,.054),(.64,.006)]:
            width,belt=waist(y)
            sail.append([(side*(width-inset),y,belt+rise*h-.009)
                         for inset,h in [(.022,0),(.026,.11),(.022,.82),(.017,1),(.009,.98),(.004,0)]])
        surface("Moulded mirror sail",sail,black,wrap=True,reverse=side>0)



def wheel_pad(leather, rubber, satin, seam):
    lace_rim(leather,seam)
    frame=panel_frame()
    centre=Vector((0,-.018,-.004))
    bezel("Contoured horn pad",centre,frame,[(.142,.110,.036,-.018),(.153,.113,.035,-.007),
          (.150,.107,.033,.007),(.135,.094,.030,.016),(.116,.081,.027,.019)],leather,leather)
    # Inset medallion and a small raised horn mark. Both rotate with the rim.
    badge=centre+Vector((0,-.020,.004))
    bezel("Steering medallion",badge,frame,[(.054,.020,.005,0),(.050,.016,.004,.0009)],satin,rubber)
    legend("GT-R",badge+Vector((0,-.0016,0)),frame,.0125,satin)
