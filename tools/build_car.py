import bpy, math, bisect, os
from mathutils import Vector
from math import sin,cos,pi,sqrt
args=__import__('sys').argv
out=args[args.index('--')+1] if '--' in args else os.getcwd()
os.makedirs(out,exist_ok=True)
bpy.ops.object.select_all(action='SELECT'); bpy.ops.object.delete(use_global=False)
asset=bpy.data.collections.new('01 | Aonagi GT • vehicle'); bpy.context.scene.collection.children.link(asset)
def m(name,col,metal=0,rough=.34,coat=0,emit=0):
    a=bpy.data.materials.new(name); a.diffuse_color=(*col,1); a.use_nodes=True
    p=a.node_tree.nodes.get('Principled BSDF')
    for k,v in {'Base Color':(*col,1),'Metallic':metal,'Roughness':rough,'Coat Weight':coat,'Coat Roughness':.19,'Emission Color':(*col,1),'Emission Strength':emit}.items():p.inputs[k].default_value=v
    return a
paint=m('01 Bayside cobalt | clearcoat',(.013,.090,.32),.40,.25,.52)
darkpaint=m('02 Lower cobalt',(.025,.084,.21),.43,.34,.42)
glass=m('03 Smoked glass',(.018,.033,.059),.20,.24,.32)
trim=m('04 Satin black seals',(.019,.024,.033),.14,.36)
rubber=m('05 Silica rubber',(.019,.022,.026),.01,.69)
tread=m('06 Tread recess',(.010,.012,.015),0,.8)
metal=m('07 Forged graphite',(.20,.24,.29),.74,.27)
edge=m('08 Machined aluminum',(.50,.61,.72),.75,.22)
rotor=m('09 Vented iron',(.25,.27,.29),.79,.31)
red=m('10 Warm red LED',(.75,.017,.025),.02,.27,.10,1.65)
redlens=m('11 Dark red lens',(.19,.007,.014),.18,.24,.40,.15)
white=m('12 Ice LED',(.67,.84,1),.06,.20,.24,2.2)
white2=m('13 Projector glass',(.22,.35,.48),.55,.21,.45,.24)
black=m('14 Grille / wheel well',(.012,.018,.025),.18,.49)
amber=m('15 Amber indicator',(.92,.26,.019),.05,.32,0,.58)
plate=m('16 Plate porcelain',(.52,.60,.65),.19,.49)
caliper=m('17 Brake caliper',(.52,.053,.018),.28,.28,.2)
carbon=m('18 Satin aero composite',(.036,.042,.055),.37,.30,.24)
def xyz(p):
    x,h,t=p; return (x,-t,h)
def adopt(o):
    for c in list(o.users_collection):c.objects.unlink(o)
    asset.objects.link(o); return o
def mat(o,a):
    if a:o.data.materials.append(a)
    return o
def mesh(n,vs,fs,a,smooth=False):
    me=bpy.data.meshes.new(n);me.from_pydata([xyz(p) for p in vs],[],fs);me.update()
    o=bpy.data.objects.new(n,me);asset.objects.link(o);mat(o,a)
    for p in me.polygons:p.use_smooth=smooth
    bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); bpy.context.view_layer.objects.active=o
    bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT');bpy.ops.mesh.normals_make_consistent(inside=False);bpy.ops.object.mode_set(mode='OBJECT')
    return o
def bevel(o,w,s=3):
    b=o.modifiers.new('Machined edges','BEVEL');b.width=w;b.segments=s
    b=o.modifiers.new('Weighted normals','WEIGHTED_NORMAL');b.keep_sharp=True
    return o
def box(n,p,d,a,w=.02,rot=None):
    bpy.ops.mesh.primitive_cube_add(size=1,location=xyz(p));o=adopt(bpy.context.object);o.name=n;o.dimensions=(d[0],d[2],d[1])
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    if rot:o.rotation_euler=rot
    mat(o,a)
    if w:bevel(o,w)
    return o
def lines(n,coords,a,r=.007,loop=False):
    cu=bpy.data.curves.new(n,'CURVE');cu.dimensions='3D';cu.bevel_depth=r;cu.bevel_resolution=2;cu.resolution_u=4
    s=cu.splines.new('POLY');s.points.add(len(coords)-1)
    for p,c in zip(s.points,coords):p.co=(*xyz(c),1)
    s.use_cyclic_u=loop;o=bpy.data.objects.new(n,cu);asset.objects.link(o);mat(o,a);return o
def surf(n,v,a,th=.012,bev=.01):
    o=mesh(n,v,[tuple(range(len(v)))],a)
    s=o.modifiers.new('Panel depth','SOLIDIFY');s.thickness=th;s.offset=0
    if bev:bevel(o,bev,3)
    return o
def cyl(n,p,rad,depth,a,axis='x',v=48):
    rot={'x':(0,pi/2,0),'t':(pi/2,0,0),'h':(0,0,0)}[axis]
    bpy.ops.mesh.primitive_cylinder_add(vertices=v,radius=rad,depth=depth,location=xyz(p),rotation=rot)
    o=adopt(bpy.context.object);o.name=n;mat(o,a)
    for f in o.data.polygons:f.use_smooth=len(f.vertices)==4
    return bevel(o,.006,2)
def lathe(n,p,profile,a,axis='x',steps=80):
    vs=[]; fs=[]
    for q,r in profile:
        for k in range(steps):
            u=2*pi*k/steps
            vs.append((p[0]+q,p[1]+r*sin(u),p[2]+r*cos(u)) if axis=='x' else (p[0]+r*cos(u),p[1]+r*sin(u),p[2]+q))
    for j in range(len(profile)):
        for k in range(steps):fs.append((j*steps+k,j*steps+(k+1)%steps,((j+1)%len(profile))*steps+(k+1)%steps,((j+1)%len(profile))*steps+k))
    return mesh(n,vs,fs,a,True)
# Front +Y in Blender (towards -Z in Godot). Design length 4.38m, width 1.86m, wheelbase 2.66m.
table=[
(-2.18,.742,.748,.36),(-2.13,.818,.763,.30),(-2.02,.875,.787,.205),(-1.85,.891,.805,.165),
(-1.62,.913,.814,.142),(-1.35,.931,.814,.139),(-1.08,.920,.802,.139),(-.79,.888,.809,.132),
(-.51,.868,.824,.13),(-.11,.868,.827,.13),(.30,.882,.837,.132),(.64,.900,.850,.134),(.94,.926,.856,.140),
(1.30,.944,.852,.142),(1.55,.933,.839,.152),(1.82,.912,.810,.175),(2.02,.881,.794,.21),(2.13,.833,.752,.264),(2.19,.778,.729,.31)]
def row(t):
    i=min(len(table)-2,max(0,bisect.bisect_right([r[0] for r in table],t)-1))
    a,b=table[i:i+2]; k=(t-a[0])/(b[0]-a[0]); return tuple(x+(y-x)*k for x,y in zip(a[1:],b[1:]))
def arch(t):
    u=min(abs(t+1.33),abs(t-1.33));return .323+.369*sqrt(max(0,1-(u/.402)**2)) if u<.402 else .0
def half(t):
    w,top,base=row(t); bottom=max(base,arch(t))
    points=[(0,top,t),(.29*w,top-.001,t),(.62*w,top-.009,t),(.82*w,top-.026,t),(.945*w,top-.051,t),
            (w,top-.092,t),(w*1.004,max(bottom+.025,top-.128),t),
            (.985*w,bottom,t),(.934*w+(.0 if not arch(t) else -.025),bottom-.012,t)]
    return [(x,h,z+max(0,(abs(t)-1.88)/.31)*(1 if t<0 else -1)*(.060*(x/w)**2+.125*max(0,.64-h))) for x,h,z in points]
ts=sorted(set([r[0] for r in table] + [round(-2.18+i*4.37/200,6) for i in range(201)]))
vs=[]; fs=[]
for t in ts:
    a=half(t);vs += [(-x,h,k) for x,h,k in reversed(a[1:])]+a
nc=17
for r in range(len(ts)-1):
    for k in range(nc-1):fs.append((r*nc+k,(r+1)*nc+k,(r+1)*nc+k+1,r*nc+k+1))
    fs.append((r*nc,(r+1)*nc,(r+2)*nc-1,(r+1)*nc-1))
fs += [tuple(reversed(range(nc))),tuple(range(len(vs)-nc,len(vs)))]
body=mesh('Aonagi GT • continuous body and flared arches',vs,fs,paint,True)
for side in [-1,1]:
    for end in [-1.33,1.33]:
        pts=[];inside=[]
        for k in range(45):
            u=-.402+(.804*k/44);t=end+u;h=max(row(t)[2],arch(t))
            pts.append((side*row(t)[0]*.981,h+.007,t));inside.append((side*.645,h-.034,t))
        v=pts+inside;mesh('Sculpted wheel housing',v,[(k,k+1,46+k,45+k) for k in range(44)],black,True)
        lines('Fender lip',pts,darkpaint,.006)
    sidep=[]
    for t in [-.931,-.83,-.71,-.37,.05,.43,.72,.929]:
        w,hh,_=row(t);sidep.append((side*w*1.004,hh-.124,t))
    lines('Shoulder highlight',sidep,paint,.006)
    edgepts=[]
    for t in [-.86,-.70,-.50,-.22,.18,.48,.72,.87]:
        w,hh,z=row(t);edgepts.append((side*w*.983,max(.245,arch(t)+.026),t))
    lines('Rocker upper seam',edgepts,darkpaint,.010)
    box('Satin side skirt', (side*.848,.156,.0),(.102,.057,1.82),carbon,.023)
    w,_,_=row(.59)
    box('Flush door pull', (side*w*.978,.746,.59),(.038,.026,.156),darkpaint,.013)
    def doorp(t,h):
        w,top,_=row(t);return (side*w*(1.006 if h>top-.22 else .999),h,t)
    lines('Door shutline',[doorp(t,h) for t,h in [(-.51,.756),(-.57,.63),(-.53,.39),(-.42,.267),(.53,.268),(.69,.35),(.73,.57),(.63,.767)]],trim,.0047)
# lofted greenhouse built as curved front/rear glass, painted roof, and two side windows separated by pillars.
cab=[(-.86,.638,.818,.811,.598),(-.72,.666,.937,.833,.560),(-.51,.673,1.095,.835,.523),
     (-.31,.669,1.227,.847,.495),(-.14,.666,1.282,.861,.489),(.16,.662,1.294,.869,.482),
     (.45,.654,1.278,.864,.478),(.66,.639,1.209,.855,.465),(.89,.620,1.096,.849,.490),
     (1.12,.596,.969,.839,.519),(1.34,.569,.857,.830,.546)]
def piece(n,indices,a,mode):
    if mode=='top':
        v=[]
        for j in indices:
            t,w,h,lo,tw=cab[j];v += [(u*tw,h-.040*abs(u)**2,t) for u in [-1,-.75,-.5,-.25,0,.25,.5,.75,1]]
        mesh(n,v,[(j*9+k,(j+1)*9+k,(j+1)*9+k+1,j*9+k+1) for j in range(len(indices)-1) for k in range(8)],a,True)
    else:
        for side in [-1,1]:
            v=[]
            for j in indices:
                t,w,h,lo,tw=cab[j];v.extend([(side*w,lo,t),(side*((w+tw)/2+.016),(lo+h-.040)/2,t),(side*tw,h-.04,t)])
            mesh(n,v,[(j*3+k,(j+1)*3+k,(j+1)*3+k+1,j*3+k+1) for j in range(len(indices)-1) for k in range(2)],a,True)
piece('Laminated windshield',range(0,5),glass,'top')
piece('Painted roof panel',range(4,8),paint,'top')
piece('Heated rear glass',range(7,11),glass,'top')
piece('Raked A-pillars',range(0,3),paint,'side')
piece('Side cabin glass',range(2,9),glass,'side')
piece('Sculpted C-pillars',range(8,11),paint,'side')
for s in [-1,1]:
    lines('Window belt seal',[(s*w,lo+.006,t) for t,w,h,lo,tw in cab],trim,.012)
    lines('Roof drip molding',[(s*tw,h-.035,t) for t,w,h,lo,tw in cab],darkpaint,.009)
    t,w,h,lo,tw=cab[6]
    lines('Black B pillar',[(s*w,lo,t+.03),(s*((w+tw)/2+.017),(lo+h-.04)/2,t),(s*tw,h-.04,t-.023)],trim,.023)
    box('Mirror triangular mount',(s*.701,.866,-.598),(.18,.063,.110),trim,.019,rot=(0,s*.08,0))
    box('Painted side mirror shell',(s*.912,.913,-.605),(.225,.106,.166),paint,.047,rot=(0,0,s*.12))
    box('Mirror glass',(s*.921,.913,-.520),(.157,.062,.010),edge,.020,rot=(0,0,s*.12))
# Shut-lines and small reflections on bonnet and deck.
for s in [-1,1]:
    pts=[]
    for t,x in [(-2.10,.57),(-1.92,.59),(-1.66,.60),(-1.34,.62),(-1.00,.62),(-.85,.58)]:
        w,h,_=row(t);pts.append((s*x,h-.015,t))
    lines('Inset bonnet shut line',pts,trim,.006)
lines('Hood front shut line',[(-.57,.750,-2.10),(-.38,.760,-2.10),(0,.765,-2.105),(.38,.760,-2.10),(.57,.750,-2.10)],trim,.006)
# Sculpted bumper fascia, recessed openings and a thin shelf under the lamps.
def bumper_profile(n,z,sign,a):
    verts=[]; faces=[]
    for i,(x,hi,lo,tip) in enumerate([(-.86,.425,.351,.10),(-.74,.50,.257,.056),(-.55,.511,.238,.036),(-.37,.527,.232,.012),(0,.532,.229,0),(.37,.527,.232,.012),(.55,.511,.238,.036),(.74,.50,.257,.056),(.86,.425,.351,.10)]):
        verts.extend([(x,hi,z-sign*tip),(x,(hi+lo)/2,z-sign*(tip-.012)),(x,lo,z-sign*(tip+.026))])
        if i:
            faces.extend([(3*i-3+k,3*i+k,3*i+k+1,3*i-2+k) for k in range(2)])
    o=mesh(n,verts,faces,a,True)
    mod=o.modifiers.new('Fascia thickness','SOLIDIFY');mod.thickness=.025
    return o
bumper_profile('Lower front bumper inset',-2.211,-1,carbon)
bumper_profile('Lower rear bumper inset',2.193,1,carbon)
# Front optics: layered charcoal housings, projectors, and thin running light.
for s in [-1,1]:
    p=[(s*.377,.738,-2.190),(s*.765,.724,-2.164),(s*.856,.678,-2.099),(s*.808,.600,-2.111),(s*.419,.614,-2.194)]
    surf('Smoked headlamp housing',p,trim,.027,.014)
    lines('Headlamp running light',[(s*.413,.719,-2.21),(s*.64,.718,-2.20),(s*.775,.715,-2.157),(s*.821,.678,-2.096)],white,.009)
    for x,dep in [(s*.502,-2.211),(s*.619,-2.199)]:
        cyl('Projector surround',(x,.668,dep),.041,.023,edge,'t')
        cyl('Projector optic',(x,.667,dep-.014),.029,.018,white2,'t')
        box('Projector LED highlight',(x,.674,dep-.025),(.035,.010,.006),white,.003)
    box('Amber corner marker',(s*.775,.656,-2.151),(.081,.013,.010),amber,.005,rot=(0,0,s*.29))
    box('Brake cooling duct',(s*.644,.371,-2.098),(.280,.139,.076),black,.050,rot=(0,0,s*.14))
    for k in [-1,0,1]:
        box('Duct louvre',(s*.643,.371+.031*k,-2.142),(.205,.010,.017),carbon,.004,rot=(0,0,s*.14))
box('Upper grille recess',(0,.653,-2.187),(.755,.107,.055),black,.019)
for k in [-1,0,1]:box('Upper grille blade',(0,.654+k*.025,-2.222),(.671,.010,.018),carbon,.004)
box('Lower intake recess',(0,.347,-2.195),(.91,.197,.043),black,.048)
for k in range(8):box('Intercooler fin',(0,.270+k*.0205,-2.233),(.785,.006,.014),carbon,.002)
for k in range(10):box('Intake upright',((k-4.5)*.075,.345,-2.241),(.006,.158,.011),black,.002)
box('Rounded chin lip',(0,.217,-2.105),(1.56,.065,.25),carbon,.032)
# Rear optics and trim. Four round LED halos, actual geometry rather than stickers.
lens_centers=[]
for s in [-1,1]:
    surf('Rear smoked lamp mask',[(s*.325,.746,2.179),(s*.769,.741,2.161),(s*.844,.689,2.097),(s*.786,.514,2.132),(s*.321,.536,2.183)],trim,.028,.020)
    for x,h,t,rad in [(s*.666,.640,2.172,.098),(s*.423,.639,2.193,.077)]:
        lens_centers.append([x,h,t])
        cyl('Lamp bezel',(x,h,t),rad+.014,.039,trim,'t')
        cyl('Lens center',(x,h,t+.028),rad*.79,.021,redlens,'t')
        lathe('Taillight LED annulus',(x,h,t+.036),[(-.008,rad-.016),(.004,rad-.017),(.013,rad-.010),(.013,rad-.001),(.002,rad+.004),(-.009,rad+.002)],red,'t',64)
        lathe('Tail lamp outer lens seam',(x,h,t+.037),[(-.005,rad+.008),(.003,rad+.008),(.003,rad+.011),(-.005,rad+.011)],redlens,'t',64)
    box('Bumper reflector',(s*.664,.418,2.130),(.195,.022,.017),redlens,.009,rot=(0,0,-s*.13))
    cyl('Titanium exhaust',(s*.646,.266,2.143),.077,.14,edge,'t')
    cyl('Exhaust depth',(s*.646,.266,2.221),.061,.014,black,'t')
box('Rear diffuser',(0,.236,2.087),(1.33,.124,.185),carbon,.030)
for x in [-.41,-.21,.21,.41]:box('Diffuser fin',(x,.197,2.119),(.026,.101,.221),black,.009)
box('Plate recess',(0,.519,2.180),(.410,.189,.054),darkpaint,.030)
box('SHIOKAZE plate',(0,.522,2.219),(.325,.143,.018),plate,.009)
def textob(n,string,p,size,a,front=False):
    cu=bpy.data.curves.new(n,'FONT');cu.body=string;cu.size=size;cu.align_x='CENTER';cu.align_y='CENTER';cu.extrude=.0005
    o=bpy.data.objects.new(n,cu);asset.objects.link(o);mat(o,a);o.location=xyz(p);o.rotation_euler=(pi/2,0,pi if front else 0);return o
textob('Rear number','37-26',(0,.516,2.233),.080,trim)
textob('Plate district','SHIOKAZE',(0,.565,2.233),.033,trim)
textob('Trunk lettering','A O N A G I',(0,.700,2.213),.057,edge)
textob('Upper grille marque','A',(0,.653,-2.238),.062,edge,True)
# Deck-mounted touring wing with shaped airfoil and separate pedestals.
for s in [-1,1]:
    w=s*.572
    surf('Wing stanchion',[(w,.822,1.70),(w,1.011,1.77),(w,1.035,1.96),(w,.819,1.929)],darkpaint,.062,.027)
wing_x=[-.845,-.76,-.52,-.21,0,.21,.52,.76,.845]
vv=[]
for x in wing_x:
    c=1.846+.036*abs(x)/.845; q=1.041+.062*(abs(x)/.845)**2
    vv.extend([(x,q-.015,c-.157),(x,q+.020,c-.098),(x,q+.021,c+.081),(x,q+.004,c+.160),(x,q-.015,c+.103),(x,q-.027,c-.084)])
faces=[(j*6+k,(j+1)*6+k,(j+1)*6+(k+1)%6,j*6+(k+1)%6) for j in range(len(wing_x)-1) for k in range(6)]
faces.extend([tuple(reversed(range(6))),tuple(range(len(vv)-6,len(vv)))])
bevel(mesh('Swept touring wing airfoil',vv,faces,paint,True),.009,3)
box('Middle stop lamp',(0,1.013,1.994),(.275,.014,.014),red,.006)
# Wheels: toroidal radial carcass, incised groove bands, dish, spokes, and independent brakes.
def parent_keep(o,p):
    w=o.matrix_world.copy();o.parent=p;o.matrix_world=w
hubs=[]
for s in [-1,1]:
 for t in [-1.33,1.33]:
    x=s*.796; h=.337
    name='Wheel'+('Front' if t<0 else 'Rear')+('L' if s<0 else 'R')
    pivot=bpy.data.objects.new(name,None);asset.objects.link(pivot);pivot.location=xyz((x,h,t));pivot.empty_display_size=.06; bpy.context.view_layer.update()
    kids=[];sg=s
    profile=[(-.115,.234),(-.127,.273),(-.127,.301),(-.108,.321),(-.081,.332),(-.045,.336),(.045,.336),(.081,.332),(.108,.321),(.127,.301),(.127,.272),(.115,.234)]
    kids += [lathe('Rounded performance tire',(x,h,t),profile,rubber)]
    for q in [-.069,-.031,.031,.069]:
        radius=.333 if abs(q)>.045 else .337
        kids.append(lathe('Circumferential tread groove',(x,h,t),[(q-.004,radius-.002),(q-.004,radius+.001),(q+.004,radius+.001),(q+.004,radius-.002)],tread,steps=80))
    kids.append(lathe('Forged wheel barrel',(x,h,t),[(s*q,r) for q,r in [(-.079,.218),(-.079,.241),(.101,.242),(.123,.226),(.123,.215),(.095,.217)]],metal))
    kids.append(lathe('Diamond cut rim lip',(x,h,t),[(s*q,r) for q,r in [(.119,.221),(.128,.221),(.128,.239),(.119,.241)]],edge))
    cyl('Vented brake rotor',(x+s*.011,h,t),.192,.032,rotor)
    lathe('Machined rotor ring',(x+s*.032,h,t),[(-.005,.142),(.006,.142),(.006,.179),(-.005,.179)],edge)
    box('Fixed caliper',(x+s*.047,h+.065,t+.147),(.070,.142,.084),caliper,.023,rot=(.30,0,0))
    kids.append(cyl('Hub disc',(x+s*.082,h,t),.079,.043,metal))
    kids.append(cyl('Center cap',(x+s*.110,h,t),.044,.024,edge))
    for k in range(5):
        a=2*pi*k/5+.18
        kids.append(cyl('Recessed lug nut',(x+s*.107,h+sin(a)*.056,t+cos(a)*.056),.010,.024,black,v=10))
    for k in range(10):
        a=k*2*pi/10+.04
        v=[]
        for r,offset,width,q in [(.057,0,.025,.071),(.117,.049,.022,.095),(.219,.12,.014,.113)]:
            for side in [-1,1]:
                u=a+offset+side*width/r
                v.append((x+s*q,h+r*sin(u),t+r*cos(u)))
        o=mesh('Split forged spoke',v,[(0,1,3,2),(2,3,5,4)],metal,True)
        th=o.modifiers.new('Spoke thickness','SOLIDIFY');th.thickness=.019;bevel(o,.007,2)
        kids.append(o)
    for o in kids:parent_keep(o,pivot)
# Export only the vehicle.
bpy.ops.object.select_all(action='DESELECT')
for o in list(asset.objects):
    # glTF may not export Blender curves/text; bake them as geometry.
    if o.type in {'CURVE','FONT'}:
        bpy.ops.object.select_all(action='DESELECT');o.select_set(True);bpy.context.view_layer.objects.active=o
        bpy.ops.object.convert(target='MESH')
bpy.ops.object.select_all(action='DESELECT')
for o in asset.objects:o.select_set(True)
bpy.ops.export_scene.gltf(filepath=os.path.join(out,'aonagi-gt.glb'),export_format='GLB',use_selection=True,export_apply=True,export_yup=True)
# Neutral product-photo setup stays in the editable Blender source, not the game asset.
bpy.ops.object.select_all(action='DESELECT')
scene=bpy.context.scene
scene.world.color=(.20,.20,.20)
ground=m('Studio | charcoal slate',(.038,.049,.068),.26,.29)
bpy.ops.mesh.primitive_plane_add(size=200,location=(0,0,-.004));mat(bpy.context.object,ground);bpy.context.object.name='Studio sweep'
def area(n,loc,targ,power,col,size,size_y):
    d=bpy.data.lights.new(n,'AREA');d.energy=power;d.color=col;d.shape='RECTANGLE';d.size=size;d.size_y=size_y
    o=bpy.data.objects.new(n,d);scene.collection.objects.link(o);o.location=loc
    o.rotation_euler=(Vector(targ)-o.location).to_track_quat('-Z','Y').to_euler()
area('Key | warm strip',(-1.7,2.6,4.8),(0,0,.5),1050,(1,.87,.75),5.5,2.0)
area('Side | large silver card',(4.2,1.9,2.8),(0,0,.65),770,(.77,.87,1),6,2.2)
area('Rear | cold edge',(-2.4,-4.3,2.9),(0,0,.5),1080,(.52,.72,1),4.4,1.35)
area('Front fill',(2.0,5.2,1.9),(0,0,.6),460,(.94,.96,1),3.7,1.6)
area('Top gradient',(0,-1,6.8),(0,0,.3),540,(.89,.94,1),4.2,3.9)
def camera(n,loc,target):
    d=bpy.data.cameras.new(n);d.lens=51;o=bpy.data.objects.new(n,d);scene.collection.objects.link(o);o.location=loc
    o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler();return o
front=camera('01 | Front three-quarter',(5.7,7.45,2.63),(0,0,.57))
rear=camera('02 | Rear three-quarter',(-6.1,-6.9,2.65),(0,0,.55))
scene.camera=front
scene.render.engine='CYCLES';scene.cycles.samples=48;scene.cycles.use_denoising=False
scene.render.resolution_x=1280;scene.render.resolution_y=720;scene.render.resolution_percentage=100
scene.render.image_settings.file_format='PNG';scene.view_settings.view_transform='AgX'
for screen in bpy.data.screens:
    for ar in screen.areas:
        if ar.type=='VIEW_3D':
            ar.spaces.active.region_3d.view_perspective='CAMERA'
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(out,'Aonagi-GT.blend'))
if os.environ.get('STUDIO','1')=='1':
    for label,cam in [('Front',front),('Rear',rear)]:
        scene.camera=cam;scene.render.filepath=os.path.join(out,'Aonagi-'+label+'.png');bpy.ops.render.render(write_still=True)
print('VEHICLE_BUILD_COMPLETE')
