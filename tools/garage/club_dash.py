"""Interior fittings for the four club cars. Blender coordinates are in metres."""
from math import cos, exp, pi, sin

import bpy
from mathutils import Matrix, Vector

from geometry import angles, box, curve, ellipsoid, material, mesh, seq, surface, tube, turned
from profiles import B, R, MR, HATCH
from s30_dash import add_hand, pivot
import r32_cabin


def instrument(kind, x, y, z, radius, trim, bezel, glazing, yaw=0.0, rake=.26):
    frame = r32_cabin.panel_frame(yaw,rake)
    right, normal, up = frame.col[0], -frame.col[1], frame.col[2]
    center = Vector((x, y, z))
    turned("Recessed gauge housing", center, normal,
           [(-.042, radius+.008), (.010, radius+.007), (.014, radius+.004),
            (.013, radius+.0007), (.001, radius)], trim, 56)
    turned("Satin gauge ring", center, normal,
           [(.010, radius+.0038), (.012, radius+.0031), (.011, radius+.0012)], bezel, 56)
    coords = [(0.0, 0.0)] + [(cos(a), sin(a)) for a in angles(64)]
    points = [center + right*(u*radius) + up*(v*radius) for u, v in coords]
    face = mesh("Instrument face", points, [(0, i+1, 1+(i+1)%64) for i in range(64)], glazing, False)
    uv = face.data.uv_layers.new(name="Gauge face and channel")
    for item in face.data.loops:
        u, v = coords[item.vertex_index]
        uv.data[item.index].uv = ((kind+.5+u*.49)/5, .5+v*.49)
    return face


def handwheel(car, center, trim, metal):
    before = set(bpy.context.scene.objects)
    leather = material("Steering leather", (.025,.025,.028), 0, .54)
    seam = material("Wheel stitching", (.27,.14,.08) if car is B else (.23,.23,.22), 0, .78)
    axis = (0,-1,0)
    turned("Leather steering rim",(0,0,0),axis,
           [((.016 if car is R else .017)*sin(a),.161+.014*cos(a)) for a in seq(-pi,pi,17)],leather,96)
    if car is not R:
        tube("Inner leather seam",[(.146*cos(a),-.004,.146*sin(a)) for a in angles(96)],seam,.0012,True,6)
    count = 4 if car is B else 3
    spokes = [0.20,pi-0.20,pi+0.78,-0.78] if count==4 else [0.02,pi-.02,-pi*.5]
    for angle in spokes:
        d = Vector((cos(angle),0,sin(angle)))
        lateral = Vector((-sin(angle),0,cos(angle)))
        width = .018 if car is MR else .028
        outline = [(0.032,-width),(0.140,-.014),(0.161,-.012),(.164,.008),(.123,.020),(.045,width)]
        front = [d*r+lateral*w+Vector((0,-.013*(1-r/.17),0)) for r,w in outline]
        back = [p+Vector((0,.014,0)) for p in front]
        length = len(front)
        sides = [(i,(i+1)%length,(i+1)%length+length,i+length) for i in range(length)]
        mesh("Wheel spoke",front+back,[tuple(reversed(range(length))),tuple(range(length,2*length))]+sides,
             metal if car is MR else trim,False)
    if car is R:
        r32_cabin.wheel_pad(leather,trim,metal,seam)
    elif car is MR:
        turned("Horn button",(0,0,0),axis,[(-.007,.043),(.012,.049),(.018,.040),(.021,0)],leather)
        tube("Centre stripe",[(.160*cos(a),-.018,.160*sin(a)) for a in seq(1.50,1.64,13)],seam,.003)
    else:
        width = .177 if car is B else .128
        box("Padded horn switch",(0,-.014,-.006),(width,.042,.080),leather,.017)
        box("Horn switch inset",(0,-.036,-.006),(.038,.002,.006),metal,.001)
    rim = pivot("ClubRim", set(bpy.context.scene.objects)-before)
    rim.location, rim.rotation_euler = center, (-.37,0,0)
    before = set(bpy.context.scene.objects)
    glove = material("Suede driving glove",(.044,.037,.033),0,.79)
    binding = material("Glove backstay",(.074,.083,.097),0,.60)
    for side in (-1,1):
        add_hand(side,glove,binding,seam)
    grip = pivot("ClubGrip", set(bpy.context.scene.objects)-before)
    grip.parent = rim


def mirror(name, center, eye, rear, half_width, half_height, body, rubber, silver, side=False):
    center = Vector(center)
    normal = ((eye-center).normalized()+Vector(rear).normalized()).normalized()
    right = Vector((0,0,1)).cross(normal).normalized()
    up = normal.cross(right)
    def edge(depth, scale):
        # A rounded rectangular centre glass and a more elliptical door glass.
        power = .74 if side else .34
        ring = []
        for a in angles(64):
            x = abs(cos(a))**power * (1 if cos(a)>=0 else -1)
            y = abs(sin(a))**power * (1 if sin(a)>=0 else -1)
            ring.append(Vector((x*scale*half_width,-depth,y*scale*half_height)))
        return ring
    basis = Matrix((right,-normal,up)).transposed()
    def shell_ring(d,k):
        return [center + basis @ p for p in edge(d,k)]
    shape = [(-.124,.10),(-.103,.62),(-.061,1.05),(-.012,1.11),(0,1.055)] if side else [
        (-.027,.66),(-.020,.95),(-.009,1.10),(.001,1.08)]
    surface("Mirror housing",[shell_ring(d,k) for d,k in shape],body,wrap=True)
    surface("Glass retaining lip",[shell_ring(.001,1.06),shell_ring(.002,1.025),
                                   shell_ring(.001,1.004),shell_ring(-.002,1)],rubber,wrap=True)
    points=[Vector((0,0,0))]+edge(0,1)
    glass=mesh("Silvering",points,[(0,i+1,1+(i+1)%64) for i in range(64)],silver,False)
    uv=glass.data.uv_layers.new(name="Plane coordinates")
    for item in glass.data.loops:
        p=points[item.vertex_index]
        uv.data[item.index].uv=(.5+.5*p.x/half_width,.5+.5*p.z/half_height)
    mount=pivot(name,[glass])
    mount.location=center
    mount.rotation_euler=basis.to_euler()


def simple_dashboard(car,seat,dash_y,face_z,hi,trim,satin,lens):
    # A scalloped top pad rises behind the instrument glasses, then slopes
    # towards the actual lower edge of this model's windscreen.
    rows = []
    for depth, height, brow in [(-.013,-.118,0),(-.012,-.048,0),(.031,-.032,0),
                                (.084,-.040,.145),(.143,-.035,.140),(.228,-.020,.093),
                                (hi-dash_y-.045,-.012,.013)]:
        row=[]
        for x in seq(-.704,.704,63):
            span = (x-seat)/(.24 if car is B else .19)
            hump = exp(-span**4)
            row.append((x,dash_y+depth,face_z+height+brow*hump-.020*abs(x)**2))
        rows.append(row)
    surface("Sculpted dashboard",rows,trim,reverse=True)
    # Clock, lateral load, throttle, road speed and engine speed all have a live sender.
    layouts = {
        B.slug:[(4,-.203,.031),(0,-.112,.050),(1,0,.061),(2,.110,.043),(3,.197,.032)],
        MR.slug:[(0,-.110,.049),(1,.006,.064),(2,.110,.034)],
        HATCH.slug:[(1,-.078,.054),(0,.055,.063),(4,.156,.030)]}
    faces = []
    for kind,dx,r in layouts[car.slug]:
        # A shallow arc turns the five separate 964 gauge cans towards the wheel.
        y = dash_y - (0.28*abs(dx) if car is B else 0)
        z = face_z - .020*(abs(dx)/.20)**2
        faces.append(instrument(kind,seat+dx,y,z,r,trim,satin,lens))
    return faces


def lower_cabin(car, rubber, trim, satin, dash_y, face_z):
    floor = .245 if car is MR else .313
    seat_y = -.18 if car is MR else -.28
    seat_z = .360 if car is MR else .505
    fabric = material("Bound carpet", (.028,.031,.034), 0, .95)
    for side in (-1,1):
        x = .35*side
        for dx in (-.143,.143):
            height = seat_z-.060-floor
            box("Seat track", (x+dx,seat_y,floor+height/2), (.038,.43,height),rubber,.008)
        box("Bound floor mat", (x,.029,floor+.008), (.412,.65,.014),fabric,.005)
        box("Lower fascia", (x,dash_y+.074,face_z-.15), (.653,.145,.16),trim,.033)

    # The transmission tunnel stands between the seats. Its front comes up
    # under the centre stack while both sides meet the pressed floor.
    height = .545 if car is MR else .552 if car is HATCH else .593
    width = .142 if car is MR else .092 if car is HATCH else .123
    rows = []
    for y,h,scale in [(-.72,height-.084,.70),(-.54,height-.026,.83),(-.29,height,.96),
                      (-.06,height,1.0),(.14,height+.018,1.06),(dash_y+.10,face_z-.107,1.37)]:
        rows.append([(width*scale*cos(a),y,floor-.006+(h-floor+.006)*sin(a)**.46)
                     for a in seq(0,pi,19)])
    surface("Centre tunnel surround",rows,trim,reverse=True)
    selector_y = -.054 if car is B else .035
    box("Selector escutcheon",(0,selector_y,height+.007),(width*1.50,.161,.019),rubber,.008)
    turned("Pleated gaiter",(0,selector_y,height+.015),(0,0,1),
           [(0,.052),(.012,.050),(.018,.035),(.028,.040),(.042,.019),(.048,.021),(.061,.010)],rubber,32)
    tube("Selector stem",[(0,selector_y,height+.065),(0,selector_y-.016,height+.106)],satin,.006)
    ellipsoid("Gear knob",(0,selector_y-.016,height+.113),(.021,.026,.027),rubber)

    if car is R: return  # Its door card and mirror sail are fitted with the R32 dashboard.
    for side in (-1,1):
        rows = []
        for y in seq(car.quarter-.065,car.cabin[-1][0]-.050,33):
            wb,wt,belt,roof=curve(car.cabin,y)
            h=.076
            w=wb*(1-h)+wt*h+.027*sin(pi*h)
            z=belt+(roof-.035-belt)*h
            rows.append([(side*(w-inset),y,z-drop) for inset,drop in
                         [(.002,0),(.014,-.001),(.038,.004),(.049,.016),(.049,.077),
                          (.037,.094),(.039,.18),(.054,.235),(.061,.35)]])
        surface("Inner door moulding",rows,trim,reverse=side>0)
        tube("Door glass scraper",[r[1] for r in rows],rubber,.0035)
        insert = [[Vector(p)-Vector((.002*side,0,0)) for p in r[5:7]] for r in rows[2:-3]]
        surface("Recessed door insert",insert,fabric,reverse=side>0)
        pull=[]
        for i in range(8,19):
            p=Vector(rows[i][6])
            p.x-=side*(.003+.041*sin(pi*(i-8)/10))
            p.z+=.033+.026*(i-8)/10
            pull.append(p)
        tube("Interior door pull",pull,rubber,.013,count=12)


def install(car, rubber, paint, crown, front, hi):
    seat = -.353 if car is B else .353
    wheel_y, wheel_z = {B.slug:(-.04,.855), R.slug:(.015,.872),
                        MR.slug:(.056,.735), HATCH.slug:(-.012,.917)}[car.slug]
    dash_y = wheel_y + .244
    face_z = wheel_z+.044
    trim = material("Moulded fascia",(.048,.046,.048) if car is B else (.041,.045,.052),0,.73)
    satin = material("Cluster satin",(.120,.125,.129),.35,.42)
    lower_cabin(car,rubber,trim,satin,dash_y,face_z)
    lens = material("Club instruments",(.095,.100,.105),.03,.26)
    if car is R:
        faces = r32_cabin.dashboard(trim,rubber,satin,lens,instrument)
        r32_cabin.door_caps(trim,rubber)
    else:
        faces = simple_dashboard(car,seat,dash_y,face_z,hi,trim,satin,lens)
    # Wrap the inside of the painted A-pillar from the windscreen seal
    # to the door-glass seal. Both edges follow the shell cross-sections.
    for side in (-1,1):
        wrap=[]
        for y in seq(car.roof[0]+.018,front-.060,35)[:-1]+seq(front-.060,hi-.019,38):
            wb,wt,belt,roof=curve(car.cabin,y)
            section=[Vector(crown(y,u*side))+Vector((-.006*side,0,-drop))
                     for u,drop in [(.931,.006),(.938,.012),(.958,.018),(.980,.019)]]
            for h,inset in [(1.0,.019),(.964,.014),(.923,.009),(.916,.004)]:
                x=wb*(1-h)+wt*h+.027*sin(pi*h)-inset
                section.append(Vector((side*x,y,belt+(roof-.035-belt)*h)))
            wrap.append(section)
        surface("Formed A-pillar trim",wrap,trim,reverse=side>0)
        tube("Windscreen trim welt",[row[0] for row in wrap],rubber,.0018,count=6)
    header=[Vector(crown(front,u))-Vector((0,.002,.013)) for u in seq(-.97,.97,35)]
    tube("Windscreen header",header,trim,.012,count=12)
    pivot("ClubInstruments",faces)
    eye=Vector((seat,wheel_y-.359,wheel_z+.252))
    silver=material("Polished mirror glass",(.49,.53,.55),.94,.11)
    middle=Vector((seat*.34,wheel_y+.126,wheel_z+.290))
    anchor=Vector(crown(front,seat*.17)) - Vector((0,0,.011))
    tube("Mirror mounting arm",[middle+Vector((0,.018,.012)),anchor],rubber,.008,count=12)
    mirror("ClubCentreMirror",middle,eye,(0,-1,-.027),.088,.023,rubber,trim,silver)
    for s in (-1,1):
        cx=s*(.890 if car is R else .857)
        c=Vector((cx,hi-.206,.898))
        tube("Door mirror stem",[(s*.70,hi-.082,.847),c+Vector((0,.062,-.017))],paint,.025)
        mirror("ClubLeftMirror" if s<0 else "ClubRightMirror",c,eye,(s*.105,-1,-.035),
               .084,.047,paint,rubber,silver,True)
    # A fabric headlining shields the painted roof seen through the windscreen header.
    liner=material("Woven headlining",(.110,.105,.099),0,.92)
    lining=[]
    for y in seq(car.roof[0]+.018,front-.009,22):
        lining.append([Vector(crown(y,u))-Vector((0,0,.009)) for u in seq(-.971,.971,27)])
    surface("Roof headlining",lining,liner,reverse=True)
    # Dashboard openings, thumbwheels and column switches cast shadows in both views.
    if car is not R:
        for vx in (-.595,.595,0):
            width = .070 if vx else .127
            box("Recessed air outlet",(vx,dash_y-.014,face_z-.064),(width,.025,.041),rubber,.006)
            for i in range(4):
                box("Vent louvre",(vx,dash_y-.029,face_z-.077+i*.008),(width-.010,.009,.0028),satin,.001)
        for i in range(3):
            turned("Vent selector",((i-1)*.056,dash_y-.030,face_z-.131),(0,-1,0),
                   [(-.012,.013),(.002,.016),(.009,.014),(.009,0)],rubber,32)
    turned("Steering column",(seat,wheel_y,wheel_z),(0,-cos(.37),sin(.37)),
           [(-.25,.034),(-.165,.045),(-.048,.043),(-.015,.025)],trim)
    for s in (-1,1):
        tube("Column stalk",[(seat+s*.033,wheel_y+.063,wheel_z-.033),
                             (seat+s*.147,wheel_y+.064,wheel_z+.013)],rubber,.007)
    handwheel(car,(seat,wheel_y,wheel_z),trim,satin)
