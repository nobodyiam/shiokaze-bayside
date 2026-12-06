"""Build editable Blender files and the three game meshes. Run with blender -b -P."""

import sys
from math import cos, pi, sin, sqrt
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
from profiles import CARS, B, R, Z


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
    void = material("Intake cavities", (0.005, 0.007, 0.009), 0.06, 0.58)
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
        if car is B and y > 0.6:
            # Front luggage lid lies in a valley between the upright headlamp wings.
            points[2] = (0.60 * w, m + (h - m) * 0.07)
            points[3] = (0.78 * w, m + (h - m) * 0.79)
        if car is Z and y > 1.48:
            # Below the open sugar scoops the apron runs under, rather than
            # through, the headlight reflector.
            t = min(1, (y - 1.48) / 0.29)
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
        rows.append([(-x, q, z) for x, q, z in half[:0:-1]] + half)
    body = surface("Continuous pressed body shell", rows, paint)
    # Inside the glass, the top of the shell is the cabin floor and rear parcel shelf.
    body.data.materials.append(cloth)
    for face in body.data.polygons:
        x, y, _ = face.center
        if car.cabin[0][0] + 0.022 < y < car.cabin[-1][0] - 0.022:
            cabin_width = curve(car.cabin, y)[0]
            if abs(x) < cabin_width - 0.028:
                face.material_index = 1
    for front, row in ((False, rows[0]), (True, rows[-1])):
        # Vertical face follows the plan-view sweep, including its lower edge.
        half = row[len(row) // 2 : len(row) // 2 + 8]
        w = car.shell[-1 if front else 0][1]
        sill = car.shell[-1 if front else 0][-1]
        top = [(-x, y, z) for x, y, z in half[:0:-1]] + half
        base = [(x, y, sill + 0.014 * (abs(x) / w) ** 2) for x, y, z in top]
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
        box("Sport seat squab", (x, -0.28, 0.76), (0.43, 0.48, 0.12), cloth, 0.058)
        box(
            "Seat backrest",
            (x, -0.46, 0.915),
            (0.398, 0.125, 0.38),
            cloth,
            0.058,
            rotation=(0.16, 0, 0),
        )
        box("Headrest", (x, -0.50, 1.123), (0.225, 0.110, 0.122), cloth, 0.044, rotation=(0.10, 0, 0))
        for dx in (-0.155, 0.155):
            ellipsoid("Seat bolster", (x + dx, -0.414, 0.921), (0.063, 0.067, 0.162), cloth, 0.12)
    y_dash = hi - 0.22
    box("Instrument panel", (0, y_dash, 0.802), (1.35, 0.31, 0.104), cloth, 0.046)
    sx = -0.353 if car is B else 0.353  # LHD Porsche, RHD Japanese coupes.
    turned(
        "Three spoke steering rim",
        (sx, y_dash - 0.165, 0.957),
        (0, -0.80, 0.60),
        [(-0.009, 0.128), (-0.012, 0.137), (0, 0.145), (0.012, 0.137), (0.009, 0.128), (-0.009, 0.128)],
        seal,
    )
    box("Steering wheel centre", (sx, y_dash - 0.16, 0.94), (0.192, 0.058, 0.063), cloth, 0.024)
    for side in (-1, 1):
        x = side * 0.26
        y = hi - 0.001
        p = Vector(crown(y, x / 0.68))
        q = Vector(crown(y - 0.030, (x + 0.33) / 0.69))
        tube("Wiper arm", [p + Vector((0, 0, 0.009)), q + Vector((0, 0, 0.008))], seal, 0.006)
        tube(
            "Wiper blade",
            [q + Vector((-0.15, 0, 0.010)), q + Vector((0.12, -0.006, 0.010))],
            seal,
            0.008,
        )
        if car is Z:
            pos = (side * 0.718, 0.95, 0.838)
            tube("Wing mirror stalk", [(side * 0.708, 0.97, 0.742), pos], seal, 0.018)
            ellipsoid("Bullet wing mirror", pos, (0.066, 0.110, 0.054), seal)
        else:
            pos = (side * (0.890 if car is R else 0.857), hi - 0.14, 0.898)
            tube("Mirror pedestal", [(side * 0.715, hi - 0.082, 0.847), pos], paint, 0.031)
            ellipsoid("Aerodynamic mirror", pos, (0.098, 0.099, 0.061), paint)
        ellipsoid("Mirror glass", (pos[0], pos[1] - 0.067, pos[2]), (0.056, 0.022, 0.035), reflector)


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
    y = body_end(car, front, 0) + s * p
    box("Plate surround", (0, y, z), (0.338, 0.017, 0.165), seal, 0.009)
    box("Reflective plate", (0, y + s * 0.011, z), (0.314, 0.008, 0.148), plate, 0.008)
    num = "• S 30" if car is Z else "9 64" if car is B else "• 3 2"
    text_badge(
        "Registration district", "SHIOKAZE  300", 0, y + s * 0.017, z + 0.039, 0.021, seal, front
    )
    text_badge("Registration number", num, 0, y + s * 0.017, z - 0.020, 0.066, seal, front)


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

    if is_z:
        rows = []
        for dist, r in [
            (-0.50, 0.048),
            (-0.33, 0.094),
            (-0.22, 0.132),
            (-0.10, 0.149),
            (0.03, 0.154),
            (0.086, 0.151),
            (0.090, 0.144),
        ]:
            ring = orbit(center + Vector((0, dist, 0.024 * min(1, max(0, -dist / 0.26)))), r)
            # Forward lower lip and swept-back brow of the recessed headlamp bucket.
            rows.append([p + Vector((0, -0.064 * sin(a), 0)) for p, a in zip(ring, angles(64))])
        surface("Painted sugar scoop", rows, paint, wrap=True)
        # Carry the outboard edge into the valance beneath the light. The
        # inner bowl stays open while the wing stays continuous in side view.
        outer_side = []
        for ring in rows[1:]:
            pt = max(ring, key=lambda p: p.x * side)
            lower = Vector((pt.x - 0.018 * side, pt.y - 0.04, 0.422))
            outer_side.append([pt, pt.lerp(lower, 0.55) + Vector((0.006 * side, 0, 0)), lower])
        surface("Headlight wing return", outer_side, paint)
        # Traverse just the lower semicircle in order, including its endpoints.
        ring = rows[-1]
        apron = []
        for k in range(32, 65):
            pt = ring[k % 64]
            bottom = Vector((pt.x * 0.989, pt.y - 0.028, 0.427))
            apron.append([pt, pt.lerp(bottom, 0.48) + Vector((0, 0.009, 0)), bottom])
        surface("Lower scoop apron", apron, paint)
        surface(
            "Deep headlamp bucket",
            [rows[-1], orbit(center + axis * 0.007, radius * 0.93)],
            seal,
            wrap=True,
        )
    else:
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


def front_rear(car):
    if car is Z:
        end_panel(car, False, "Satin S30 rear panel", -0.704, 0.704, 0.467, 0.706, seal, 0.010, 0.029)
        for s in (-1, 1):
            round_lights(car, s)
        end_panel(car, True, "Radiator aperture", -0.572, 0.572, 0.350, 0.516, void, 0.010, 0.032)
        stripes(car, True, -0.541, 0.541, 0.363, 0.487, 0.024, alloy)
        end_panel(car, True, "Intercooler aperture", -0.453, 0.453, 0.202, 0.327, seal, 0.013, 0.016)
        stripes(car, True, -0.401, 0.401, 0.211, 0.309, 0.012, iron, 0.023)
        for s in (-1, 1):
            x = s * 0.60
            end_panel(
                car, True, "Rubber bumper overrider", x - 0.107, x + 0.107, 0.312, 0.369, seal, 0.024
            )
            end_panel(car, True, "Front amber signal", x - 0.078, x + 0.078, 0.250, 0.291, amber, 0.024)
            x = s * 0.46
            end_panel(
                car,
                False,
                "S30 tail lamp frame",
                x - 0.212,
                x + 0.212,
                0.487,
                0.685,
                bright,
                0.016,
                0.028,
            )
            end_panel(car, False, "Stop lamp", x - 0.203, x + 0.203, 0.576, 0.676, red, 0.025)
            end_panel(car, False, "Amber flasher", x - 0.203, x + 0.203, 0.497, 0.569, amber, 0.025)
            end_panel(
                car,
                False,
                "Reversing lens",
                x - s * 0.118 - 0.042,
                x - s * 0.118 + 0.042,
                0.509,
                0.569,
                lens,
                0.033,
            )
            for z in (0.513, 0.534, 0.553, 0.593, 0.617, 0.641, 0.659):
                end_panel(
                    car,
                    False,
                    "Fresnel lens rib",
                    x - 0.191,
                    x + 0.191,
                    z,
                    z + 0.003,
                    garnet,
                    0.029,
                    0.001,
                )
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
        end_panel(car, False, "Rear bumper blade", -0.683, 0.683, 0.352, 0.402, bright, 0.024, 0.023)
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
    if car is not Z:
        number_plate(car, True)
    # Lower edge follows the curved plan of the bumper.
    for front in (True, False):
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
    for x in [-0.49, -0.55] if car is Z else [-0.54, 0.54] if car is B else [-0.58]:
        y = body_end(car, False, x)
        radius = 0.031 if car is Z else 0.053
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
        path = bumper_contour(car, front, reach)
        d = 1 if front else -1
        if car is B:
            profile = [(0.256, 0.009), (0.275, 0.021), (0.299, 0.036), (0.314, 0.041), (0.323, 0.037)]
            upper = [(0.405, 0.007), (0.418, 0.031), (0.439, 0.037), (0.452, 0.021), (0.457, 0.001)]
        elif car is Z:
            profile = [(0.155, 0.004), (0.166, 0.021), (0.188, 0.035), (0.200, 0.020), (0.204, 0.003)]
            upper = [(0.325, 0.010), (0.339, 0.026), (0.350, 0.030), (0.359, 0.014)]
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
                upper = [(0.352, 0.003), (0.368, 0.022), (0.390, 0.030), (0.400, 0.009)]
        for band, mat, name in [
            (profile, seal if front and car is not Z else paint, "Lower valance"),
            (upper, bright if car is Z else paint, "Integral bumper moulding"),
        ]:
            rows = []
            for i, (x, y) in enumerate(path):
                a = Vector(path[max(0, i - 1)])
                b = Vector(path[min(len(path) - 1, i + 1)])
                tangent = (b - a).normalized()
                normal = Vector((-d * tangent.y, d * tangent.x))
                taper = min(1, i / 6, (len(path) - 1 - i) / 6)
                rows.append(
                    [
                        (x + normal.x * offset * taper * 0.52, y + normal.y * offset * taper * 0.65, z)
                        for z, offset in band
                    ]
                )
            surface(name, rows, mat)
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
            pts.append((x, y, hood_height(y, x)))
        tube("Bonnet perimeter", pts, seal, 0.0030)
        y = 0.86 if car is not Z else 1.62
        w, _, h, _ = curve(car.shell, y)
        ellipsoid("Wing repeater", (s * (w + 0.001), y, h - 0.121), (0.007, 0.045, 0.018), amber)
    if car is Z:
        rows = []
        for y in seq(y0, 1.78, 45):
            t = (y - y0) / (1.78 - y0)
            w = 0.222 * (1 - 0.59 * t)
            rows.append(
                [
                    (
                        w * u,
                        y,
                        hood_height(y, w * u) + 0.029 * (1 - u * u) ** 2 * sin(pi * (0.07 + 0.93 * t)),
                    )
                    for u in seq(-1, 1, 19)
                ]
            )
        surface("Stamped bonnet power bulge", rows, paint)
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
            turned(
                "Brake disc",
                (0, 0, 0),
                axis,
                [(-0.019, 0.001), (-0.019, rim * 0.78), (0.009, rim * 0.78), (0.010, 0.001)],
                iron,
            )
            box(
                "Brake calliper", (side * 0.022, -rim * 0.57, 0.060), (0.049, 0.066, 0.11), alloy, 0.018
            )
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


def assemble(car):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    palette(car)
    shell(car)
    cabin(car)
    service_panels(car)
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
    bpy.ops.wm.save_as_mainfile(filepath=str(HERE / (car.slug + ".blend")), compress=True)
    from export import export_car

    export_car(ROOT / "assets" / "garage" / (car.slug + ".glb"))


if __name__ == "__main__":
    requested = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    for car in CARS:
        if not requested or car.slug in requested:
            assemble(car)
