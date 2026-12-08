"""Build editable Blender files and the three game meshes. Run with blender -b -P."""

import sys
from math import cos, exp, pi, sin, sqrt
from pathlib import Path

import bpy
from mathutils import Vector

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(HERE))
from geometry import (
    angles,
    box,
    curve,
    ellipsoid,
    material,
    mesh,
    seq,
    surface,
    tube,
    turned,
)
from profiles import CARS, B, R, Z, MR, HATCH
import s30_nose


def palette(car):
    global \
        paint, \
        seal, \
        rubber, \
        void, \
        glass, \
        bright, \
        alloy, \
        iron, \
        cloth, \
        red, \
        garnet, \
        amber, \
        lens, \
        reflector, \
        plate, \
        gold, \
        optic
    paint = material(car.title + " enamel", car.color, 0.38 if car is not R else 0.19, 0.23, 0.69)
    seal = material("Window seals and satin mouldings", (0.016, 0.019, 0.023), 0.12, 0.38)
    rubber = material("Tyre compound", (0.015, 0.016, 0.018), 0.015, 0.64)
    void = material("Intake cavities", (0.005, 0.007, 0.009), 0.06, 0.97 if car is Z else 0.58)
    glass = material("Smoked laminated glass", (0.045, 0.081, 0.107), 0.24, 0.135, 0.67)
    bsdf = glass.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Alpha"].default_value = 0.68
    glass.diffuse_color = (*glass.diffuse_color[:3], 0.68)
    bright = material("Polished aluminium", (0.54, 0.59, 0.64), 0.83, 0.21)
    alloy = material("Cast magnesium", (0.17, 0.19, 0.21), 0.72, 0.28)
    iron = material("Brake iron", (0.29, 0.32, 0.34), 0.76, 0.37)
    gold = material("Forged champagne alloy", (0.39, 0.255, 0.115), 0.72, 0.31)
    cloth = material("Anthracite cabin", (0.030, 0.034, 0.039), 0.01, 0.77)
    red = material("BrakeLens", (0.36, 0.004, 0.009), 0.20, 0.23, 0.52, 0.42)
    garnet = material("Ruby reflector", (0.26, 0.005, 0.009), 0.22, 0.24, 0.6, 0.26)
    amber = material("Amber fluted lens", (0.80, 0.213, 0.019), 0.16, 0.27, 0.3, 0.43)
    lens = material("Quartz low beam", (0.60, 0.62, 0.56), 0.38, 0.19, 0.48, 0.33)
    reflector = material("Silver optical reflector", (0.29, 0.34, 0.35), 0.73, 0.20, 0.37)
    optic = material("Clear prismatic headlamp cover", (0.53, 0.62, 0.65), 0.17, 0.13, 0.64)
    optic.node_tree.nodes["Principled BSDF"].inputs["Alpha"].default_value = 0.32
    optic.diffuse_color = (*optic.diffuse_color[:3], 0.32)
    plate = material("Enamel number plate", (0.74, 0.765, 0.713), 0.11, 0.39)


def body_end(car, front, x):
    row = car.shell[-1] if front else car.shell[0]
    s = 1 if front else -1
    return row[0] - s * car.endsweep[int(front)] * (abs(x) / row[1]) ** 2


def arch_height(car, y):
    dist = min(abs(y - a) for a in car.axles)
    if dist >= car.arch:
        return 0
    return car.wheel + car.arch * sqrt(1 - (dist / car.arch) ** 2)


def shell(car):
    lo, hi = car.shell[0][0], car.shell[-1][0]
    stations = set(seq(lo, hi, 115) + [row[0] for row in car.shell])
    if car is Z:
        stations.update(seq(1.38, hi, 61))
    for axle in car.axles:
        for a in seq(0, pi, 59):
            stations.add(axle + car.arch * cos(a))
        stations.update([axle - car.arch - 0.003, axle + car.arch + 0.003])
    rows = []
    for y in sorted(stations):
        w, m, h, b = curve(car.shell, y)
        bottom = max(b, arch_height(car, y))
        side_top = max(h - 0.065, bottom + 0.029)
        points = [
            (0, m),
            (0.33 * w, m - 0.004),
            (0.60 * w, 0.62 * m + 0.38 * h - 0.010),
            (0.78 * w, 0.18 * m + 0.82 * h + 0.004),
            (0.87 * w, h + 0.003),
            (0.94 * w, h - 0.011),
            (0.983 * w, 0.60 * h + 0.40 * side_top),
            (w, side_top),
            (0.999 * w, side_top * 0.76 + bottom * 0.24),
            (0.992 * w, side_top * 0.34 + bottom * 0.66),
            (0.968 * w, bottom + 0.014),
            (0.949 * w, bottom),
        ]
        if car is Z and -1.78 < y < -0.5:
            # Drop the luggage well below the belt line, keeping the outer wings intact.
            blend = min(1.0, (y + 1.78) / 0.14, (-0.5 - y) / 0.15)
            for i in range(5):
                x, z = points[i]
                points[i] = (x, z - blend * 0.137 * max(0.0, min(1.0, (0.72 - x) / 0.18)))
        if car is Z and -0.88 < y < 0.41:
            # Front bulkhead, footwells and the step up to the rear luggage deck.
            # Leave both sill tops and the external door skins on their original stations.
            depth = min(1.0, (y + 0.88) / 0.26, (0.41 - y) / 0.18)
            for i in range(5):
                x, z = points[i]
                factor = depth * max(0.0, min(1.0, (0.70-x)/0.105))
                points[i] = (x, z + (0.335-z)*factor)
        if car is not Z:
            # Stamp two footwells below the door openings. Keep the nose,
            # outer sill and rear parcel shelf on their original sections.
            dash = car.cabin[-1][0]
            depth = max(0, min(1, (y+0.93)/0.31, (dash-0.09-y)/0.25))
            cabin_width = curve(car.cabin, y)[0]
            floor = 0.245 if car is MR else 0.313
            for i in range(5):
                x, z = points[i]
                inset = max(0, min(1, (cabin_width-0.024-x)/0.118))
                points[i] = (x, z+(floor-z)*inset*depth)
        if car is B and y > 0.6:
            # Front luggage lid lies in a valley between the upright headlamp wings.
            points[2] = (0.60 * w, m + (h - m) * 0.07)
            points[3] = (0.78 * w, m + (h - m) * 0.79)
        if car is Z and y > 1.82:
            # Below the open sugar scoops the apron runs under, rather than
            # through, the headlight reflector.
            t = min(1, (y - 1.82) / 0.24)
            t = t * t * (3 - 2 * t)
            cut = []
            for x, z in points:
                f = max(0, min(1, (x - 0.44) / 0.11, (0.814 - x) / 0.085))
                vertical = min(1, max(0, (z - 0.295) / 0.24))
                cut.append((x, z - 0.187 * t * f * vertical))
            points = cut

        end_offset = (
            car.endsweep[0] * max(0, 1 - (y - lo) / 0.44) ** 2
            - car.endsweep[1] * max(0, 1 - (hi - y) / 0.44) ** 2
        )
        half = [(x, y + end_offset * (x / w) ** 2, z) for x, z in points]
        if car is Z:
            half = s30_nose.upper_section(points, w, y, end_offset)
        rows.append([(-x, q, z) for x, q, z in half[:0:-1]] + half)
    body = (s30_nose.pressed_shell(rows, paint, seal) if car is Z
            else surface("Continuous pressed body shell", rows, paint))
    # Inside the glass, the top of the shell is the cabin floor and rear parcel shelf.
    body.data.materials.append(cloth)
    for face in body.data.polygons:
        x, y, _ = face.center
        if car.cabin[0][0] + 0.022 < y < car.cabin[-1][0] - 0.022:
            cabin_width = curve(car.cabin, y)[0]
            if abs(x) < cabin_width - 0.028:
                face.material_index = len(body.data.materials) - 1
    for front, row in ((False, rows[0]), (True, rows[-1])):
        # Vertical face follows the plan-view sweep, including its lower edge.
        half = row[len(row) // 2 :]
        half = half[:1 + max(range(len(half)), key=lambda i: half[i][0])]
        w = car.shell[-1 if front else 0][1]
        sill = car.shell[-1 if front else 0][-1]
        top = [(-x, y, z) for x, y, z in half[:0:-1]] + half
        base = [(x, y, sill + 0.014 * (abs(x) / w) ** 2) for x, y, z in top]
        if car is Z and front:
            s30_nose.apron(top, base, paint, void)
        else:
            surface("Bumper panel", [top, base], paint, reverse=not front)
        inward = -1 if front else 1
        inner = [(x * 0.86, y + inward * 0.39, 0.184) for x, y, z in base]
        surface("Bumper underside", [base, inner], seal)
    box("Chassis pan", (0, 0, 0.195), (1.26, hi - lo - 0.82, 0.105), void, 0.036)
    for side in (-1, 1):
        for axle in car.axles:
            opening = (
                [(axle - car.arch, 0.18)]
                + [(axle - car.arch * cos(a), car.wheel + car.arch * sin(a)) for a in seq(0, pi, 61)]
                + [(axle + car.arch, 0.18)]
            )
            strip = []
            for y, z in opening:
                w = curve(car.shell, y)[0]
                strip.append([(side * w * 0.956, y, z), (side * (w - 0.18), y, z + 0.004)])
            surface("Inner arch liner", strip, void, reverse=side < 0)
            # S30 wears bolt-on ZG overfenders; the 964 and Skyline have rolled lips.
            rows = []
            for i, (y, z) in enumerate(opening):
                d = Vector((y - axle, max(0, z - car.wheel))).normalized()
                w = curve(car.shell, y)[0]
                lip = 0.051 if car is Z else 0.025
                rows.append(
                    [
                        (side * (w * 0.959), y, z),
                        (side * (w + 0.009), y + 0.007 * d.x, z + 0.007 * d.y),
                        (
                            side * (w + (0.022 if car is Z else 0.004)),
                            y + lip * 0.45 * d.x,
                            z + lip * 0.45 * d.y,
                        ),
                        (side * w * 0.996, y + lip * d.x, z + lip * d.y),
                    ]
                )
                if car is Z and i in (4, 13, 23, 34, 44, 55):
                    ellipsoid(
                        "Overfender fastener",
                        (side * (w + 0.019), y + 0.031 * d.x, z + 0.031 * d.y),
                        (0.005, 0.008, 0.008),
                        iron,
                    )
            surface("Overfender" if car is Z else "Rolled arch", rows, paint, reverse=side < 0)
        y0, y1 = car.axles[0] + car.arch, car.axles[1] - car.arch
        sill_rows = []
        for y in seq(y0, y1, 37):
            w, _, _, b = curve(car.shell, y)
            sill_rows.append(
                [
                    (side * (w - 0.016), y, b + 0.098),
                    (side * (w + 0.002), y, b + 0.061),
                    (side * (w + 0.004), y, b + 0.024),
                    (side * (w - 0.020), y, b - 0.005),
                ]
            )
        surface("Pressed sill", sill_rows, paint if car is not B else seal, reverse=side < 0)


def s30_hatch(crown, lo, back):
    # A separate stamped surround, with the stainless reveal pressed
    # into a continuous rubber gasket. Sample the corners by arc length.
    a, b = lo + 0.19, back - 0.042
    r = 0.068
    turns = [r * (1 - cos(t)) for t in seq(0, pi / 2, 11)]
    ys = [a+t for t in turns[:-1]] + seq(a+r, b-r, 21) + [b-t for t in reversed(turns[:-1])]

    def width(y):
        dy = max(0, a+r-y, y-b+r)
        inset = r-sqrt(max(0, r*r-dy*dy))
        return 0.881-inset/curve(Z.cabin,y)[1]

    for l, h in ((lo, a), (b, back-0.010)):
        surface("Hatch pressing", [[crown(y,u) for u in seq(-1,1,35)] for y in seq(l,h,8)],paint)
    for side in (-1,1):
        rows = [[crown(y,side*u) for u in seq(width(y),1,7)] for y in ys]
        surface("Hatch pressing", rows, paint, reverse=side<0)
    rows = []
    for y in ys:
        row = []
        for u in seq(-1,1,29):
            p = Vector(crown(y,u*width(y)))
            p.z += 0.014*(1-u*u)*sin(pi*(y-a)/(b-a))
            row.append(p)
        rows.append(row)
    surface("S30 backlight",rows,glass)
    edge = rows[0] + [row[-1] for row in rows[1:-1]] + rows[-1][::-1] + [row[0] for row in rows[-2:0:-1]]
    tube("Hatch glass seal",edge,seal,0.013,closed=True)
    outward = Vector((0,-0.0047,0.0106))
    tube("Hatch reveal",[p+outward for p in edge],bright,0.0042,closed=True)
    for side in (-1,1):
        tube("Hatch shut line",[crown(y,side*0.967) for y in seq(lo,back+0.05,46)],seal,0.0031)
    tube("Hinge seam",[crown(back+0.05,u) for u in seq(-0.967,0.967,34)],seal,0.0031)


def cabin(car):
    lo, hi = car.cabin[0][0], car.cabin[-1][0]
    back, front = car.roof

    def crown(y, u):
        _, wt, _, t = curve(car.cabin, y)
        return (wt * u, y + 0.046 * (1 - u * u) * max(-1, min(1, (y + 0.38) * 2)), t - 0.035 * u * u)

    def sidepoint(y, h, side, offset=0):
        wb, wt, b, t = curve(car.cabin, y)
        return (
            side * (wb * (1 - h) + wt * h + 0.027 * sin(pi * h) + offset),
            y,
            b + (t - 0.035 - b) * h,
        )

    def glass_top(a, b, kind):
        # Sheeted in strips so gasket, glass and metal have identical boundaries.
        for left, right, mat in [
            (-1, -0.945, paint),
            (-0.945, -0.926, seal),
            (-0.926, 0.926, kind),
            (0.926, 0.945, seal),
            (0.945, 1, paint),
        ]:
            rows = [[crown(y, u) for u in seq(left, right, 15)] for y in seq(a, b, 22)]
            surface("Cabin / " + mat.name, rows, mat)

    if car is Z:
        s30_hatch(crown, lo, back)
    else:
        glass_top(lo, lo + 0.048, paint)
        glass_top(lo + 0.048, lo + 0.062, seal)
        glass_top(lo + 0.062, back - 0.024, glass)
        glass_top(back - 0.024, back - 0.010, seal)
    glass_top(back - 0.010, front, paint)
    glass_top(front, front + 0.019, seal)
    glass_top(front + 0.019, hi - 0.039, glass)
    glass_top(hi - 0.039, hi - 0.020, seal)
    glass_top(hi - 0.020, hi, paint)
    for side in (-1, 1):
        for lower, upper, zone in (
            (0, 0.060, "sill"),
            (0.060, 0.092, "rubber"),
            (0.092, 0.923, "window"),
            (0.923, 0.957, "rubber"),
            (0.957, 1, "rail"),
        ):
            hs = seq(lower, upper, 9)

            def bounds(h):
                # C-pillars start at the belt well ahead of the rear window foot.
                cwidth = 0.33 if car is Z else 0.27 if car is B else 0.36
                rear = lo + cwidth + h * 0.125
                return [
                    lo,
                    rear - 0.015,
                    rear,
                    car.quarter - 0.027 + h * 0.038,
                    car.quarter + 0.026 + h * 0.038,
                    hi - 0.082,
                    hi - 0.062,
                    hi,
                ]

            mats = (
                [paint, seal, glass, seal, glass, seal, paint]
                if zone == "window"
                else [seal if zone == "rubber" else paint] * 7
            )
            for k, mat in enumerate(mats):
                rows = [
                    [
                        sidepoint(bounds(h)[k] + (bounds(h)[k + 1] - bounds(h)[k]) * u, h, side)
                        for u in seq(0, 1, 24)
                    ]
                    for h in hs
                ]
                surface("Side glazing / " + mat.name, rows, mat, reverse=side < 0)
        # The early coupes have fine brightwork around their side glass.
        if car is Z or car is B:
            for h in (0.065, 0.945):
                tube(
                    "Window reveal",
                    [sidepoint(y, h, side, 0.004) for y in seq(lo + 0.30, hi - 0.072, 50)],
                    bright if car is Z else seal,
                    0.006,
                )
        y_handle = car.quarter + 0.079
        w, _, _, _ = curve(car.shell, y_handle)
        box(
            "Recessed door handle",
            (side * (w + 0.002), y_handle, curve(car.shell, y_handle)[2] - 0.077),
            (0.026, 0.135, 0.032),
            bright if car is Z else seal,
            0.013,
        )
        # Door cutline follows the curvature of the pressed side.
        path = [
            (hi - 0.045, 0.94),
            (hi - 0.033, 0.62),
            (hi - 0.056, 0.20),
            (hi - 0.088, 0.11),
            (car.quarter + 0.14, 0.102),
            (car.quarter + 0.034, 0.14),
            (car.quarter - 0.035, 0.55),
            (car.quarter - 0.019, 0.94),
        ]
        coords = []
        for j in range(len(path) - 1):
            for v in seq(0, 1, 8)[:-1]:
                y = path[j][0] * (1 - v) + path[j + 1][0] * v
                f = path[j][1] * (1 - v) + path[j + 1][1] * v
                w, _, h, b = curve(car.shell, y)
                coords.append((side * w * (0.974 + 0.027 * sin(f * pi * 0.72)), y, b + (h - b) * f))
        tube("Door shut line", coords, seal, 0.0034)
    # Seats and controls read through the smoked glazing.
    for side in (-1, 1):
        x = 0.35 * side
        # The right-hand seat slides back on its runners to accommodate the driver's helmet.
        rail = 0.118 if car is Z and side > 0 else 0
        seat_h = 0.472 if car is Z else 0.505
        box("Sport seat squab", (x, -0.28 - rail, seat_h), (0.43, 0.48, 0.12), cloth, 0.058,
            rotation=(0.10 if car is Z else 0.0, 0, 0))
        if car is Z:
            s30_seat_back(x, rail)
        else:
            box(
                "Seat backrest",
                (x, -0.46, 0.803),
                (0.398, 0.125, 0.58),
                cloth,
                0.058,
                rotation=(0.16, 0, 0),
            )
            box("Headrest", (x, -0.50, 1.123), (0.225, 0.110, 0.122), cloth, 0.044, rotation=(0.10, 0, 0))
        if car is Z:
            continue
        for dx in (-0.155, 0.155):
            ellipsoid("Seat bolster", (x + dx, -0.409 - rail, 0.806), (0.063, 0.067, 0.206), cloth, 0.12)
    if car is Z:
        s30_luggage_bay()
        s30_floor()
        from s30_dash import install

        mirror = material("S30 silvered glass", (0.61, 0.63, 0.63), 0.95, 0.12)
        install(cloth, seal, mirror, crown, front, hi)
    else:
        from club_dash import install

        install(car, seal, paint, crown, front, hi)
        parked_blade = seal.copy()
        parked_blade.name = "Parked wiper"
        for side in (-1, 1):
            x = side * 0.26
            y = hi - 0.001
            p = Vector(crown(y, x / 0.68))
            q = Vector(crown(y - 0.030, (x + 0.33) / 0.69))
            tube("Wiper arm", [p + Vector((0, 0, 0.009)), q + Vector((0, 0, 0.008))], parked_blade, 0.006)
            tube(
                "Wiper blade",
                [q + Vector((-0.15, 0, 0.010)), q + Vector((0.12, -0.006, 0.010))],
                parked_blade,
                0.008,
            )
    for side in (-1, 1):
        if car is Z:
            pos = (side * 0.718, 0.95, 0.838)
            tube("Wing mirror stalk", [(side * 0.708, 0.97, 0.742), pos], seal, 0.018)
            axis = (-0.076 if side>0 else 0.302,-1.0,0.105)
            turned("Bullet wing mirror",pos,axis,[(-.103,0),(-.098,.012),(-.078,.027),
                   (-.048,.044),(-.016,.054),(.043,.059),(.063,.058),(.067,.055),
                   (.065,.052),(.048,.051)],seal)
            turned("Convex wing mirror",pos,axis,
                   [(.062-0.72*r*r,r) for r in seq(.053,0.0,13)],mirror)



def s30_floor():
    for side in (-1, 1):
        for dx in (-0.134, 0.134):
            box("Seat runner", (side*0.35+dx, -0.338, 0.388), (0.036, 0.46, 0.089), seal, 0.008)
        rows = []
        for x,z in [(0.547,0.358),(0.589,0.369),(0.656,0.498),(0.695,0.635),(0.707,0.755),(0.704,0.785)]:
            rows.append([(side*(x-0.037*abs((y+0.22)/0.55)**2),y,z) for y in seq(-0.74,0.29,32)])
        surface("Door inner trim", rows, cloth, reverse=side>0)
        box("Padded door pull", (side*0.657,-0.241,0.644), (0.078,0.238,0.048),seal,0.021)
        box("Interior latch recess", (side*0.681,-0.055,0.724), (0.021,0.099,0.038),seal,0.009)
        box("Door release lever", (side*0.668,-0.054,0.729), (0.011,0.066,0.012),bright,0.005)
    rows=[]
    for y,h,w in [(-0.76,0.60,0.149),(-0.58,0.569,0.131),(-0.26,0.548,0.115),
                  (0.05,0.559,0.132),(0.23,0.605,0.172),(0.34,0.708,0.231)]:
        rows.append([(w*cos(a),y,0.324+(h-0.324)*max(0.0, sin(a))**0.61) for a in seq(0,pi,27)])
    surface("Carpeted transmission tunnel",rows,cloth,reverse=True)
    box("Console surround", (0,-0.028,0.563), (0.197,0.33,0.042),seal,0.015)
    turned("Lever gaiter", (0,-0.052,0.583),(0,0,1),
           [(0,0.060),(0.009,0.055),(0.012,0.043),(0.022,0.050),(0.028,0.033),
            (0.037,0.037),(0.046,0.023),(0.060,0.014)],seal,32)
    tube("Selector shaft", [(0,-0.052,0.623),(0,-0.070,0.684)],bright,0.007)
    ellipsoid("Selector knob",(0,-0.070,0.682),(0.022,0.025,0.027),seal)
    for x,w in [(0.258,0.058),(0.365,0.064),(0.468,0.037)]:
        tube("Pedal arm", [(x,0.253,0.610),(x,0.211,0.432)],seal,0.0065)
        box("Rubber pedal", (x,0.20,0.427),(w,0.016,0.051),seal,0.005,rotation=(0.22,0,0))


def s30_seat_back(x, rail):
    levels = [(0.442, 0.154, 0.045), (0.498, 0.183, 0.054), (0.604, 0.194, 0.064),
              (0.720, 0.191, 0.062), (0.792, 0.195, 0.065), (0.903, 0.211, 0.069),
              (0.980, 0.204, 0.064), (1.025, 0.188, 0.057), (1.064, 0.164, 0.050),
              (1.084, 0.121, 0.043), (1.091, 0.055, 0.027), (1.092, 0.010, 0.012)]
    def cushion(h, a):
        width, depth = curve(levels, h)
        lateral, front = cos(a), sin(a)
        cy = -0.432 - rail - (h - 0.745) * 0.20
        px = width * (1 if lateral >= 0 else -1) * abs(lateral)**0.72
        py = depth * (1 if front >= 0 else -1) * abs(front)**0.72
        # The rolled sides are sewn into the backrest. Their loft tapers at both ends.
        wings = 0.070 * exp(-((abs(lateral) - 0.83) / 0.17)**2 - ((h - 0.819) / 0.177)**4)
        tuck = 0.0026 * (0.5 + 0.5*cos((h - 0.60)*2*pi/0.048))**7 * exp(-(px/0.128)**8)
        return (x + px, cy + py + max(0.0, front)**0.5 * (wings - tuck), h)
    heights = sorted(set([v[0] for v in levels] + seq(0.445, 1.089, 82)))
    surface("Bucket backrest", [[cushion(h, a) for a in angles(64)] for h in heights], cloth, wrap=True)
    for side in (-1, 1):
        a = 0.817 if side > 0 else pi - 0.817
        tube("Backrest inset piping", [cushion(h, a) for h in heights if 0.50 <= h <= 1.065],
             seal, 0.0019, count=6)
        turned("Head restraint stay", (x+side*0.059,-0.499-rail,1.083), (0,0,1),
               [(0,0.0065),(0.039,0.0065)], bright, 12)
    box("Padded head restraint", (x,-0.507-rail,1.156), (0.211,0.098,0.090), cloth, 0.040,
        rotation=(0.10,0,0))


def s30_luggage_bay():
    vinyl = material("S30 luggage vinyl", (0.036, 0.041, 0.044), 0.0, 0.59)
    belt = material("Woven luggage webbing", (0.075, 0.067, 0.052), 0.0, 0.94)
    # The mat follows the step over the differential. Turn its lip under the hatch sill.
    rows = []
    for y, h, width in [(-1.73, 0.766, 0.465), (-1.68, 0.721, 0.50), (-1.56, 0.673, 0.52),
                        (-1.35, 0.672, 0.52), (-0.91, 0.688, 0.53), (-0.70, 0.698, 0.53),
                        (-0.58, 0.767, 0.51)]:
        rows.append([(u * width, y, h + 0.012 * abs(u) ** 6) for u in seq(-1, 1, 19)])
    surface("Luggage floor mat", rows, vinyl)
    for side in (-1, 1):
        cx = side * 0.552
        turned("Trimmed strut tower", (cx, -1.19, 0.70), (0, 0, 1),
               [(-0.02, 0.157), (0.06, 0.153), (0.14, 0.131), (0.214, 0.083), (0.22, 0.065)], vinyl, 36)
        turned("Strut inspection cap", (cx, -1.19, 0.919), (0, 0, 1),
               [(0, 0.068), (0.007, 0.071), (0.018, 0.060), (0.020, 0.001)], seal, 32)
        # Webbing lies slack across the floor; a stamped slide buckle doubles the strap back.
        strap = []
        for y, h, x in [(-1.59, 0.698, 0.37), (-1.48, 0.680, 0.35), (-1.28, 0.679, 0.31),
                        (-1.06, 0.691, 0.27), (-0.90, 0.698, 0.23), (-0.73, 0.714, 0.20)]:
            strap.append([(side*x+dx, y, h) for dx in (-0.019, 0.019)])
        surface("Luggage retaining belt", strap, belt)
        bx = side*0.306
        tube("Luggage belt slide", [(bx+dx, -1.26+dy, 0.685) for dx,dy in
             [(-0.024,-0.014), (0.024,-0.014), (0.024,0.014), (-0.024,0.014)]],
             bright, 0.0032, closed=True, count=6)


def end_panel(car, front, name, x0, x1, z0, z1, mat, offset=0.006, radius=0.012):
    """Rounded panel laid against the bumper's curved front or rear face."""
    d = 1 if front else -1
    r = min(radius, (x1 - x0) * 0.48, (z1 - z0) * 0.48)
    xs = sorted(set(seq(x0, x1, max(9, int((x1 - x0) * 42))) + seq(x0, x0 + r, 8) + seq(x1 - r, x1, 8)))
    rows = []
    for x in xs:
        edge = min(x - x0, x1 - x)
        inset = r - sqrt(max(0, r * r - (r - edge) ** 2)) if edge < r else 0
        y = body_end(car, front, x) + d * offset
        rows.append([(x, y, z1 - inset), (x, y, z0 + inset)])
    return surface(name, rows, mat, reverse=front)


def stripes(car, front, x0, x1, z0, z1, step, mat, offset=0.017):
    for i in range(1, int((z1 - z0) / step) + 1):
        z = z0 + i * step
        end_panel(car, front, "Horizontal grille slat", x0, x1, z, z + 0.005, mat, offset, 0.002)


def text_badge(name, words, x, y, z, size, mat, front=False, italic=False):
    data = bpy.data.curves.new(name, "FONT")
    data.body = words
    data.size = size
    data.align_x = "CENTER"
    data.align_y = "CENTER"
    data.shear = 0.20 if italic else 0
    data.extrude = 0.0006
    obj = bpy.data.objects.new(name, data)
    bpy.context.scene.collection.objects.link(obj)
    data.materials.append(mat)
    obj.location = (x, y, z)
    obj.rotation_euler = (pi / 2, 0, pi if front else 0)
    return obj


def number_plate(car, front=False):
    s = 1 if front else -1
    z = 0.34 if front else (0.42 if car is B else 0.48)
    p = 0.037 if not front else 0.031
    x0 = 0.0
    if car is Z and front:
        # Offset on two stays fixed to the bumper, leaving the core exposed.
        x0, z, p = 0.275, 0.294, 0.045
    y = body_end(car, front, 0) + s * p
    box("Plate surround", (x0, y, z), (0.338, 0.017, 0.165), seal, 0.009)
    box("Reflective plate", (x0, y + s * 0.011, z), (0.314, 0.008, 0.148), plate, 0.008)
    num = "• S 30" if car is Z else "9 64" if car is B else "• 3 2"
    if car in (MR, HATCH):
        num = "MR  24" if car is MR else "R  16"
    text_badge(
        "Registration district", "SHIOKAZE  300", x0, y + s * 0.017, z + 0.039, 0.021, seal, front
    )
    text_badge("Registration number", num, x0, y + s * 0.017, z - 0.020, 0.066, seal, front)
    if car is Z and not front:
        # Recessed plate light and two fasteners fixed through the enamel.
        box("Plate illuminator", (0, y - 0.002, z + 0.097), (0.176, 0.086, 0.024), seal, 0.009)
        box("Plate illuminator lip", (0, y - 0.043, z + 0.098), (0.155, 0.007, 0.008), bright, 0.003)
    if car is Z:
        for x in (x0-0.104, x0+0.104):
            if front:
                anchor = body_end(car, True, x) + 0.018
                box("Plate stay", (x, (anchor+y)/2, z+0.049), (0.024, y-anchor, 0.028), alloy, 0.002)
            turned("Plate washer", (x, y, z + 0.049), (0, s, 0),
                   [(0.015, 0.009), (0.017, 0.008), (0.017, 0.004)], alloy, 20)
            turned("Plate bolt", (x, y, z + 0.049), (0, s, 0),
                   [(0.016, 0.006), (0.020, 0.006), (0.021, 0.0001)], bright, 6)



def round_lights(car, side):
    is_z = car is Z
    cx = side * (0.626 if is_z else 0.636)
    cy = 1.825 if is_z else 1.673
    cz = 0.636 if is_z else 0.690
    # The 964 lens leans back with the fender. The S30 lamp sits down inside a tunnel.
    tilt = 0.25 if is_z else 0.53
    axis = Vector((side * 0.045, cos(tilt), sin(tilt))).normalized()
    center = Vector((cx, cy, cz))
    u = Vector((1, 0, 0))
    u = (u - axis * axis.dot(u)).normalized()
    v = u.cross(axis)
    radius = 0.136 if is_z else 0.133

    def orbit(c, r, aspect=1):
        return [c + u * r * cos(a) + v * r * aspect * sin(a) for a in angles(64)]

    if not is_z:
        rows = []
        for dist, rx, rz, drop in [
            (-1.02, 0.138, 0.067, 0.002),
            (-0.76, 0.156, 0.088, 0.038),
            (-0.48, 0.170, 0.115, 0.063),
            (-0.22, 0.172, 0.150, 0.045),
            (-0.04, 0.158, 0.160, 0.007),
            (0, 0.149, 0.149, 0),
        ]:
            c = center + Vector((0, dist, drop))
            rows.append([c + u * rx * cos(a) + v * rz * sin(a) for a in angles(64)])
        surface("Upright 911 front wing nacelle", rows, paint, wrap=True)
    turned(
        "Headlamp retaining rim",
        center,
        axis,
        [
            (-0.012, radius * 0.91),
            (-0.004, radius * 1.08),
            (0.009, radius * 1.08),
            (0.017, radius),
            (0.014, radius * 0.96),
        ],
        bright if is_z else seal,
        64,
    )
    if is_z:
        s30_nose.sealed_beam(center,axis,u,v,radius,seal,reflector,lens,optic,bright)
        return
    turned(
        "Concave parabolic reflector",
        center,
        axis,
        [
            (0.014, radius * 0.98),
            (0.016, radius * 0.89),
            (0.002, radius * 0.80),
            (-0.011, radius * 0.57),
            (-0.019, radius * 0.25),
            (-0.015, 0.001),
        ],
        reflector,
        64,
    )
    turned(
        "Halogen capsule",
        center,
        axis,
        [(-0.016, 0.019), (0.013, 0.021), (0.022, 0.013), (0.023, 0.001)],
        lens,
        32,
    )
    turned(
        "Domed glass",
        center,
        axis,
        [
            (0.016, radius * 0.97),
            (0.025, radius * 0.86),
            (0.039, radius * 0.59),
            (0.046, radius * 0.29),
            (0.048, 0.001),
        ],
        optic,
        64,
    )
    for a in seq(-0.84, 0.84, 19):
        h = radius * sqrt(0.91**2 - a * a)
        pts = []
        for t in seq(-1, 1, 15):
            p = center + u * (a * radius) + v * h * t
            dist = (a * radius) ** 2 + (h * t) ** 2
            pts.append(p + axis * (0.048 - 0.032 * dist / radius**2))
        tube("Headlamp lens flutes", pts, lens, 0.0015, count=5)
    for level in (-0.34, 0.0, 0.32):
        h = radius * sqrt(0.90**2 - level**2)
        points = []
        for x in seq(-h, h, 19):
            d = level**2 + (x / radius) ** 2
            points.append(center + v * (level * radius) + u * x + axis * (0.048 - 0.032 * d))
        tube("Lens prism break", points, reflector, 0.0011, count=5)


def spoiler(car):
    if car is B:
        # Turbo 'tea tray': body-colour pedestal, slatted intercooler lid and rubber perimeter.
        def trayrow(extent, y, center_z):
            return [
                (x, y + 0.09 * (x / extent) ** 2, center_z + 0.018 * (x / extent) ** 2)
                for x in seq(-extent, extent, 33)
            ]

        rows = [
            trayrow(w, y, z)
            for y, w, z in [
                (-1.96, 0.685, 0.904),
                (-1.90, 0.718, 0.962),
                (-1.76, 0.700, 0.976),
                (-1.53, 0.654, 0.955),
                (-1.35, 0.600, 0.943),
                (-1.24, 0.542, 0.963),
            ]
        ]
        surface("Turbo engine lid", rows, paint)
        surface(
            "Engine lid back panel",
            [trayrow(0.685, -1.96, 0.904), trayrow(0.67, -1.83, 0.799)],
            paint,
            reverse=True,
        )
        for side in (-1, 1):
            edge = [r[-1 if side > 0 else 0] for r in rows]
            surface(
                "Engine lid side wall", [edge, [(x * 0.95, y, z - 0.088) for x, y, z in edge]], paint
            )
        rim = [(r[0][0], r[0][1], r[0][2] + 0.012) for r in rows[::-1]]
        rim += [(x, y, z + 0.012) for x, y, z in rows[0][1:]]
        rim += [(r[-1][0], r[-1][1], r[-1][2] + 0.012) for r in rows[1:]]
        tube("Rubber perimeter of Turbo tail", rim, seal, 0.035)
        for y in seq(-1.84, -1.42, 18):
            z = curve([(-1.84, 0.976), (-1.70, 0.981), (-1.42, 0.953)], y)[0]
            box("Engine cover louvre", (0, y, z), (1.14, 0.016, 0.018), seal, 0.006)
    elif car is R:
        for x in (-0.544, 0.544):
            rows = []
            for z, w, y, d in [
                (0.851, 0.052, -1.93, 0.157),
                (0.90, 0.035, -1.96, 0.102),
                (1.004, 0.034, -2.005, 0.084),
            ]:
                rows.append([(x + w * cos(a), y + d * sin(a), z) for a in angles(32)])
            surface("GT-R spoiler pedestal", rows, paint, wrap=True)
        rows = []
        for x in seq(-0.801, 0.801, 61):
            tip = abs(x / 0.801) ** 4
            y = -2.02 + 0.069 * tip
            z = 1.010 + 0.014 * tip
            rows.append(
                [
                    (x, y + dy * (1 - 0.23 * tip), z + dz)
                    for dy, dz in [
                        (-0.116, 0.010),
                        (-0.116, 0.025),
                        (-0.076, 0.028),
                        (0.025, 0.015),
                        (0.115, -0.008),
                        (0.117, -0.023),
                        (0.060, -0.025),
                        (-0.067, -0.004),
                    ]
                ]
            )
        surface("Factory raised GT-R aerofoil", rows, paint, wrap=True)
        for row in (rows[0], rows[-1]):
            mesh("Spoiler end cap", row, [tuple(range(len(row)))], paint, False)
    else:
        rows = []
        for x in seq(-0.722, 0.722, 54):
            f = abs(x / 0.722) ** 3
            y = -1.962 + 0.088 * f
            z = 0.748 - 0.014 * f
            rows.append(
                [
                    (x, y + offset, z + h * (1 - 0.5 * f))
                    for offset, h in [
                        (0.100, 0),
                        (0.082, 0.016),
                        (-0.060, 0.088),
                        (-0.083, 0.088),
                        (-0.078, 0.044),
                        (-0.038, 0),
                    ]
                ]
            )
        surface("S30 ducktail", rows, paint, wrap=True)
        for row in (rows[0], rows[-1]):
            mesh("Ducktail end cap", row, [tuple(range(len(row)))], paint, False)


def s30_cluster(side, reverse_lens):
    """The gasket, plated case and moulded covers follow the curved rear wing."""
    def mould(name, x, z, width, height, radius, proud, bevel, finish):
        half = width / 2
        rows = []
        edge = seq(0, radius, 8)
        cuts = sorted(set(seq(-half, half, 19) + [t * (half - d) for t in (-1, 1) for d in edge]))
        for u in cuts:
            corner = max(0, abs(u) - half + radius)
            extent = height / 2 - radius + sqrt(max(0, radius**2 - corner**2))
            section = []
            for v in (1, 0.965, 0.90, 0.74, 0.38, 0, -0.38, -0.74, -0.90, -0.965, -1):
                inset = min(half - abs(u), (1 - abs(v)) * extent)
                roundover = sqrt(max(0, 1 - max(0, 1 - inset / bevel) ** 2))
                face = proud - bevel * (1 - roundover) + 0.002 * (1 - v * v)
                section.append((x + u, body_end(Z, False, x + u) - face, z + extent * v))
            rows.append(section)
        surface(name, rows, finish)

    x = side * 0.46
    mould("Tail lamp gasket", x, 0.586, 0.445, 0.209, 0.028, 0.018, 0.008, seal)
    mould("Die-cast lamp surround", x, 0.586, 0.426, 0.198, 0.024, 0.027, 0.009, bright)
    mould("Stop lamp", x, 0.626, 0.406, 0.100, 0.014, 0.040, 0.013, red)
    mould("Amber flasher", x, 0.533, 0.406, 0.072, 0.014, 0.038, 0.011, amber)
    mould("Reversing lens", side * 0.342, 0.533, 0.087, 0.063, 0.009, 0.044, 0.006, reverse_lens)


def front_rear(car):
    if car is Z:
        reverse_lens = material("Reverse lamp glass", (0.25, 0.27, 0.26), 0.24, 0.21)
        end_panel(car, False, "Satin S30 rear panel", -0.704, 0.704, 0.467, 0.706, seal, 0.010, 0.029)
        for s in (-1, 1):
            round_lights(car, s)
        s30_nose.cooling_pack(lambda x: body_end(car, True, x), alloy, iron, seal, bright)
        for s in (-1, 1):
            x = s * 0.60
            end_panel(car, True, "Front amber signal", x - 0.078, x + 0.078, 0.250, 0.291, amber, 0.024)
            s30_cluster(s, reverse_lens)
        text_badge(
            "Rear hatch script",
            "Fairlady Z",
            0,
            body_end(car, False, 0) - 0.017,
            0.616,
            0.044,
            bright,
            italic=True,
        )
    elif car is B:
        for s in (-1, 1):
            round_lights(car, s)
            x = s * 0.58
            end_panel(
                car, True, "Bumper lamp frame", x - 0.139, x + 0.139, 0.302, 0.397, seal, 0.009, 0.018
            )
            end_panel(
                car,
                True,
                "Fog lamp",
                x - s * 0.053 - 0.073,
                x - s * 0.053 + 0.073,
                0.316,
                0.385,
                lens,
                0.018,
            )
            end_panel(
                car,
                True,
                "Indicator lens",
                x + s * 0.077 - 0.045,
                x + s * 0.077 + 0.045,
                0.316,
                0.385,
                amber,
                0.018,
            )
        end_panel(car, True, "Front oil cooler intake", -0.387, 0.387, 0.221, 0.301, void, 0.011, 0.025)
        stripes(car, True, -0.362, 0.362, 0.226, 0.283, 0.015, alloy)
        end_panel(
            car, False, "Full-width 964 reflector", -0.706, 0.706, 0.546, 0.683, garnet, 0.012, 0.026
        )
        for s in (-1, 1):
            x = s * 0.553
            end_panel(
                car, False, "Turbo stop lens", x - 0.145, x + 0.145, 0.559, 0.672, red, 0.025, 0.018
            )
            end_panel(
                car,
                False,
                "Reversing lens",
                s * 0.317 - 0.041,
                s * 0.317 + 0.041,
                0.577,
                0.648,
                lens,
                0.019,
            )
        text_badge(
            "Reflector script", "P O R S C H E", 0, body_end(car, False, 0) - 0.031, 0.613, 0.045, seal
        )
        text_badge(
            "Turbo script",
            "turbo",
            0,
            body_end(car, False, 0) - 0.014,
            0.724,
            0.063,
            bright,
            italic=True,
        )
        end_panel(car, False, "Rear impact moulding", -0.654, 0.654, 0.318, 0.354, seal, 0.016, 0.014)
    else:
        end_panel(car, True, "Narrow GT-R grille", -0.375, 0.375, 0.513, 0.608, void, 0.014)
        stripes(car, True, -0.356, 0.356, 0.525, 0.59, 0.021, alloy, 0.025)
        end_panel(car, True, "Lower radiator intake", -0.497, 0.497, 0.213, 0.409, void, 0.012, 0.019)
        stripes(car, True, -0.427, 0.427, 0.234, 0.365, 0.013, iron, 0.022)
        text_badge(
            "Grille GT-R emblem",
            "GT",
            0.224,
            body_end(car, True, 0.224) + 0.033,
            0.569,
            0.030,
            bright,
            True,
        )
        text_badge(
            "Red R grille emblem",
            "R",
            0.224,
            body_end(car, True, 0.224) + 0.034,
            0.546,
            0.037,
            red,
            True,
            True,
        )
        for s in (-1, 1):
            x = s * 0.561
            end_panel(
                car,
                True,
                "Rectangular headlamp bezel",
                x - 0.182,
                x + 0.182,
                0.485,
                0.626,
                seal,
                0.014,
                0.016,
            )
            end_panel(
                car,
                True,
                "Headlamp reflector",
                x - 0.170,
                x + 0.170,
                0.498,
                0.612,
                reflector,
                0.029,
                0.012,
            )
            for i in (-1, 1):
                q = x + i * 0.078
                y = body_end(car, True, q) + 0.030
                axis = (s * 0.21, 0.978, 0.02)
                turned(
                    "R32 projector",
                    (q, y, 0.556),
                    axis,
                    [(0, 0.047), (0.007, 0.05), (0.013, 0.043), (0.018, 0.024), (0.019, 0.001)],
                    reflector if i == -1 else lens,
                    40,
                )
            end_panel(
                car,
                True,
                "Common headlamp cover",
                x - 0.17,
                x + 0.17,
                0.498,
                0.611,
                optic,
                0.061,
                0.008,
            )
            for q in seq(x - 0.15, x + 0.15, 20):
                end_panel(
                    car,
                    True,
                    "Moulded headlamp flute",
                    q - 0.001,
                    q + 0.001,
                    0.507,
                    0.600,
                    reflector,
                    0.063,
                    0.001,
                )
            x = s * 0.761
            end_panel(car, True, "Corner lens", x - 0.036, x + 0.036, 0.492, 0.588, amber, 0.027, 0.014)
            q = s * 0.658
            end_panel(car, True, "Side bumper intake", q - 0.101, q + 0.101, 0.238, 0.359, void, 0.016)
            stripes(car, True, q - 0.092, q + 0.092, 0.246, 0.338, 0.030, alloy, 0.028)
            for x, r in ((s * 0.615, 0.101), (s * 0.365, 0.098)):
                y = body_end(car, False, x) - 0.013
                axis = (s * 0.12, -0.992, 0.023)
                turned(
                    "Circular tail socket",
                    (x, y, 0.688),
                    axis,
                    [(0, r * 0.89), (0.003, r * 1.05), (0.013, r * 1.04), (0.017, r * 0.94)],
                    seal,
                )
                turned(
                    "Circular stop light",
                    (x, y, 0.688),
                    axis,
                    [(0.015, r * 0.96), (0.021, r * 0.92), (0.027, r * 0.70), (0.028, r * 0.57)],
                    red,
                )
                turned(
                    "Ribbed centre lens",
                    (x, y, 0.688),
                    axis,
                    [(0.025, r * 0.59), (0.029, r * 0.53), (0.030, 0.001)],
                    garnet,
                )
                for f in (0.41, 0.73, 0.86):
                    turned(
                        "Fresnel rings",
                        (x, y, 0.688),
                        axis,
                        [(0.028, r * f), (0.031, r * (f + 0.017)), (0.028, r * (f + 0.032))],
                        garnet,
                        60,
                    )
            end_panel(
                car,
                False,
                "Rear direction indicator",
                s * 0.61 - 0.078,
                s * 0.61 + 0.078,
                0.507,
                0.545,
                amber,
                0.020,
            )
        text_badge(
            "Trunk script", "S K Y L I N E", 0, body_end(car, False, 0) - 0.014, 0.689, 0.041, alloy
        )
        text_badge(
            "Trunk GT emblem", "GT", 0.730, body_end(car, False, 0.730) - 0.016, 0.587, 0.031, bright
        )
        text_badge(
            "Trunk R emblem",
            "R",
            0.730,
            body_end(car, False, 0.730) - 0.016,
            0.559,
            0.046,
            red,
            italic=True,
        )
    number_plate(car)
    number_plate(car, True)
    # Lower edge follows the curved plan of the bumper.
    for front in (True, False):
        if car is Z:
            continue  # Both S30 valances have a full wraparound pressing.
        row = car.shell[-1 if front else 0]
        w = row[1]
        b = row[-1]
        rows = []
        for x in seq(-w * 0.965, w * 0.965, 65):
            y = body_end(car, front, x)
            s = 1 if front else -1
            rows.append(
                [
                    (x, y - 0.008 * s, b + 0.047),
                    (x, y + 0.014 * s, b + 0.035),
                    (x, y + 0.024 * s, b + 0.007),
                    (x, y + 0.013 * s, b - 0.006),
                    (x, y - 0.058 * s, b - 0.006),
                ]
            )
        surface("Lower bumper lip", rows, seal if front else paint, wrap=True)
    # Working, hollow exhaust outlets.
    for x in [-0.48, -0.56] if car is Z else [-0.54, 0.54] if car is B else [-0.58]:
        y = body_end(car, False, x)
        radius = 0.037 if car is Z else 0.053
        turned(
            "Exhaust rolled tip",
            (x, y, 0.205),
            (0, -1, 0),
            [
                (-0.18, radius),
                (0.042, radius),
                (0.048, radius * 0.93),
                (0.044, radius * 0.82),
                (-0.08, radius * 0.82),
            ],
            bright,
        )
        if car is Z:
            turned("Sooted inner sleeve", (x, y, 0.205), (0, -1, 0),
                   [(0.039, radius * 0.806), (-0.031, radius * 0.80), (-0.031, 0.0001)], void)
            continue
        turned(
            "Tailpipe interior",
            (x, y, 0.205),
            (0, -1, 0),
            [(-0.07, radius * 0.84), (-0.07, 0.001)],
            void,
        )


def bumper_contour(car, front, reach=0.42):
    """Follow the end panel, then turn onto each wing ahead of the wheel."""
    end = car.shell[-1] if front else car.shell[0]
    dy = 1 if front else -1
    w = end[1]
    corner_x = w * 0.996
    shoulder = []
    for dist in seq(0, reach, 28):
        station = end[0] - dy * dist
        width = curve(car.shell, station)[0] * 0.996
        warp = car.endsweep[int(front)] * max(0, 1 - dist / 0.44) ** 2 * 0.996**2
        shoulder.append((width, station - dy * warp))
    path = [(-x, y) for x, y in shoulder[::-1]]
    path += [(x, body_end(car, front, x)) for x in seq(-corner_x, corner_x, 51)[1:-1]]
    return path + shoulder


def bumpers(car):
    for front in (True, False):
        reach = 0.41 if front else 0.38
        d = 1 if front else -1
        if car is B:
            profile = [(0.256, 0.009), (0.275, 0.021), (0.299, 0.036), (0.314, 0.041), (0.323, 0.037)]
            upper = [(0.405, 0.007), (0.418, 0.031), (0.439, 0.037), (0.452, 0.021), (0.457, 0.001)]
        elif car is Z:
            profile = [(0.155, 0.004), (0.166, 0.021), (0.188, 0.035), (0.200, 0.020), (0.204, 0.003)]
            upper = [(0.323,0.002),(0.325,0.039),(0.332,0.064),(0.343,0.073),
                     (0.357,0.071),(0.365,0.064),(0.370,0.047),(0.371,0.020),(0.367,0.002)]
        else:
            profile = [(0.159, 0.003), (0.176, 0.021), (0.193, 0.032), (0.202, 0.024), (0.212, 0.001)]
            upper = [(0.414, 0.001), (0.426, 0.016), (0.447, 0.020), (0.476, 0.007), (0.479, 0.001)]
        if not front:
            if car is B:
                upper = [(0.468, 0.004), (0.478, 0.025), (0.497, 0.041), (0.520, 0.028), (0.532, 0.004)]
                profile = [
                    (0.281, 0.004),
                    (0.293, 0.023),
                    (0.315, 0.051),
                    (0.328, 0.047),
                    (0.334, 0.007),
                ]
            elif car is R:
                upper = [(0.398, 0.002), (0.412, 0.019), (0.455, 0.036), (0.471, 0.022), (0.478, 0.004)]
                profile = [(0.223, 0.002), (0.234, 0.021), (0.259, 0.029), (0.271, 0.009)]
            else:
                upper = [
                    (0.330, 0.002), (0.332, 0.044), (0.339, 0.071),
                    (0.355, 0.082), (0.376, 0.084), (0.387, 0.077),
                    (0.396, 0.059), (0.399, 0.025), (0.397, 0.002),
                ]
                profile = [(0.184, -0.164), (0.193, -0.085), (0.201, -0.058),
                           (0.218, -0.043), (0.270, 0.008), (0.304, 0.006), (0.341, 0.001)]
        for band, mat, name in [
            (profile, seal if front and car is not Z else paint, "Lower valance"),
            (upper, bright if car is Z else paint, "Integral bumper moulding"),
        ]:
            wrap_length = 0.59 if car is Z and front and band is profile else reach
            path = bumper_contour(car, front, wrap_length)
            rows = []
            for i, (x, y) in enumerate(path):
                a = Vector(path[max(0, i - 1)])
                b = Vector(path[min(len(path) - 1, i + 1)])
                tangent = (b - a).normalized()
                normal = Vector((-d * tangent.y, d * tangent.x))
                taper = min(1, i / 6, (len(path) - 1 - i) / 6)
                lift = 0.0
                inset = 0.0
                if car is Z and front:
                    # Roll the end of the blade and the valance back into the wing.
                    inset = 0.018 * (1 - taper)**2
                    taper = 0.55 + 0.45 * taper
                if car is Z and not front and band is profile:
                    # Arched clearance over both exhaust tips.
                    t = min(1.0, max(0.0, (abs(x + 0.52) - 0.065) / 0.048))
                    lift = 0.077 * (1 - t * t * (3 - 2 * t))
                    # Tuck the return inside the quarter where the outer
                    # pressing reaches below the apron.
                    inset = 0.052 * min(1.0, max(0.0, (y + 1.895) / 0.15))
                rows.append(
                    [
                        (x + normal.x * (offset * taper * 0.52 - inset), y + normal.y * offset * taper * 0.65,
                         z + lift * max(0.0, (0.30 - z) / 0.116))
                        for z, offset in band
                    ]
                )
            surface(name, rows, mat, reverse=car is Z and not front)
            if car is Z and front:
                for k, cap in enumerate((rows[0], rows[-1])):
                    face = tuple(range(len(cap)))
                    mesh(name + " rolled end", cap, [face if k else face[::-1]], mat, False)
        if car is B or car is R:
            for side in (-1, 1):
                # The bumper joint continues around the corner into the front/rear wing.
                z = upper[-1][0] + 0.013
                outer = path[-28:]
                tube(
                    "Bumper parting line", [(side * (x + 0.001), y, z) for x, y in outer], seal, 0.0035
                )
    # Wrap long 964 rear lenses and R32 corner indicators into the wings.
    for front in (True, False):
        if car is Z or (car is R and not front):
            continue
        path = bumper_contour(car, front, 0.19 if front else 0.205)
        for side in (-1, 1):
            end = car.shell[-1 if front else 0]
            x0 = (0.755 if car is R else 0.59) if front else 0.533
            outer = [(side * x, y) for x, y in path if x >= min(x0, end[1] * 0.98)]
            if car is R:
                top, bottom, col = 0.610, 0.493, amber
            elif front:
                top, bottom, col = 0.383, 0.314, amber
            else:
                top, bottom, col = 0.669, 0.552, red
            rows = []
            for j, (x, y) in enumerate(outer):
                f = j / (len(outer) - 1)
                taper = 1 - 0.35 * f
                z = (top + bottom) * 0.5
                rows.append(
                    [
                        (x + side * 0.005, y + (0.014 if front else -0.018), z + (level - z) * taper)
                        for level in (top, bottom)
                    ]
                )
            surface("Wraparound corner lens", rows, col)
            for f in (0.12, 0.32, 0.53, 0.74, 0.93):
                pts = [tuple(Vector(a).lerp(Vector(b), f)) for a, b in rows]
                tube("Prismatic lens rib", pts, garnet if not front else reflector, 0.0015, count=5)
    if car is B:
        for sign in (-1, 1):
            pts = [
                (-0.67, 0.196),
                (-0.55, 0.203),
                (-0.508, 0.394),
                (-0.666, 0.572),
                (-0.746, 0.587),
                (-0.713, 0.440),
                (-0.685, 0.332),
            ]
            outline = [(sign * curve(car.shell, y)[0] * 0.988, y, z) for y, z in pts]
            mesh("Rear arch stone guard", outline, [tuple(range(len(outline)))], seal, False)


def service_panels(car):
    def hood_height(y, x):
        w, m, h, _ = curve(car.shell, y)
        f = abs(x) / w
        k = 0.07 if car is B and y > 0.6 else 0.38
        return (
            curve(
                [
                    (0, m),
                    (0.33, m - 0.004),
                    (0.60, m + (h - m) * k - (0 if k == 0.07 else 0.010)),
                    (0.78, 0.18 * m + 0.82 * h + 0.004),
                    (0.87, h + 0.003),
                    (0.94, h - 0.011),
                ],
                f,
            )[0]
            + 0.005
        )

    y0 = car.cabin[-1][0] + 0.015
    y1 = car.shell[-1][0] - (0.10 if car is not B else 0.145)
    for s in (-1, 1):
        pts = []
        for f in seq(0, 1, 49):
            y = y0 + (y1 - y0) * f
            x = s * ((0.60 if car is not B else 0.52) - (0.08 if car is not B else 0.14) * f)
            if car is Z:
                # The bonnet edge turns inboard before the recessed lamp mouth.
                x -= s * (0.108 * s30_nose.ease((y-1.30)/0.42))
            pts.append((x, y, hood_height(y, x) - (0.0035 if car is Z else 0.0)))
        tube("Bonnet perimeter", pts, seal, 0.0016 if car is Z else 0.0030)
        y = 0.86 if car is not Z else 1.62
        w, _, h, _ = curve(car.shell, y)
        ellipsoid("Wing repeater", (s * (w + 0.001), y, h - 0.121), (0.007, 0.045, 0.018), amber)
    if car is R:
        for s in (-1, 1):
            pts = []
            for y in seq(-2.12, 2.09, 94):
                w, _, h, _ = curve(car.shell, y)
                if arch_height(car, y) > h - 0.185:
                    if len(pts) > 1:
                        tube("Side protector", pts, paint, 0.011)
                    pts = []
                else:
                    pts.append((s * (w - 0.001), y, h - 0.179))
            if len(pts) > 1:
                tube("Side protector", pts, paint, 0.011)


def disc_and_caliper(side, rim):
    axis = (side, 0, 0)
    # A two-cheek vented rotor and the raised bell that bolts to the hub.
    turned("Brake disc", (0, 0, 0), axis, [
        (-0.019, 0.001), (-0.019, rim * 0.78), (-0.012, rim * 0.78),
        (-0.012, rim * 0.715), (0.002, rim * 0.715), (0.002, rim * 0.78),
        (0.009, rim * 0.78), (0.010, rim * 0.765), (0.010, rim * 0.48),
        (0.016, rim * 0.44), (0.017, 0.001),
    ], iron, 72)
    y = -rim * 0.57
    box("Brake calliper", (side * 0.022, y, 0.060), (0.049, 0.066, 0.11), alloy, 0.015)
    # The pad backing and spring clip stay with the caliper as the disc turns.
    box("Caliper pad", (side * 0.014, y + 0.021, 0.058), (0.009, 0.046, 0.101), seal, 0.004)
    for z in (0.027, 0.092):
        center = (0, y - 0.002, z)
        turned("Caliper bridge boss", center, axis, [(0.043, 0.014), (0.047, 0.013),
               (0.048, 0.011), (0.048, 0.001)], alloy, 24)
        turned("Caliper bridge bolt", center, axis, [(0.048, 0.0075), (0.050, 0.0075),
               (0.051, 0.0065), (0.051, 0.004), (0.049, 0.0035)], iron, 6)
    tube("Caliper spring clip", [(side * 0.047, y + dy, 0.060 + dz) for dy, dz in
         [(0.015, -0.024), (0.004, -0.010), (0.014, 0.006), (0.004, 0.024)]], bright, 0.0016)


def wheels(car):
    for index, y in enumerate(car.axles):
        for side in (-1, 1):
            pivot = bpy.data.objects.new(
                "Wheel" + ("Rear", "Front")[index] + ("L" if side < 0 else "R"), None
            )
            bpy.context.scene.collection.objects.link(pivot)
            pivot.location = (side * car.track[index], y, car.wheel)
            pivot.empty_display_type = "PLAIN_AXES"
            pivot.empty_display_size = 0.1
            axis = (side, 0, 0)
            r = car.wheel
            hw = 0.122 if index == 0 and car is B else 0.109
            rim = 0.198 if car is Z else 0.220
            before = set(bpy.context.scene.objects)
            turned(
                "Tyre",
                (0, 0, 0),
                axis,
                [
                    (a * hw, b * r)
                    for a, b in [
                        (-0.93, 0.67),
                        (-1, 0.80),
                        (-0.99, 0.9),
                        (-0.83, 0.972),
                        (-0.65, 0.994),
                        (-0.48, 1),
                        (0.48, 1),
                        (0.65, 0.994),
                        (0.83, 0.972),
                        (0.99, 0.90),
                        (1, 0.80),
                        (0.93, 0.67),
                    ]
                ],
                rubber,
                72,
            )
            for a in angles(56):
                for flank in (-1, 1):
                    points = []
                    for step, f in enumerate((0.47, 0.62, 0.76, 0.85)):
                        rr = (1.0007, 0.998, 0.987, 0.970)[step] * r
                        angle = a + flank * (f - 0.47) * 0.28
                        points.append((flank * hw * f, rr * cos(angle), rr * sin(angle)))
                    tube("Shoulder tread sipe", points, void, 0.0015, count=4)
            for a in (-0.46, -0.17, 0.17, 0.46):
                turned(
                    "Tread channel",
                    (0, 0, 0),
                    axis,
                    [(hw * a - 0.002, r + 0.0004), (hw * a + 0.002, r + 0.0004)],
                    void,
                    72,
                )
            turned(
                "Tyre bead",
                (0, 0, 0),
                axis,
                [(hw * 0.985, r * 0.82), (hw * 1.012, r * 0.816), (hw, r * 0.805)],
                rubber,
                72,
            )
            turned(
                "Alloy rim and dish",
                (0, 0, 0),
                axis,
                [
                    (-hw * 0.72, rim),
                    (-hw * 0.72, rim + 0.010),
                    (hw * 0.93, rim + 0.010),
                    (hw * 1.025, rim + 0.006),
                    (hw * 1.025, rim - 0.002),
                    (hw * 0.84, rim - 0.010),
                    (hw * 0.52, rim - 0.022),
                ],
                bright,
                64,
            )
            disc_and_caliper(side, rim)
            col = alloy if car is not B else gold
            count = 8 if car is Z else 12 if car is B else 5
            for k in range(count):
                a = 2 * pi * k / count + 0.19
                for branch in (-1, 1) if car is B else (0,):
                    rows = []
                    for f, half, d in [
                        (0.20, 0.021, 0.65),
                        (0.42, 0.030, 0.74),
                        (0.76, 0.022, 0.83),
                        (0.94, 0.017, 0.71),
                    ]:
                        if car is R:
                            half *= 1.5
                        if car is B:
                            half *= 0.40
                        angle = a + branch * 0.64 * (f - 0.20)
                        radius = f * rim
                        ring = []
                        for phase in angles(10):
                            tangent = half * cos(phase)
                            ring.append(
                                (
                                    side * (hw * d + 0.014 * sin(phase)),
                                    radius * cos(angle) - tangent * sin(angle),
                                    radius * sin(angle) + tangent * cos(angle),
                                )
                            )
                        rows.append(ring)
                    surface("Cast wheel spoke", rows, col, wrap=True)
            turned(
                "Forged hub",
                (0, 0, 0),
                axis,
                [(0.053, 0.064), (0.081, 0.066), (0.091, 0.048), (0.094, 0.001)],
                col,
            )
            for angle in angles(4 if car is Z else 5):
                p = (0, 0.048 * cos(angle), 0.048 * sin(angle))
                turned(
                    "Wheel nut", p, axis, [(0.084, 0.0095), (0.096, 0.0082), (0.096, 0.001)], bright, 8
                )
            turned(
                "Centre cap",
                (0, 0, 0),
                axis,
                [(0.093, 0.033), (0.100, 0.031), (0.103, 0.001)],
                seal if car is Z else bright,
            )
            for obj in set(bpy.context.scene.objects) - before:
                obj.parent = pivot


def club_trim(car):
    mid = car is MR
    # Both fascias follow the swept plan of the body. The MR has lamps in
    # raised, body-colour pods; the short hatch uses fixed rectangular lamps.
    head_z = 0.605 if mid else 0.545
    tail_z = 0.645 if mid else 0.732
    for side in (-1, 1):
        cx = side * (0.590 if mid else 0.603)
        if mid:
            box("Raised headlamp pod", (cx, 1.66, head_z), (.271,.29,.145), paint, .020)
            box("Pop-up quartz lamp", (cx,1.810,head_z), (.231,.014,.101), lens,.010)
        else:
            end_panel(car, True, "Headlamp frame", cx-.131,cx+.131,head_z-.065,head_z+.065,seal,.016)
            end_panel(car, True, "Headlamp glass", cx-.119,cx+.119,head_z-.053,head_z+.053,lens,.024)
        end_panel(car,True,"Bumper repeater",cx-.060,cx+.060,.295,.324,amber,.041)
        cx = side * (.52 if mid else .65)
        hw = .221 if mid else .099
        end_panel(car,False,"Tail surround",cx-hw,cx+hw,tail_z-.071,tail_z+.071,seal,.018)
        end_panel(car,False,"Stop lamp",cx-hw+.009,cx+hw-.009,tail_z-.052,tail_z+.052,red,.024)
        if mid:
            for j in range(6):
                box("Engine deck louvre", (side*.30,-1.34-j*.078,.778),(.48,.038,.020),seal,.006)
        else:
            box("Liftgate spoiler foot",(side*.48,-1.45,1.376),(.08,.14,.065),seal,.012)
    if not mid:
        box("Liftgate visor",(0,-1.54,1.414),(1.39,.23,.041),paint,.016)
    end_panel(car,True,"Radiator opening",-.40,.40,.209,.337,void,.022)
    stripes(car,True,-.38,.38,.215,.324,.025,alloy,.029)
    end_panel(car,False,"Lower valance",-.63,.63,.20,.303,seal,.021)
    for x in ([-.51,.51] if mid else [-.48]):
        pipe = (x,car.shell[0][0]-.028,.229)
        turned("Exhaust tip",pipe,(0,-1,0),[(0,.046),(.056,.046),(.058,.034),(.019,.032)],bright)
    number_plate(car,False)
    text_badge("Tail script","AKASHIO MR" if mid else "TSUBAME R",0,
               body_end(car,False,0)-.014,tail_z,.034,bright)


def assemble(car):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    palette(car)
    shell(car)
    cabin(car)
    if car is MR:
        for obj in bpy.context.scene.objects:
            if obj.name.startswith(("Sport seat", "Seat backrest", "Headrest", "Seat bolster")):
                obj.location.z -= .145
                obj.location.y += .10
            if obj.name.startswith(("Three spoke steering rim", "Steering wheel centre", "Instrument panel")):
                obj.location.z -= .145
    service_panels(car)
    if car in (MR, HATCH):
        club_trim(car)
    else:
        front_rear(car)
        bumpers(car)
        spoiler(car)
    wheels(car)
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type == "VIEW_3D":
                region = area.spaces.active.region_3d
                region.view_distance = 5.9
                region.view_location = (0, 0, 0.61)
                region.view_rotation = (Vector((0, 0, 0.61)) - Vector((4.1, 5.3, 2.05))).to_track_quat(
                    "-Z", "Y"
                )
                area.spaces.active.shading.color_type = "MATERIAL"
                area.spaces.active.overlay.show_overlays = False
    bpy.context.preferences.filepaths.save_version = 0
    if car not in (MR, HATCH):
        bpy.ops.wm.save_as_mainfile(filepath=str(HERE / (car.slug + ".blend")), compress=True)
    if car is Z:
        from s30_mirror import bake
        bake(ROOT / "assets" / "garage" / "s30-flanks.png")
    from export import export_car

    export_car(ROOT / "assets" / "garage" / (car.slug + ".glb"))
    if car is Z:
        from s30_driver import build_driver
        build_driver(ROOT / "assets" / "garage" / "s30-driver.glb")



if __name__ == "__main__":
    requested = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    for car in CARS:
        if not requested or car.slug in requested:
            assemble(car)
