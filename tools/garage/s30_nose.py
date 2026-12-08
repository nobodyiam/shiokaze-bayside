"""Pressed front apron, charge-air cooler and round dipped lamp for the modified S30."""
from bisect import bisect_right
from math import cos, pi, sin, sqrt
import numpy as np
from mathutils import Vector
from geometry import angles, box, curve, material, mesh, seq, surface, tube, turned


def ease(t):
    t = min(1.0, max(0.0, t))
    return t * t * (3 - 2 * t)


def crown(x, y):
    t = min(1.0, max(0.0, (y - 0.43) / 1.53))
    half = 0.22 - 0.124 * t
    section = max(0.0, 1 - (x / half) ** 2)
    return 0.031 * section**2 * ease(t / 0.09) * (1 - ease((t - 0.70) / 0.30))


def upper_section(points, width, y, sweep):
    # Carry enough curvature across the crown for a specular reflection to
    # run over the pressing. The bulge is part of the bonnet skin.
    top = points[:8]
    detailed = []
    for i, count in enumerate((10, 7, 5, 3, 2, 2, 1)):
        a, b = top[i:i + 2]
        for j in range(count):
            t = j / count
            x = a[0] + (b[0] - a[0]) * t
            h = curve(top, x)[0]
            z = a[1] + t * (b[1] - a[1])
            z += ease((y - 0.40) / 0.15) * (h - z) + crown(x, y)
            # Give the fender crest a continuous rise into the lamp brow.
            longitudinal = ease((y - 1.19)/0.38) * (1 - ease((y - 1.59)/0.34))
            shoulder = max(0.0, 1 - ((x/width - 0.82)/0.21)**2)
            z += 0.040 * longitudinal * shoulder**2
            detailed.append((x, y + sweep * (x / width)**2, z))
    # The outer return of the headlamp cuts across the vertical sidewall.
    # Sample its arc as densely as the crown to keep the rolled lip round.
    for i, count in ((7, 6), (8, 8)):
        a, b = points[i:i + 2]
        for j in range(count):
            t = j / count
            x, z = (a[k] + t * (b[k] - a[k]) for k in (0, 1))
            detailed.append((x, y + sweep * (x / width)**2, z))
    return detailed + [(x, y + sweep * (x / width)**2, z) for x, z in points[9:]]


def pressed_shell(rows, paint, seal):
    """Press each inclined headlamp well into the front wing itself."""
    width = len(rows[0])
    mid = width // 2
    end = len(rows) - 1
    back = min(range(end), key=lambda j: abs(rows[j][mid][1] - 1.555))
    inner, outer = 15, 44
    verts = [Vector(p) for row in rows for p in row]
    faces = []
    gasket_faces = []

    for j in range(end):
        for i in range(width - 1):
            if j >= back and inner <= abs(i + 0.5 - mid) <= outer:
                continue
            a = j * width + i
            faces.append((a, a + 1, a + 1 + width, a + width))

    for side in (-1, 1):
        centre = Vector((side * 0.626, 1.825, 0.636))
        axis = Vector((side * 0.045, cos(0.25), sin(0.25))).normalized()
        u = (Vector((1, 0, 0)) - axis * axis.x).normalized()
        v = u.cross(axis)
        edges = [
            [(back, i) for i in range(inner, outer + 1)],
            [(j, outer) for j in range(back, end + 1)],
            [(end, i) for i in range(outer, inner - 1, -1)],
            [(j, inner) for j in range(end, back - 1, -1)],
        ]
        rim, columns, azimuths = [], [], []
        for edge_no, edge in enumerate(edges):
            stations = [(j, mid + side * i) for j, i in edge]
            lengths = [0.0]
            for (j, i), (jj, ii) in zip(stations, stations[1:]):
                lengths.append(lengths[-1] + (verts[jj * width + ii] - verts[j * width + i]).length)
            for (j, i), dist in zip(stations[:-1], lengths):
                theta = pi * (0.75 - 0.5 * (edge_no + dist / lengths[-1]))
                azimuths.append(-theta)
                radial = u * (side * cos(theta)) + v * sin(theta)
                reach = 0.073 - 0.068 * sin(theta)
                lip = centre + 0.153 * radial + reach * axis
                start = verts[j * width + i]
                delta = lip - start
                across = verts[j * width + i + 1] - verts[j * width + i - 1]
                along = verts[min(end, j + 1) * width + i] - verts[(j - 1) * width + i]
                normal = across.cross(along).normalized()
                start_tangent = delta - normal * delta.dot(normal)
                end_tangent = delta - radial * delta.dot(radial)
                rim.append(j * width + i)
                points = []
                for k in range(1, 13):
                    t = k / 12
                    h = t * t * (3 - 2 * t)
                    points.append(start.lerp(lip, h) + t * (1-t)**2 * start_tangent
                                  - t*t * (1-t) * end_tangent)
                for radius, depth in ((0.151, reach + 0.0025), (0.148, reach + 0.0015),
                                      (0.146, reach - 0.001), (0.143, 0.004)):
                    points.append(centre + radius * radial + depth * axis)
                columns.append(points)
        # Fair the shoulder circumferentially. The outside perimeter follows
        # the rectangular body grid, while the inside edge is a circular die.
        # Blur only the displacement from that die, retaining both boundaries.
        azimuths = np.asarray(azimuths)
        die = np.asarray([c[11] for c in columns])
        for k, band in enumerate(zip(*columns)):
            if k < 11:
                t = (k + 1) / 12
                radius = 0.62 * sin(pi * t)**0.8
                delta = np.asarray(band) - die
                smooth = np.zeros_like(delta)
                for j in range(-8, 9):
                    weight = (9 - abs(j)) / 81
                    for dim in range(3):
                        smooth[:, dim] += weight * np.interp(
                            azimuths + j * radius / 8, azimuths, delta[:, dim], period=2*pi)
                band = die + smooth
            ring = list(range(len(verts), len(verts) + len(band)))
            verts.extend(band)
            for i, a in enumerate(rim):
                n = (i + 1) % len(rim)
                face = (a, rim[n], ring[n], ring[i])
                if k >= 15:
                    gasket_faces.append(len(faces))
                faces.append(face if side > 0 else face[::-1])
            rim = ring

    shell = mesh("Continuous pressed body shell", verts, faces, paint)
    shell.data.materials.append(seal)
    for i in gasket_faces:
        shell.data.polygons[i].material_index = 1
    return shell


def apron(top, base, paint, shadow):
    # Cut both mouths into the pressed front panel. The returns go back
    # to the core so an oblique view sees the sidewalls of the duct.
    top_x = [p[0] for p in top]
    upper, lower = 0.549, 0.460
    xs = sorted(set(top_x + seq(-upper, upper, 95) + seq(-lower, lower, 79)
                    + [s * (r - d) for r in (upper, lower) for s in (-1, 1) for d in (0, 0.002, 0.006, 0.014)]))
    bands = [[], [], []]
    rims = [([], []), ([], [])]
    for x in xs:
        k = min(len(top)-2, max(0, bisect_right(top_x, x)-1))
        t = (x - top_x[k])/(top_x[k+1]-top_x[k])
        front = top[k][1]*(1-t) + top[k+1][1]*t
        roof = top[k][2]*(1-t) + top[k+1][2]*t
        sill = base[k][2]*(1-t) + base[k+1][2]*t
        cuts = []
        for i, (radius, bottom, ceiling) in enumerate(((lower, 0.204, 0.326), (upper, 0.355, 0.510))):
            ceiling = min(roof-0.007, ceiling-0.011*(x/radius)**4)
            bottom = min(bottom, ceiling-0.012)
            tip = max(0.0, min(1.0, (radius-abs(x))/0.019))
            half = 0.5*(ceiling-bottom)*sqrt(tip*(2-tip))
            mid = 0.5*(bottom+ceiling)
            lo, hi = mid-half, mid+half
            cuts.extend((lo, hi))
            if abs(x)<=radius:
                rims[i][0].append((x,front,hi))
                rims[i][1].append((x,front,lo))
        # Outside the apertures, preserve the unbroken panel up to the wing.
        z = [sill] + [max(sill,min(roof,c)) for c in cuts] + [roof]
        for i, band in enumerate(bands):
            band.append([(x,front,z[2*i]),(x,front,z[2*i+1])])
    for band in bands:
        surface("Front apron pressing", band, paint)
    for i, (upper_edge, lower_edge) in enumerate(rims):
        rim = upper_edge + lower_edge[-2:0:-1]
        centre = 0.265 if i==0 else 0.428
        rows = [[(x*sx, y-depth, centre+(z-centre)*sz) for x,y,z in rim]
                for sx,sz,depth in [(1,1,0),(0.998,0.976,0.002),(0.995,0.951,0.007),(0.993,0.943,0.015)]]
        surface("Folded intake lip", rows, paint, wrap=True)
        end = [(x*0.97,1.900 if i==0 else 1.881,centre+(z-centre)*1.02) for x,y,z in rows[-1]]
        surface("Intake duct interior",[rows[-1],end],shadow,wrap=True)


def cooling_pack(nose_y, alloy, iron, seal, bright):
    # Louvres have a rolled leading edge and a black underside. Different
    # depths retain a view of the radiator at race speed and from either side.
    black = material("S30 graphite grille", (0.024,0.028,0.032),0.50,0.38)
    core = material("S30 radiator matrix",(0.050,0.058,0.064),0.54,0.55)
    charge = material("S30 intercooler matrix",(0.30,0.33,0.34),0.73,0.44)
    for z, half in ((0.379,0.523),(0.405,0.512),(0.431,0.499),(0.457,0.478),(0.483,0.443)):
        sections = []
        for x in seq(-half,half,41):
            y = nose_y(x)-0.025
            sections.append([(x,y+dy,z+dz) for dy,dz in [
                (-0.023,0.007),(0,0.0028),(0.0014,0.0007),
                (0.0009,-0.0007),(-0.002,-0.0019),(-0.024,0.0035)]])
        surface("Rolled grille blade",sections,black,reverse=True,wrap=True)
    for x in (-0.40,-0.206,0,0.206,0.40):
        box("Radiator grille bracket",(x,nose_y(x)-0.062,0.429),(0.006,0.010,0.142),seal,0.001)
    for name,y,z,half,height,mat in (("Radiator",1.887,0.428,0.54,0.100,core),
                                     ("Intercooler",1.954,0.265,0.322,0.064,charge)):
        # Planar fin field bordered by actual extruded end tanks and a top header.
        mesh(name+" face",[(-half,y,z-height),(half,y,z-height),(half,y,z+height),(-half,y,z+height)],
             [(3,2,1,0)],mat,False)
        for side in (-1,1):
            box(name+" crimped tank",(side*(half+0.019),y-0.028,z),(0.038,0.065,2*height+0.007),iron,0.011)
            box(name+" tank seam",(side*(half+0.002),y+0.001,z),(0.005,0.007,2*height),alloy,0.002)
        for edge in (-1,1):
            box(name+" header",(0,y-0.021,z+edge*height),(2*half,0.052,0.005),alloy,0.0018)
    for s in (-1,1):
        tube("Charge air elbow",[(s*x,y,0.264) for x,y in
             [(0.351,1.919),(0.377,1.919),(0.400,1.911),(0.421,1.891),(0.436,1.851)]],iron,0.026,count=20)
        turned("Charge air coupling",(s*0.367,1.919,0.264),(s,0,0),
               [(-0.012,0.027),(-0.010,0.030),(0.012,0.030),(0.013,0.027)],seal,32)
        for x in (0.360,0.375):
            turned("Coupling hose clamp",(s*x,1.919,0.264),(s,0,0),
                   [(-0.002,0.030),(0.002,0.0305)],bright,32)
        x = s*0.592
        block = box("Moulded rubber bumper guard",(x,nose_y(x)+0.026,0.351),(0.108,0.067,0.076),seal,0.015)
        block.rotation_euler.z = -s*0.34


def sealed_beam(center, axis, across, up, r, seal, reflector, lens, optic, bright):
    # A parabola of focal length 52 mm puts the filament inside the housing.
    focus = 0.052
    back = -0.065
    import bpy
    silver = bpy.data.materials.get("S30 silvered lamp bowl")
    if silver is None:
        silver = reflector.copy()
        silver.name = "S30 silvered lamp bowl"
    radii = seq(0.012,0.965*r,33)
    turned("Silvered low beam bowl",center,axis,[(back+v*v/(4*focus),v) for v in reversed(radii)],silver,96)
    turned("Bulb socket",center,axis,[(back-0.003,0.018),(back+0.001,0.018),(back+0.003,0.012)],seal,48)
    c = center + axis*(back+focus)
    turned("Quartz envelope",c,axis,[(-0.026,0.006),(-0.024,0.008),(0.004,0.008),(0.010,0.005),(0.012,0.001)],optic,32)
    coil = [c + axis*(0.0025*(t/pi/7-1)) + 0.00125*(across*cos(t)+up*sin(t)) for t in seq(0,14*pi,85)]
    tube("Tungsten coil",coil,lens,0.00030,count=6)
    # Opaque glare cap and its lower support block direct sight of the coil.
    turned("Dipped bulb shield",c,axis,[(0.008,0.010),(0.014,0.012),(0.020,0.009),(0.023,0.0004)],seal,40)
    tube("Bulb shield arm",[center+up*(-0.066)+axis*(-0.044),c+up*(-0.013)+axis*0.012,c+axis*0.014],
         reflector,0.0018,count=8)
    profile = [(0.048-0.032*(v/r)**2,v) for v in seq(r*0.97,0.0001,25)]
    turned("Pressed lamp glass",center,axis,profile,optic,96)
    turned("Lens bedding",center,axis,[(0.014,r*0.984),(0.020,r*0.977),(0.020,r*0.951)],seal,96)
    for a in (pi/2,pi*7/6,pi*11/6):
        pin = center + r*1.038*(across*cos(a)+up*sin(a)) + axis*0.012
        turned("Lamp retainer screw",pin,axis,[(-0.001,0.003),(0.001,0.0034),(0.0016,0.0025),(0.0016,0.0001)],bright,16)
