"""Build the three original traffic meshes in game metres (+Y up, -Z forward).

From the project root: uv run --with numpy --with scipy python tools/garage/fleet.py
Panel number and panel coordinates share the UV set. The game renders each
indexed shell and interior with one opaque material and one glazing surface.
"""

import json
from math import cos, pi, sin, sqrt
from pathlib import Path
import struct

import numpy as np
from scipy.interpolate import PchipInterpolator

PAINT, RUBBER, METAL, SIDE, SCREEN, BACK, TYRE, WHEEL = range(8)
STOP, HEAD, PLATE, VENT, MIRROR, MARK, DOOR, BUMPER, BADGE = range(8, 17)
TRIM, SKIN, FABRIC = range(17,20)
PRESSED_STEEL, AXLE_HUB = 20, 21
NAMES = ("saloon", "wagon", "freight")
AXLES = ((-1.35, 1.46), (-1.35, 1.46), (-2.64, 0.76, 2.56))
HALF_TRACK = (0.765, 0.803, 0.877)
RADIUS = (0.322, 0.343, 0.380)
DEST = Path("assets/garage")


def unit(a):
    return a / np.maximum(1e-10, np.linalg.norm(a, axis=-1, keepdims=True))


class Mesh:
    def __init__(self):
        self.pos, self.normal, self.uv, self.tri = [], [], [], []

    def grid(self, patch, region, outward=None, coords=None, normals=None):
        points = np.array(patch, dtype=float)
        m, n, _ = points.shape
        p = points.reshape(-1, 3)
        q = np.arange(m * n).reshape(m, n)[:-1, :-1].ravel()
        tri = np.array([q, q+1, q+n+1, q, q+n+1, q+n]).T.reshape(-1, 3)
        a, b, c = p[tri.T]
        face = np.cross(b - a, c - a)
        ok = np.linalg.norm(face, axis=1) > 1e-10
        tri, face = tri[ok], unit(face[ok])
        if not len(tri):
            return
        # Winding follows the indicated outward half-space, including on
        # mirrored parts. A closed lathe supplies its own winding.
        if outward is not None and (face @ outward).sum() < 0:
            tri = tri[:, ::-1]
            face = -face
        if normals is None:
            # Weld coincident ends of the lathe and repeated vertices on
            # clipped rows. Keep hard edges between separate patches.
            _, remap = np.unique(np.round(p, 6), axis=0, return_inverse=True)
            remap = remap.ravel()
            normal = np.zeros_like(p)
            for k in range(3):
                a, b, c = p[np.roll(tri.T, -k, axis=0)]
                angle = np.arccos(np.clip(np.einsum('ij,ij->i', unit(b-a), unit(c-a)), -1, 1))
                np.add.at(normal, remap[tri[:, k]], angle[:, None]*face)
            normals = unit(normal[remap])
        if coords is None:
            coords = np.array(np.meshgrid(np.linspace(0, 1, n), np.linspace(0, 1, m))).T.swapaxes(0, 1)
        uv = np.asarray(coords).reshape(-1, 2).copy()
        uv[:, 0] = region + 0.125 + 0.75 * uv[:, 0]
        self.tri.extend(len(self.pos) + tri)
        self.pos.extend(p)
        self.normal.extend(np.asarray(normals).reshape(-1, 3))
        self.uv.extend(uv)

    def box(self, p, size, region):
        for a in range(3):
            base = np.eye(3)
            for sign in (-1, 1):
                n = sign * base[a]
                u, v = base[(a+1) % 3], base[(a+2) % 3]
                self.grid([[p + (n+i*u+j*v)*size*0.5 for i in (-1, 1)] for j in (-1, 1)], region, n)

    def lathe(self, centre, axis, profile, region, segments=24):
        n = unit(np.array(axis, dtype=float))
        u = unit(np.cross(n, np.eye(3)[np.argmin(abs(n))]))
        v = np.cross(n, u)
        spokes = np.array([cos(t)*u + sin(t)*v for t in np.linspace(0, 2*pi, segments+1)])
        self.grid([centre+n*t+r*spokes for t, r in profile], region)

    def rod(self, start, end, radius, region):
        axis = np.subtract(end, start)
        length = np.linalg.norm(axis)
        self.lathe(start, axis, [(0, 0), (0, radius), (length, radius), (length, 0)], region, 8)

    def save(self, name):
        views, accessors, data = [], [], bytearray()
        nodes, meshes = [], []
        faces = np.array(self.tri)
        is_pane = np.isin(np.asarray(self.uv)[faces[:,0],0].astype(int), (SIDE, SCREEN, BACK))
        for index, part in enumerate((~is_pane, is_pane)):
            first = len(views)
            used, triangles = np.unique(faces[part].ravel(), return_inverse=True)
            for key, values in zip(("VEC3", "VEC3", "VEC2", "SCALAR"), (self.pos, self.normal, self.uv, triangles)):
                is_index = key == "SCALAR"
                v = values.astype("<u4") if is_index else np.asarray(values, "<f4")[used]
                views.append(dict(buffer=0, byteOffset=len(data), byteLength=v.nbytes))
                accessors.append(dict(bufferView=len(views)-1, componentType=5125 if is_index else 5126,
                                      count=len(v), type=key))
                if len(views)==first+1:
                    accessors[-1].update(min=v.min(0).tolist(), max=v.max(0).tolist())
                data.extend(v.tobytes())
            primitive = dict(attributes=dict(POSITION=first, NORMAL=first+1, TEXCOORD_0=first+2), indices=first+3)
            meshes.append(dict(primitives=[primitive]))
            nodes.append(dict(mesh=index, name=("Shell","Windows")[index]))
        doc = dict(asset=dict(version="2.0"), scene=0, scenes=[dict(nodes=[0,1])],
                   nodes=nodes, meshes=meshes,
                   accessors=accessors, bufferViews=views, buffers=[dict(byteLength=len(data))])
        text = json.dumps(doc).encode()
        text += b" " * (-len(text) % 4)
        header = struct.pack("<4sIII4s", b"glTF", 2, len(text)+len(data)+28, len(text), b"JSON")
        (DEST / (name+".glb")).write_bytes(header+text+struct.pack("<I4s", len(data), b"BIN\0")+data)
        print(name, len(self.pos), "vertices", len(self.tri), "triangles")


# z, shoulder half-width, shoulder height, sill height
STATIONS = (
    [(-2.125,.766,.694,.210),(-2.032,.834,.731,.183),(-1.395,.902,.814,.164),
     (-.83,.883,.857,.159),(.32,.88,.881,.16),(1.47,.904,.914,.168),
     (1.99,.877,.908,.202),(2.139,.792,.862,.228)],
    [(-2.406,.822,.887,.243),(-2.322,.89,.934,.206),(-1.56,.938,1.05,.189),
     (-.74,.923,1.084,.178),(1.52,.949,1.121,.19),(2.27,.93,1.12,.235),(2.421,.873,1.117,.257)],
    [(-3.909,.924,1.265,.357),(-3.823,.998,1.325,.313),(-3.535,1.017,1.338,.307),
     (-2.54,1.02,1.36,.33),(-2.073,.992,1.37,.382)],
)
FLANK = PchipInterpolator([0,.07,.195,.54,.77,.896,.945,.978,1],
                          [-.051,-.018,-.033,-.011,.0,-.004,-.014,-.027,-.054])


class Body:
    def __init__(self, mesh, kind):
        self.mesh, self.kind = mesh, kind
        self.stations = np.array(STATIONS[kind])
        self.profile = PchipInterpolator(self.stations[:, 0], self.stations[:, 1:])
        self.radius = RADIUS[kind]
        self.arch = self.radius + .045
        self.ends = [self.stations[0, 0], self.stations[-1, 0]]

    def width(self, z, y):
        w, h, lo = self.profile(z)
        return w + FLANK(np.clip((y-lo)/(h-lo), 0, 1))

    def lip(self, z):
        d = min(abs(z-a) for a in AXLES[self.kind])
        r = self.arch
        if d > r:
            return self.radius-.02-7.5*(d-r)
        return self.radius-.02+sqrt(r*r-d*d)

    def panels(self):
        m = self.mesh
        front, rear = self.ends
        stations = list(self.stations[:, 0])
        stations.extend(np.linspace(front, rear, 18))
        for axle in AXLES[self.kind]:
            if not front < axle < rear:
                continue
            stations.extend(axle + self.arch*np.sin(np.linspace(-pi/2, pi/2, 21)))
            stations.extend((axle-self.arch-.029, axle+self.arch+.029))
        zs = np.unique(np.round(stations, 6))
        us = np.linspace(-1, 1, 17)
        skin = []
        hood = []
        for z in zs:
            w, h, lo = self.profile(z)
            hem = max(lo, self.lip(z))
            skin.append([(self.width(z, y), y, z) for y in np.maximum(hem, lo+(h-lo)*FLANK.x)])
            hood.append([(u*(w+FLANK(1)), h+.042*(1-u**4), z) for u in us])
        for side in (-1,1):
            flank = np.array(skin)*[side,1,1]
            m.grid(flank, DOOR, (side,0,0))
            edge = flank[:,0,:]
            lip = edge - [side*.016,.004,0]
            m.grid([edge,lip], PAINT, (0,-1,0))
            m.grid([lip,edge-[side*.28,0,0]], RUBBER, (0,-1,0))
        m.grid(hood, PAINT, (0,1,0))
        # A crowned fascia continues both the hood and the side profile.
        for end, z in zip((-1,1), self.ends):
            _, h, lo = self.profile(z)
            rows = []
            for t in FLANK.x:
                y = lo+(h-lo)*t
                rows.append([(u*self.width(z,y),y+.042*(1-u**4)*t,
                              z+end*self.bow(u,t)) for u in us])
            m.grid(rows, BUMPER, (0,0,end))
            m.grid([hood[0 if end<0 else -1], rows[-1]], PAINT, (0,1,0))
        m.box((0,.474,(rear+front)*.5),(1.29,.46,rear-front-.05),RUBBER)

    @staticmethod
    def bow(u,t):
        return (1-u**4)*(.087-.038*abs(2*t-1)**3)

    def depth(self, end, x, y):
        z = self.ends[end>0]
        _, h, low = self.profile(z)
        u = min(1.06,abs(x)/self.width(z,y))
        return z+end*self.bow(u,np.clip((y-low)/(h-low+.042*(1-u**4)),0,1))

    def insert(self, end, cx, cy, w, h, region, inset=.015, rounding=.019, rake=0):
        # Recess surround and slightly convex optical face follow the host panel.
        def patch(scale, extra):
            u = np.linspace(-1,1,11)
            v = np.array([-1,-.92,-.72,0,.72,.92,1])
            rows = []
            r = min(rounding, .23*h)
            for t in v:
                half = .5*w - r + sqrt(max(0, r*r-max(0,r-h*.5*(1-abs(t)))**2))
                row = []
                for s in u:
                    x = cx+s*scale*half
                    y = cy+scale*(t*h*.5+rake*s)
                    z = self.depth(end,x,y)+end*(extra+.005*(1-t*t)*(1-s*s))
                    row.append((x,y,z))
                rows.append(row)
            return np.array(rows), np.stack(np.meshgrid(u*.5+.5,v*.5+.5),axis=-1)
        panel,uv = patch(1,inset)
        rim,_ = patch(1.048,-.004)
        self.mesh.grid(panel,region,(0,0,end),uv)
        for i in (0,-1):
            self.mesh.grid([rim[i],panel[i]],RUBBER,(0,0,end))
            self.mesh.grid([rim[:,i],panel[:,i]],RUBBER,(0,0,end))

    def canopy(self):
        k, m = self.kind, self.mesh
        # Belt, cant rail and header meet exactly on the curved quarter posts.
        lower_z, upper_z, low, high, bw, tw = (
            ((-1.14,1.66),(-.397,.765), .809,1.395,.816,.628),
            ((-1.953,2.386),(-1.172,2.17), .969,1.835,.866,.762),
            ((-3.888,-2.10),(-3.714,-2.126),1.227,2.24,.958,.901),
        )[k]
        def point(u,t,s):
            w = bw+(tw-bw)*t +.010*sin(t*pi)+.021*sin(s*pi)
            end = np.array(lower_z)*(1-t) + np.array(upper_z)*t
            z = end[0]*(1-s)+end[1]*s
            y = low+(high-low)*t+.042*t*sin(s*pi)
            y += (.079,.13,0.037)[k]*s*(1-t)
            crown = 1-u**4
            bow = (.114,.084,.051)[k]*(2*s-1) - .017
            return np.array([u*w,y+.049*crown,z+bow*crown])
        ss, us = np.linspace(0,1,15),np.linspace(-1,1,17)

        def backed(rows, outside, tag=PAINT):
            m.grid(rows,tag,outside)
            m.grid(rows,TRIM,-np.array(outside))

        def aperture(at, outside, tag, start, end):
            # Frame and opening share the same curved boundary. The glass is
            # exported separately so the depth views can see through it.
            a,b = .178, (.893 if k==2 else .916)
            arc = .073
            levels = [a,a+.012,a+.035,a+arc,.37,.56,.73,b-arc,b-.035,b-.012,b]
            ratio = .58/(upper_z[1]-upper_z[0]) if tag==SIDE else .42
            def interval(t):
                y = max(0.0,a+arc-t,t+arc-b)
                cut = ratio*(arc-sqrt(max(0, arc*arc-y*y)))
                return start+cut, end-cut
            for outer,t in ((0,a),(1,b)):
                lo,hi = interval(t)
                across = [0,*np.linspace(lo,hi,15),1]
                backed([[at(x,y) for x in across] for y in (outer,t)],outside)
            panes = np.array([[at(x,y) for x in np.linspace(*interval(y),15)] for y in levels])
            uv = np.stack(np.meshgrid(np.linspace(0,1,15),(np.array(levels)-a)/(b-a)),axis=-1)
            m.grid(panes,tag,outside,uv)
            for side in (0,1):
                backed([[at(side,t),at(interval(t)[side],t)] for t in levels],outside)
            if tag!=SIDE:
                return
            posts = (((.07,.125,.053),(.874,-.28,.014)), ((-.421,0,.063),(1.19,0,.075)),
                     ((-3.46,0,.016),))[k]
            for z0,tilt,r in posts:
                rows = []
                for t in levels:
                    u,v = at(0,t)[2], at(1,t)[2]
                    scale = [np.clip((z0+tilt*t+i*r-u)/(v-u),*interval(t)) for i in (-1,1)]
                    rows.append([at(x,t)+np.array(outside)*.004 for x in scale])
                backed(rows,outside,TRIM)

        for side in (-1,1):
            aperture(lambda x,t:point(side,t,x),(side,0,0),SIDE,
                     (.045,.025,.055)[k],(.859,.951,.91)[k])
        backed([[point(u,1,s) for u in us] for s in ss],(0,1,0))
        for i,tag in enumerate((SCREEN,BACK)):
            if i==1 and k==2:
                backed([[point(u,t,1) for u in us] for t in (0,1)],(0,0,1))
            else:
                aperture(lambda x,t:point(x*2-1,t,i),(0,0,i*2-1),tag,.042,.958)
        # Parcel shelf and shadowed dashboard under the header.
        m.grid([[point(u,.15,t) for u in us] for t in ss], TRIM, (0,1,0))
        self.interior()
        for x in (-.44,.44):
            blade = [point(u,.165+.045*u,0)-[0,0,.012] for u in np.linspace(x-.37,x+.35,4)]
            m.rod(point(x+.19,.13,0),blade[1],.007,RUBBER)
            for a,b in zip(blade,blade[1:]):
                m.rod(a,b,.009,RUBBER)
        if k == 1:
            m.rod(point(-.16,.14,1),point(.34,.195,1)+[0,0,.022],.012,RUBBER)
            m.rod(point(.06,.19,1)+[0,0,.014], point(.63,.19,1)+[0,0,.017],.010,RUBBER)
            # Body-colour extension over the rear window with an inset stop lamp.
            m.grid([[point(u,t,1)+[0,h,d] for u in us]
                    for t,h,d in [(1,.001,-.007),(1,-.017,.134),(1,-.051,.143),(.927,0,0)]],PAINT,(0,0,1))
            m.box(point(0,1,1)+[0,-.038,.141],(.43,.021,.009),MARK)
        for side in (-1,1):
            z = (-.713,-1.51,-3.76)[k]
            x,y = side*(bw+.155),low+(.183,.219,.442)[k]
            m.rod((side*(bw-.06),low+.124,z), (x,y,z),.033,RUBBER)
            shape = [1,.59,1] if k!=2 else [.70,1.36,.83]
            a = len(m.pos)
            m.lathe((0,0,0),(0,0,1),[(-.102,0),(-.089,.054),(-.056,.095),(.036,.112),(.066,.105)],PAINT if k!=2 else RUBBER,16)
            m.lathe((0,0,0),(0,0,1),[(.066,.105),(.071,.096),(.063,.089)],RUBBER,16)
            m.lathe((0,0,0),(0,0,1),[(.063,.089),(.068,0)],MIRROR,16)
            m.pos[a:] = np.array(m.pos[a:])*shape + [x,y,z]
            m.normal[a:] = unit(np.array(m.normal[a:])/shape)
            for z in ((-.085,.934),(-.547,-.267),(-2.355,))[k]:
                y = self.profile(z)[1]-.083
                x = self.width(z,y)*side
                m.box((x,y,z),(.021,.046,.182),RUBBER)
                m.rod((x+.017*side,y+.011,z-.078),(x+.017*side,y+.011,z+.078),.013,METAL)
            if k==1:
                m.box((side*.943,.932,1.66),(.024,.032,1.052),RUBBER)
                m.box((side*.957,.943,1.66),(.006,.011,1.037),METAL)

    def interior(self):
        m,k = self.mesh,self.kind
        y = (1.197,1.544,1.919)[k]
        seat_rows = ((.13,1.01),(-.58,.54,1.60),(-2.556,))[k]

        def oval(centre,radii,region,power=1):
            # Superellipsoids give the seat bolsters a flat centre and rolled edge.
            unit_ring = np.array([[(cos(a)*cos(t),sin(t),-sin(a)*cos(t))
                                   for a in np.linspace(0,2*pi,13)]
                                  for t in np.linspace(-pi/2,pi/2,9)])
            shape = np.sign(unit_ring)*abs(unit_ring)**power
            m.grid(shape*radii+centre, region)

        for i,z in enumerate(seat_rows):
            top = y-(.085 if i and k==0 else .012)
            for x in (-.385,.385):
                oval((x,top-.277,z),(.211,.195,.061),FABRIC,.48)
                oval((x,top-.011,z+.017),(.125,.077,.061),TRIM,.50)
        # A seated driver on the right. The darkening inside the cabin is
        # independent of the engine that runs the exterior shadow cascades.
        head = np.array([.385,y,seat_rows[0]-.175])
        oval(head+[0,-.277,-.008],(.20,.147,.113),FABRIC)
        oval(head+[0,-.108,.012],(.052,.08,.049),SKIN)
        oval(head,(.092,.119,.094),SKIN)
        oval(head+[0,.049,.018],(.099,.083,.094),TRIM)
        oval(head+[0,-.001,-.086],(.015,.024,.022),SKIN)
        boss = head+[0,-.285,-.453]
        axis = (0,.72 if k==2 else .36,1)
        ring = [(.015*sin(t),.171+.015*cos(t)) for t in np.linspace(0,2*pi,7)]
        m.lathe(boss,axis,ring,TRIM)
        oval(boss,(.082,.038,.039),TRIM)
        for side in (-1,1):
            fist = boss+[side*.146,.077,-.028]
            elbow = head+[side*.214,-.352,-.206]
            m.rod(head+[side*.138,-.235,-.052],elbow,.057,FABRIC)
            m.rod(elbow,fist,.043,FABRIC)
            m.rod(boss,fist,.018,TRIM)
            oval(fist,(.045,.053,.039),SKIN)
            oval(head+[side*.038,.010,-.084],(.013,.004,.003),TRIM)

    def deflector(self):
        # A hollow fairing takes the slipstream over the taller cargo box.
        m = self.mesh
        bands = []
        for z,w,h in [(-3.54,.742,2.265),(-3.44,.798,2.348),(-3.16,.866,2.55),
                      (-2.78,.91,2.749),(-2.41,.938,2.864),(-2.228,.94,2.912)]:
            bands.append([(w*t, h+.056*(1-t**4),z) for t in np.linspace(-1,1,15)])
        m.grid(bands,PAINT,(0,1,0))
        for side in (-1,1):
            rows = []
            for band in bands:
                x,y,z = band[0 if side<0 else -1]
                rows.append([(x,y,z),(x+side*.035,max(2.244,y-.038),z),
                             (x+side*.044,2.228,z)])
            m.grid(rows,PAINT,(side,0,0))
            m.rod((side*.91,2.025,-3.666),(side*1.123,1.80,-3.78),.016,RUBBER)
            m.box((side*1.013,.436,-3.465),(.037,.097,.372),RUBBER)
            m.box((side*1.018,.398,-3.465),(.049,.013,.360),METAL)

    def faces(self):
        k, m = self.kind, self.mesh
        for side in (-1,1):
            x,y,w,h = ((.547,.586,.408,.135),(.588,.752,.426,.177),(.73,.745,.322,.189))[k]
            self.insert(-1,x*side,y,w,h,HEAD,rake=.014*side)
            if k!=2:
                x,y,w,h = ((.509,.721,.531,.158),(.743,.866,.201,.438))[k]
                self.insert(1,x*side,y,w,h,STOP,rake=.008*side)
                self.insert(1,.615*side,.355,.165,.026,MARK)
        self.insert(-1,0,(.563,.722,.979)[k],(.623,.696,1.27)[k],(.127,.229,.332)[k],VENT)
        self.insert(-1,0,(.308,.389,.528)[k],(1.18,1.32,1.5)[k],(.110,.151,.112)[k],VENT)
        self.insert(-1,0,(.563,.722,.979)[k],(.078,.091,.131)[k],(.047,.052,.078)[k],BADGE,.038)
        if k==2:
            self.deflector()
            return  # freight registration is on the bolt-on bumper
        for end in (-1,1):
            height = ((.372,.550),(.458,.792))[k][end>0]
            if end>0:
                self.insert(end,0,height,.430 if k==0 else .609,.215,RUBBER,.009)
                self.insert(end,0,height+.112,.443 if k==0 else .637,.027,METAL,.018)
            self.insert(end,0,height,.335,.1675,PLATE,.026,rounding=.006)
        self.insert(1,0,.766 if k==0 else 1.003,.077,.045,BADGE)
        for x in ((-.551,-.471) if k==0 else (.58,)):
            p = (x,.212,self.ends[1])
            m.lathe(p,(0,0,1),[(-.13,.035),(.086,.035),(.086,.029),(.063,.029)],METAL,14)
            m.lathe(p,(0,0,1),[(.064,.029),(.064,0)],RUBBER,14)


def truck_tyre(mesh, centre, side, half_width):
    # Inflated section on a loaded axle. Four longitudinal grooves separate
    # the tread ribs. Rubber displaced at the footprint widens the shoulders.
    hub_height = RADIUS[2]
    profile = [(-.93,.260),(-.98,.291),(-1,.319),(-.98,.346),(-.91,.373),(-.79,.389)]
    for x in (-.48,-.17,.17,.48):
        profile.extend([(x-.043,.394),(x-.025,.385),(x+.025,.385),(x+.043,.394)])
    profile.extend([(.79,.389),(.91,.373),(.98,.346),(1,.319),(.98,.291),(.93,.260)])
    angle = np.linspace(0,side*2*pi,81)
    patch = []
    for x, radius in profile:
        y = radius*np.cos(angle)
        load = np.clip((-y-.286)/(.394-.286),0,1)**2
        bulge = np.sign(x)*.013*abs(x)**2*load
        patch.append(centre+np.column_stack((side*(half_width*x+bulge),
                                              np.maximum(-hub_height,y), radius*np.sin(angle))))
    mesh.grid(patch,TYRE)


def truck_wheel(mesh, centre, side, rear):
    axis = (side,0,0)
    truck_tyre(mesh,centre,side,.135)
    if rear:
        truck_tyre(mesh,centre-np.array(axis)*.277,side,.132)
    # Reversed disc on the dual fitment: the mounting face sits inside the
    # barrel. The front steer wheel presents its crown to the outside.
    face = -.025 if rear else .112
    mesh.lathe(centre,axis,[(.124,.263),(.136,.259),(.139,.252),(.137,.247),
                           (.125,.240),(.112,.238),(face-.024,.233)],WHEEL,72)
    mesh.lathe(centre,axis,[(face-.024,.233),(face-.021,.224),(face-.013,.214),
                           (face+.002,.183),(face+.005,.162),(face+.005,.105),
                           (face+.002,.089),(face,.073)],PRESSED_STEEL,72)
    # Bearing dust cap on the steer axle, bolted projecting axle flange
    # on the rear duals. Rolled edges receive light at glancing angles.
    hub = ([(.0,.102),(.009,.103),(.014,.096),(.019,.084),(.068,.072),
            (.070,.081),(.080,.081),(.083,.075),(.083,.048),(.088,.046),
            (.089,.032),(.088,0)] if rear else
           [(.0,.091),(.008,.093),(.011,.086),(.012,.068),(.019,.065),
            (.036,.063),(.042,.059),(.042,.055),(.040,.054),(.044,.051),
            (.046,.031),(.047,.028),(.049,.026),(.049,.021),(.045,.019),(.045,0)])
    mesh.lathe(centre,axis,[(face+x,r) for x,r in hub],AXLE_HUB,64)


def wheels(mesh,k):
    w,r = (.117,.123,.139)[k],RADIUS[k]
    for z in AXLES[k]:
        for side in (-1,1):
            p = np.array([side*HALF_TRACK[k],r-.020,z])
            axis = (side,0,0)
            if k==2:
                truck_wheel(mesh,p,side,z>0)
            else:
                mesh.lathe(p,axis,[(x*w,y*r) for x,y in
                     [(-.84,.64),(-1,.89),(-.73,1),(.77,1),(.966,.953),(1,.81),(.91,.685)]],TYRE,32)
                mesh.lathe(p,axis,[(x*w,y*r) for x,y in
                     [(.91,.685),(.983,.663),(.96,.631),(.72,.61),(.82,.54),
                      (.646,.24),(.77,.176),(.806,0)]],WHEEL,32)
            if k==2 and z>0:
                # Rolled fender over the driven and tag axles.
                arc = np.linspace(-pi*.52,pi*.52,20)
                mesh.grid([[p+[side*x,rr*cos(t),rr*sin(t)] for t in arc]
                           for x,rr in [(-.18,r+.051),(.152,r+.051),(.166,r+.036),(.166,r+.02)]],
                           RUBBER,(side,1,0))


def main():
    for k,name in enumerate(NAMES):
        mesh = Mesh()
        body = Body(mesh,k)
        body.panels()
        body.canopy()
        body.faces()
        wheels(mesh,k)
        mesh.save(name)


if __name__ == "__main__":
    main()
