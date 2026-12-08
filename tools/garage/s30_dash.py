"""Five recessed dials, right-hand steering column and articulated racing gloves."""

from math import cos, exp, pi, sin, sqrt

import bpy
from geometry import angles, box, curve, material, mesh, seq, surface, tube, turned
from mathutils import Vector
from profiles import Z


def pivot(name, pieces):
    obj = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(obj)
    obj.empty_display_size = 0.045
    for part in pieces:
        part.parent = obj
    return obj


def add_mirror(rubber, glass):
    c = Vector((0.233, -0.147, 1.168))
    eye = Vector((0.353, -0.384, 1.11))
    rear = Vector((-0.022, -1, -0.018))
    n = ((eye - c).normalized() + rear.normalized()).normalized()
    u = Vector((0, 0, 1)).cross(n).normalized()
    v = n.cross(u)

    def profile(depth, edge):
        # Rounded oblong with a raised lip over the silvering.
        row = []
        for quadrant in range(4):
            k = quadrant * pi / 2
            base = u * (0.057 if quadrant in (0, 3) else -0.057) + v * (0.009 if quadrant < 2 else -0.009)
            for a in seq(k, k + pi / 2, 9):
                row.append(c + n * depth + base + (u * cos(a) + v * sin(a)) * (0.009 + edge))
        return row

    rings = [
        profile(d, e)
        for d, e in [
            (-0.016, -0.005),
            (-0.014, 0),
            (-0.011, 0.004),
            (0.000, 0.004),
            (0.002, 0.0025),
            (0.002, 0.0007),
            (-0.001, -0.0002),
        ]
    ]
    surface("Mirror frame", [[c - 0.023 * n] * 36] + rings, rubber, wrap=True)
    surface("Interior silvering", [profile(0, 0), [c] * 36], glass, wrap=True, smooth=False)
    foot = Vector((0.171, -0.14, 1.218))
    tube("Mirror ball joint", [c - n * 0.021, foot], rubber, 0.007, count=12)
    box("Mirror bracket", foot, (0.046, 0.025, 0.012), rubber, 0.004)
    box("Anti-glare tab", c - v * 0.024 - n * 0.006, (0.019, 0.009, 0.011), rubber, 0.003)


def side_trim(vinyl, rubber, chrome, crown):
    back, front = Z.roof
    lining = material("S30 charcoal headlining", (0.074, 0.071, 0.068), 0, 0.94)
    roof = [[Vector(crown(y, u)) - Vector((0, 0, 0.016 + 0.006*u*u))
             for u in seq(-0.997, 0.997, 27)] for y in seq(back-0.012, front+0.001, 18)]
    surface("Headlining under the roof skin", roof, lining, reverse=True)

    def waist(y):
        wb, wt, belt, roof_height = curve(Z.cabin, y)
        h = 0.073
        return wb*(1-h)+wt*h+0.027*sin(pi*h), belt+(roof_height-0.035-belt)*h

    for side in (-1, 1):
        rail = [Vector(crown(y, side*0.992)) - Vector((side*0.008, 0, 0.021))
                for y in seq(back-0.012, front+0.010, 25)]
        tube("Headlining edge welt", rail, rubber, 0.011)
        rows = []
        for y in seq(Z.quarter-0.008, Z.cabin[-1][0]-0.071, 34):
            w, z = waist(y)
            rows.append([(side*(w-inset), y, z-drop) for inset, drop in
                         [(0.003,0.0), (0.013, -0.002), (0.035,0.0), (0.048,0.009),
                          (0.052,0.028), (0.046,0.063), (0.044,0.247), (0.054,0.303)]])
        surface("Rolled door cap and inner card", rows, vinyl, reverse=side>0)
        for drop, finish, r in [(0.059, chrome, 0.0017), (0.163, vinyl, 0.0028),
                                (0.179, vinyl, 0.0028), (0.195, vinyl, 0.0028)]:
            path = []
            for y in seq(Z.quarter+0.022, 0.31, 24):
                w, z = waist(y)
                path.append((side*(w-0.047), y, z-drop))
            tube("Door card piping", path, finish, r)


def install(vinyl, rubber, mirror, crown, front, hi):
    add_mirror(rubber, mirror)
    satin = material("Black anodized aluminium", (0.059, 0.061, 0.062), 0.48, 0.37)
    chrome = material("Nickel edges", (0.43, 0.42, 0.39), 0.82, 0.31)
    side_trim(vinyl, rubber, chrome, crown)
    dial = material("S30 dial", (0.018, 0.016, 0.014))
    pad = material("Moulded S30 dash", (0.046, 0.048, 0.050), 0, 0.64)
    dashboard(pad, rubber, satin)
    for side in (-1, 1):
        path = [
            Vector(crown(y, side * 0.967)) - Vector((side * 0.009, 0, 0.031))
            for y in seq(front - 0.18, hi - 0.013, 30)
        ]
        tube("Pillar lining", path, vinyl, 0.022, count=14)
    brow = [Vector(crown(front + 0.002, u)) - Vector((0, 0.006, 0.016)) for u in seq(-0.956, 0.956, 36)]
    tube("Header lining", brow, vinyl, 0.014, count=14)
    n = (0, -cos(0.285), sin(0.285))
    # The dial shader uses these centres and radii in body space.
    for i, x in enumerate((-0.096, 0, 0.096, 0.282, 0.424)):
        r, c = (0.037, (x, 0.129, 0.851)) if i < 3 else (0.061, (x, 0.15, 0.874))
        depth = 0.012 if i < 3 else 0.024
        turned(
            "Instrument shade",
            c,
            n,
            [
                (-0.114, 0),
                (-0.114, r),
                (-0.10, r + 0.010),
                (depth - 0.006, r + 0.010),
                (depth, r + 0.008),
                (depth, r + 0.003),
                (depth - 0.002, r + 0.001),
                (-0.002, r - 0.0001),
            ],
            pad,
            64,
        )
        turned(
            "Raised bezel",
            c,
            n,
            [(0.002, r + 0.001), (0.004, r + 0.001), (0.004, r - 0.0005), (0.002, r - 0.0005)],
            chrome,
            64,
        )
        turned("Instrument glass", c, n, [(0, r + 0.001), (0, 0)], dial, 72)
    for x in (-0.55, 0.56):
        c = (x, 0.143, 0.811)
        turned(
            "Eyeball vent",
            c,
            n,
            [(-0.10, 0), (-0.10, 0.039), (0, 0.039), (0.008, 0.036), (0.008, 0.027), (0, 0.027), (0, 0)],
            rubber,
        )
        for z in (-0.013, 0, 0.013):
            box("Air louvre", (x, 0.137 + z * 0.29, 0.811 + z), (0.049, 0.010, 0.003), satin, 0.001)

    c = (0.353, -0.025, 0.858)
    axis = (0, -cos(0.37), sin(0.37))
    turned(
        "Column shroud",
        c,
        axis,
        [(-0.30, 0), (-0.27, 0.034), (-0.10, 0.058), (-0.078, 0.048), (-0.072, 0.034), (-0.017, 0.034)],
        rubber,
    )
    for s in (-1, 1):
        tip = (0.353 + s * 0.129, 0.036, 0.866)
        tube("Switch stalk", [(0.353 + s * 0.031, 0.063, 0.830), tip], satin, 0.006)
        turned(
            "Knurled stalk",
            tip,
            (s, 0, 0),
            [(-0.027, 0.006), (-0.027, 0.011), (0.007, 0.011), (0.010, 0)],
            rubber,
            20,
        )

    before = set(bpy.context.scene.objects)
    origin, normal = (0, 0, 0), (0, -1, 0)
    skin = material("Steering leather", (0.025, 0.019, 0.016), 0, 0.44)
    seam = material("Ochre braid", (0.52, 0.177, 0.025), 0.03, 0.61)
    turned(
        "Bound rim",
        origin,
        normal,
        [(sin(a) * 0.016, 0.161 + cos(a) * 0.014) for a in seq(-pi, pi, 19)],
        skin,
        112,
    )
    thread = material("Flax topstitch", (0.25, 0.22, 0.18), 0, 0.79)
    lace_rim(skin, thread)
    for a in (-0.077, pi + 0.077, 1.5 * pi):
        pressed_spoke(a, satin)
    turned(
        "Horn boss",
        origin,
        normal,
        [(-0.045, 0), (-0.037, 0.046), (0.004, 0.052), (0.008, 0.05), (0.008, 0)],
        satin,
        64,
    )
    turned("Horn bezel", origin, normal, [(0.008, 0.030), (0.015, 0.029), (0.016, 0.026)], chrome)
    turned("Horn button", origin, normal, [(0.013, 0.027), (0.017, 0.025), (0.018, 0)], skin)
    for a in angles(6):
        turned(
            "Boss screw",
            (0.040 * sin(a), -0.008, 0.040 * cos(a)),
            normal,
            [(0, 0.0036), (0.002, 0.0034), (0.002, 0.0014), (0, 0.0014)],
            chrome,
            12,
        )
    tube(
        "Z emblem",
        [(-0.01, -0.018, 0.009), (0.014, -0.018, 0.009), (-0.014, -0.018, -0.009), (0.01, -0.018, -0.009)],
        chrome,
        0.0015,
    )
    for d in (-0.0016, 0, 0.0016):
        tube(
            "Centre index",
            [(d, 0.0161 * sin(a), 0.161 + 0.0141 * cos(a)) for a in angles(36)],
            seam,
            0.0009,
            True,
        )
    rim = pivot("S30Rim", set(bpy.context.scene.objects) - before)
    rim.location, rim.rotation_euler = c, (-0.37, 0, 0)
    before = set(bpy.context.scene.objects)
    glove = material("Suede driving glove", (0.044, 0.037, 0.033), 0, 0.79)
    binding = material("Glove backstay", (0.074, 0.083, 0.097), 0, 0.60)
    for side in (-1, 1):
        add_hand(side, glove, binding, thread)
    grip = pivot("S30Grip", set(bpy.context.scene.objects) - before)
    grip.parent = rim


def dashboard(pad, rubber, satin):
    # The gauge barrels pass through the front face. The crowns taper
    # towards the scuttle so that they stay beneath the sloping windscreen.
    rows = []
    for y, base, lift in [
        (0.210, 0.693, 0),
        (0.165, 0.697, 0),
        (0.139, 0.715, 0),
        (0.137, 0.750, 0.005),
        (0.152, 0.799, 0.018),
        (0.170, 0.830, 0.081),
        (0.186, 0.845, 0.093),
        (0.215, 0.849, 0.092),
        (0.251, 0.845, 0.078),
        (0.286, 0.834, 0.052),
        (0.323, 0.820, 0.024),
        (0.362, 0.805, 0.007),
        (0.397, 0.786, 0.001),
        (0.405, 0.770, 0),
    ]:
        row = []
        for x in seq(-0.713, 0.713, 113):
            pair = exp(-(((x - 0.353) / 0.151) ** 4))
            middle = 0.62 * exp(-((x / 0.143) ** 6))
            edge = (abs(x) / 0.713) ** 4
            width = 1.0 - 0.033 * max(0, (y - 0.245) / 0.16) * edge
            row.append((x * width, y - 0.031 * edge, base + lift * (pair + middle) - 0.026 * edge))

        rows.append(row)
    surface("One piece crash pad", rows, pad)
    for i, side in ((0, -1), (-1, 1)):
        edge = [row[i] for row in rows]
        surface(
            "Crash pad return",
            [
                edge,
                [(x - side * 0.002, y, z - 0.011) for x, y, z in edge],
                [(x - side * 0.011, y, z - 0.027) for x, y, z in edge],
            ],
            pad,
            reverse=side > 0,
        )

    # A recessed seam at the glove compartment, with a folded return on the lower edge.
    door = [
        (-0.48, 0.136, 0.755),
        (-0.47, 0.136, 0.780),
        (-0.19, 0.138, 0.780),
        (-0.184, 0.138, 0.772),
        (-0.186, 0.136, 0.716),
        (-0.46, 0.132, 0.716),
    ]
    tube("Glove box reveal", door, rubber, 0.0016, closed=True)
    for x in (-0.36, 0.35):
        # The demister outlets lie just below the lower windscreen seal.
        row = [
            (x + dx, 0.335 - 0.018 * abs(dx / 0.124), 0.817 + 0.023 * (x > 0) - 0.002 * abs(dx / 0.124))
            for dx in seq(-0.124, 0.124, 21)
        ]
        tube("Demister mouth", row, rubber, 0.0056, count=10)
        tube("Demister lip", [(a, b - 0.004, c + 0.002) for a, b, c in row], satin, 0.0012)


def lace_rim(leather, thread):
    # A running herringbone stitch straddles the folded edges of the hide.
    # Each end dives under the surface. Keep all the short lengths in one mesh.
    def point(a, seam_angle, stand):
        r = 0.161 + (0.014 + stand) * cos(seam_angle)
        return Vector((r * cos(a), (0.016 + stand) * sin(seam_angle), r * sin(a)))

    for seam_angle in (-2.47, -2.18):
        tube(
            "Folded rim edge",
            [point(a, seam_angle, 0.00014) for a in angles(144)],
            leather,
            0.00058,
            closed=True,
            count=7,
        )
    vertices, faces = [], []
    for k in range(120):
        for side in (-1, 1):
            start = len(vertices)
            for i, t in enumerate(seq(0, 1, 5)):
                a = (k + 0.12 + 0.67 * t + 0.28 * (side > 0)) * 2 * pi / 120
                seam_angle = -2.325 + side * (0.175 - 0.350 * t)
                center = point(a, seam_angle, -0.00007 + 0.00095 * sin(pi * t))
                across = Vector((-sin(a), 0, cos(a)))
                radial = Vector((cos(seam_angle) * cos(a), sin(seam_angle), cos(seam_angle) * sin(a)))
                for j, b in enumerate(angles(6)):
                    vertices.append(center + 0.00056 * (across * cos(b) + radial * sin(b)))
                    if i:
                        h = start + i * 6
                        faces.append((h + j, h + (j + 1) % 6, h - 6 + (j + 1) % 6, h - 6 + j))
    mesh("Rim saddle stitching", vertices, faces, thread)


def pressed_spoke(angle, metal):
    # Closed rings around the long punched opening form both cheeks of
    # the dished spoke. Four nested profiles catch the rolled edge.
    axis = Vector((cos(angle), 0, sin(angle)))
    across = Vector((-sin(angle), 0, cos(angle)))
    rows = []
    for u0, u1, w0, w1, depth in [
        (0.067, 0.136, 0.0075, 0.0042, -0.0016),
        (0.066, 0.137, 0.0084, 0.0050, -0.0025),
        (0.038, 0.157, 0.0190, 0.0120, -0.0025),
        (0.037, 0.158, 0.0198, 0.0127, -0.0018),
        (0.037, 0.158, 0.0198, 0.0127, 0.0018),
        (0.038, 0.157, 0.0190, 0.0120, 0.0025),
        (0.066, 0.137, 0.0084, 0.0050, 0.0025),
        (0.067, 0.136, 0.0075, 0.0042, 0.0016),
    ]:
        row = []
        for center, radius, start in [(u1, w1, -pi / 2), (u0, w0, pi / 2)]:
            for a in seq(start, start + pi, 13):
                u = center + radius * cos(a)
                dish = 0.008 * sin(pi * (u - 0.030) / 0.140)
                row.append(u * axis + radius * sin(a) * across + Vector((0, depth + dish, 0)))
        rows.append(row)
    surface("Pierced dished spoke", rows + rows[:1], metal, reverse=True, wrap=True)


# Wrist to metacarpals. Depth and width vary independently of the knuckle line.
HAND = [
    (-0.057, 0.189, -0.063, 0.026, 0.019),
    (-0.041, 0.186, -0.050, 0.031, 0.023),
    (-0.020, 0.185, -0.037, 0.034, 0.024),
    (0.003, 0.180, -0.028, 0.036, 0.025),
    (0.025, 0.172, -0.022, 0.034, 0.024),
    (0.046, 0.165, -0.017, 0.028, 0.021),
    (0.059, 0.159, -0.012, 0.020, 0.016),
    (0.067, 0.155, -0.009, 0.006, 0.007),
]


def back_of_hand(side, z, width):
    x, y, rx, ry = curve(HAND, z)
    return Vector((side * (x + rx * width), y - ry * sqrt(1 - width * width) - 0.0007, z))


def add_hand(s, fabric, binding, thread):
    rows = []
    for z in seq(HAND[0][0], HAND[-1][0], 26):
        x, y, rx, ry = curve(HAND, z)
        rows.append([(s * (x + rx * cos(a)), y + ry * sin(a), z) for a in angles(32)])
    surface("Gloved hand", rows, fabric, reverse=s < 0, wrap=True)
    # Sewn dorsal reinforcement follows the actual palm surface, including
    # its change of pitch towards the wrist.
    panel = []
    for t in seq(0, 1, 61):
        row = []
        for u in seq(-1, 1, 15):
            z = -0.039 + 0.091 * t + 0.008 * (1 - u * u) * t - 0.005 * u * t
            width = (0.69 - 0.24 * t + 0.10 * sin(pi * t)) * u + 0.10
            # Accordion folds flatten at the stitch line and crest over the knuckles.
            fold = 0.0
            for ridge, pitch in [(0.007, 0.008), (0.019, 0.005), (0.030, -0.002), (0.040, -0.007)]:
                fold += exp(-(((z - ridge - pitch * u) / 0.0032) ** 2))
            lift = (0.25 + 0.75 * (1 - u * u)) * (0.0006 + 0.0024 * fold)
            row.append(back_of_hand(s, z, width) - Vector((0, lift, 0)))
        panel.append(row)
    surface("Dorsal leather overlay", panel, binding, reverse=s < 0)
    for edge in (0, -1):
        line = [r[edge] for r in panel]
        tube("Bound panel edge", line, fabric, 0.0013, count=7)
        for k in range(1, len(line) - 3, 4):
            a, b = (
                v + Vector((-s * 0.0006 if edge < 0 else s * 0.0006, -0.0009, 0))
                for v in (line[k], line[k + 2])
            )
            tube("Running stitch", [a, a.lerp(b, 0.86)], thread, 0.00053, count=6)
    for i, size in enumerate((0.0105, 0.0116, 0.0103, 0.0085)):
        z = 0.054 - 0.019 * i
        dx = sqrt(0.161**2 - z * z)
        rows = []
        arc = seq(-1.04, 3.54 - 0.07 * i, 22)
        for j, a in enumerate(arc):
            t = j / (len(arc) - 1)
            center = Vector((s * (dx + 0.023 * cos(a)), 0.023 * sin(a), z - 0.008 * cos(a)))
            radial = Vector((s * cos(a), sin(a), 0))
            taper = 1.0 - 0.13 * t - 0.80 * max(0, (t - 0.89) / 0.11) ** 2
            r = size * taper * (1 + 0.09 * cos(2 * pi * t))
            rows.append(
                [center + radial * (r * cos(b)) + Vector((0, 0, r * 0.85 * sin(b))) for b in angles(16)]
            )
        surface("Articulated finger", rows, fabric, reverse=s > 0, wrap=True)
    # The thumb pad rests on the inside of the rim, clear of the index finger.
    thumb = [
        (0.157, -0.036, 0.009, 0.006),
        (0.150, -0.036, 0.023, 0.015),
        (0.146, -0.033, 0.037, 0.015),
        (0.141, -0.029, 0.052, 0.013),
        (0.137, -0.020, 0.063, 0.012),
        (0.134, -0.008, 0.065, 0.011),
        (0.135, 0.000, 0.063, 0.008),
        (0.135, 0.004, 0.061, 0.002),
    ]
    rows = []
    centers = [Vector((s * x, y, z)) for x, y, z, r in thumb]
    for j, (center, section) in enumerate(zip(centers, thumb)):
        tangent = (centers[min(j + 1, len(centers) - 1)] - centers[max(0, j - 1)]).normalized()
        normal = tangent.cross(Vector((1, 0, 0))).normalized()
        u = normal.cross(tangent)
        rows.append([center + section[-1] * (u * cos(a) + normal * sin(a)) for a in angles(20)])
    surface("Thumb saddle", rows, fabric, wrap=True)
    cuff = (s * 0.186, -0.056, -0.041)
    axis = (s * 0.02, -0.57, -0.82)
    turned(
        "Gauntlet",
        cuff,
        axis,
        [
            (-0.024, 0.030),
            (-0.011, 0.032),
            (0.007, 0.034),
            (0.022, 0.040),
            (0.026, 0.041),
            (0.028, 0.039),
            (0.027, 0.034),
        ],
        fabric,
        40,
    )
    turned("Folded cuff hem", cuff, axis, [(0.017, 0.0395), (0.020, 0.041), (0.023, 0.041)], binding, 40)
