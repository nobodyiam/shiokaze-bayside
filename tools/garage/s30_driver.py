"""The S30 driver's shell, belted suit and two-bone sleeve. Dimensions in metres."""

from math import asin, cos, exp, pi, sin
from pathlib import Path

import bpy
from geometry import angles, curve, material, seq, surface, tube, turned
from mathutils import Vector


# Author in cabin coordinates (right, up, rear), then use the garage Blender axis convention.
def bl(p):
    x, y, z = p
    return (x, -z, y)


def patch(name, rows, mat, **options):
    obj = surface(name, [[bl(p) for p in row] for row in rows], mat, **options)
    # Metre UVs travel with the sleeve through every elbow pose.
    uv = obj.data.uv_layers.new(name="Cloth metres")
    width = len(rows[0])
    along = [0.0]
    around = []
    for j, row in enumerate(rows):
        if j:
            along.append(along[-1] + (Vector(row[width // 2]) - Vector(rows[j - 1][width // 2])).length)
        dist = [0.0]
        for a, b in zip(row, row[1:] + row[:1]):
            dist.append(dist[-1] + (Vector(a) - Vector(b)).length)
        around.append(dist)
    for face in obj.data.polygons:
        crosses = (
            width > 2 and max(i % width for i in face.vertices) - min(i % width for i in face.vertices) > 1
        )
        for loop, index in zip(face.loop_indices, face.vertices):
            j, k = divmod(index, width)
            u = around[j][-1] if crosses and k == 0 else around[j][k]
            uv.data[loop].uv = (u, along[j])
    return obj


def cord(name, line, mat, radius, closed=False):
    return tube(name, [bl(p) for p in line], mat, radius, closed=closed, count=8)


def rivet(name, p, axis, profile, mat):
    return turned(name, bl(p), bl(axis), profile, mat, 32)


def consolidate(name, before):
    parts = [obj for obj in bpy.context.scene.objects if obj.type == "MESH" and obj not in before]
    bpy.ops.object.select_all(action="DESELECT")
    for obj in parts:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    obj = bpy.context.object
    obj.name = name
    return obj


def helmet(shell, gasket, visor, nickel, stripe):
    # Horizontal sections give the chin guard a forward lip and lift the rear hem off the collar.
    plan = [
        (-0.002, 0.063, 0.101, 0.071),
        (0.004, 0.084, 0.126, 0.085),
        (0.012, 0.096, 0.145, 0.099),
        (0.033, 0.102, 0.151, 0.112),
        (0.065, 0.108, 0.148, 0.122),
        (0.102, 0.111, 0.142, 0.129),
        (0.139, 0.108, 0.130, 0.126),
        (0.167, 0.097, 0.108, 0.112),
        (0.190, 0.078, 0.079, 0.094),
        (0.205, 0.051, 0.048, 0.065),
        (0.212, 0.018, 0.017, 0.026),
        (0.213, 0.001, 0.001, 0.002),
    ]

    def hull(a, h, proud=0.0):
        width, front, back = curve(plan, h)
        f = cos(a)
        raised = 0.031 * (1 - f) * 0.5 * max(0, 1 - h / 0.115) ** 2
        return Vector(((width + proud) * sin(a), h + raised, -(front if f >= 0 else back) * f - proud * f))

    patch(
        "Composite shell",
        [[hull(a, h) for a in angles(80)] for h in seq(-0.002, 0.213, 49)],
        shell,
        reverse=True,
        wrap=True,
    )
    for h, width, mat in [(0.007, 0.004, gasket), (0.039, 0.0045, stripe), (0.046, 0.0016, stripe)]:
        patch(
            "Hem and enamel stripes",
            [[hull(a, h + d + 0.006 * cos(a * 2), 0.0007) for a in angles(80)] for d in (0, width)],
            mat,
            reverse=True,
            wrap=True,
        )

    def lens(a, t, edge, proud):
        side = abs(a) / 1.52
        low = 0.076 + 0.011 * side**2 + 0.014 * side**8 - edge
        high = 0.153 - 0.007 * side**2 - 0.027 * side**8 + edge
        return hull(a, low + (high - low) * t, proud + 0.003 * (1 - side * side) * sin(t * pi))

    for name, limit, edge, proud, mat in [
        ("Visor aperture beading", 1.56, 0.0032, 0.0023, gasket),
        ("Smoked wraparound shield", 1.52, 0, 0.0044, visor),
    ]:
        patch(
            name,
            [[lens(a, t, edge, proud) for a in seq(-limit, limit, 72)] for t in seq(0, 1, 18)],
            mat,
            reverse=True,
        )
    cord("Upper visor seal", [lens(a, 1, 0, 0.0048) for a in seq(-1.5, 1.5, 61)], gasket, 0.0017)
    for side in (-1, 1):
        tip = hull(side * 1.48, 0.111, 0.006)
        axis = (side, 0, 0)
        rivet(
            "Pivot socket", tip, axis, [(-0.003, 0.011), (0.002, 0.012), (0.005, 0.010), (0.005, 0)], gasket
        )
        rivet(
            "Quarter-turn fastener",
            tip,
            axis,
            [(0.004, 0.007), (0.0064, 0.006), (0.007, 0.004), (0.007, 0)],
            nickel,
        )
        line = [tip + Vector((side * 0.0071, d, d * 0.38)) for d in (-0.004, 0.004)]
        cord("Fastener recess", line, gasket, 0.0009)
        for k in range(3):
            a = side * (0.16 + 0.12 * k)
            h = 0.056 + 0.002 * k
            vent = [
                hull(a + side * d, h + dy, 0.0013)
                for d, dy in [
                    (-0.026, -0.002),
                    (-0.024, 0.003),
                    (0.019, 0.013),
                    (0.027, 0.012),
                    (0.024, 0.005),
                ]
            ]
            patch("Chin vent", [vent, [sum(vent, Vector()) / len(vent)] * len(vent)], gasket, wrap=True)
            cord("Pressed vent lip", vent, gasket, 0.00085, True)
    # Padded neck roll closes the gap between the helmet and the fireproof collar.
    patch(
        "Neck roll",
        [[Vector((0.060 * sin(a), h, 0.012 - 0.066 * cos(a))) for a in angles(44)] for h in (-0.009, 0.023)],
        gasket,
        reverse=True,
        wrap=True,
    )


def jacket(cloth, panel, web, edge, nickel):
    outline = [
        (-0.366, 0.153, 0.103, 0.102, -0.002),
        (-0.329, 0.172, 0.107, 0.101, -0.004),
        (-0.271, 0.163, 0.096, 0.092, -0.010),
        (-0.200, 0.148, 0.083, 0.081, -0.022),
        (-0.168, 0.164, 0.088, 0.093, -0.019),
        (-0.110, 0.160, 0.087, 0.096, -0.013),
        (-0.064, 0.169, 0.099, 0.099, -0.005),
        (-0.013, 0.178, 0.114, 0.106, 0.000),
        (0.031, 0.189, 0.112, 0.105, 0.003),
        (0.056, 0.190, 0.107, 0.104, 0.005),
        (0.070, 0.173, 0.092, 0.097, 0.009),
        (0.084, 0.113, 0.070, 0.077, 0.016),
        (0.089, 0.066, 0.060, 0.063, 0.024),
    ]

    def jacket_at(a, h, proud=0):
        w, f, b, offset = curve(outline, h)
        x, z = sin(a), cos(a)
        fold = 0.0035 * sin(119 * h + 6 * x) * exp(-(((h + 0.106) / 0.066) ** 2))
        return Vector(((w + proud + fold) * x, h, offset - (f if z > 0 else b) * z - proud * z - fold * z))

    rows = seq(-0.366, 0.089, 50)
    patch("Suit body", [[jacket_at(a, h) for a in angles(64)] for h in rows], cloth, reverse=True, wrap=True)
    for side in (-1, 1):
        patch(
            "Side gusset",
            [[jacket_at(side * a, h, 0.0011) for a in seq(1.09, 2.18, 13)] for h in rows],
            panel,
            reverse=side > 0,
        )
        cord("Flat-felled side seam", [jacket_at(side * 1.09, h, 0.0017) for h in rows], edge, 0.0011)
        cord(
            "Shoulder yoke",
            [jacket_at(side * a, 0.058 + 0.014 * sin(a), 0.0008) for a in seq(0.35, 2.45, 25)],
            panel,
            0.0023,
        )
    patch(
        "Stand collar",
        [
            [
                Vector((0.069 * sin(a), h - 0.014 * max(0, cos(a)), 0.028 - 0.068 * cos(a)))
                for a in seq(0.14, 2 * pi - 0.14, 52)
            ]
            for h in (0.078, 0.104, 0.107)
        ],
        panel,
        reverse=True,
    )
    patch(
        "Covered zip",
        [[jacket_at(a, h, 0.0022) for a in seq(-0.040, 0.036, 5)] for h in rows],
        panel,
        reverse=True,
    )
    cord("Zip teeth", [jacket_at(0.035, h, 0.0034) for h in rows], edge, 0.0011)
    tab = jacket_at(0.0, 0.071, 0.0045)
    cord(
        "Zipper pull",
        [
            tab + Vector((x, y, -0.002))
            for x, y in [(0, 0), (0.004, -0.005), (0.002, -0.014), (-0.002, -0.013)]
        ],
        nickel,
        0.0013,
        True,
    )

    # Webbing bends over the outer shoulder, crosses the chest, and meets the tunnel-side buckle.
    cross = [
        (0.130, 0.052, 0.071),
        (0.136, 0.072, 0.045),
        (0.130, 0.082, 0.014),
        (0.116, 0.073, -0.035),
        (0.096, 0.060, -0.088),
        (0.074, 0.042, -0.106),
        (0.043, 0.011, -0.116),
        (0.004, -0.029, -0.117),
        (-0.039, -0.065, -0.110),
        (-0.077, -0.104, -0.100),
        (-0.115, -0.136, -0.085),
        (-0.145, -0.158, -0.070),
    ]
    lap = [
        (-0.145, -0.158, -0.070),
        (-0.094, -0.176, -0.099),
        (0, -0.178, -0.114),
        (0.090, -0.171, -0.100),
        (0.143, -0.158, -0.082),
        (0.161, -0.146, -0.053),
    ]
    cross = [(x, y - 0.145 * max(0.0, (0.052 - y) / 0.210), z) for x, y, z in cross]
    lap = [(x, y - 0.145, z) for x, y, z in lap]
    for line, diagonal in [(cross, True), (lap, False)]:
        points = [Vector(v) for v in line]
        strips = []
        for i, v in enumerate(points):
            tangent = (points[min(i + 1, len(points) - 1)] - points[max(0, i - 1)]).normalized()
            normal = Vector((0, max(0, 1 - i / 4) * 1.7 if diagonal else 0, -1)).normalized()
            across = tangent.cross(normal).normalized()
            ribbon = []
            for t in (-0.022, -0.018, 0, 0.018, 0.022):
                pt = v + across * t - normal * 0.0018 * (abs(t) / 0.022) ** 2
                if not diagonal or i >= 4:
                    width, _, _, _ = curve(outline, pt.y)
                    angle = asin(max(-0.997, min(0.997, pt.x / width)))
                    pt.z = min(pt.z, jacket_at(angle, pt.y, 0.0032).z)
                ribbon.append(pt)
            strips.append(ribbon)
        patch("Woven three-point belt", strips, web)
        for j in (0, -1):
            cord("Woven selvedge", [r[j] for r in strips], edge, 0.0007)
    rivet(
        "Buckle rivet", (-0.144, -0.303, -0.079), (0, 0, -1), [(0, 0.007), (0.002, 0.006), (0.002, 0)], nickel
    )


def lower_body(cloth, shoe):
    # Fixed pelvis coordinates relative to the seat centre in the shell.
    for side in (-1, 1):
        levels = [
            (0.42, 0.55, 0.097, 0.084),
            (0.34, 0.566, 0.102, 0.090),
            (0.22, 0.585, 0.095, 0.083),
            (0.06, 0.600, 0.075, 0.068),
            (-0.017, 0.588, 0.065, 0.063),
            (-0.050, 0.526, 0.057, 0.063),
            (-0.083, 0.450, 0.051, 0.053),
            (-0.119, 0.394, 0.041, 0.042),
        ]
        rows = []
        for z, y, rx, ry in levels:
            x = side * (0.092 + 0.046 * max(0, min(1, (0.36 - z) / 0.37)))
            rows.append([(x + rx * cos(a), y + ry * sin(a), z) for a in angles(30)])
        patch("Trouser leg", rows, cloth, wrap=True, reverse=True)
        rows = []
        for z, y, rx, ry in [
            (-0.079, 0.394, 0.044, 0.046),
            (-0.119, 0.385, 0.045, 0.052),
            (-0.168, 0.372, 0.047, 0.027),
            (-0.212, 0.376, 0.043, 0.023),
            (-0.227, 0.375, 0.020, 0.016),
        ]:
            rows.append([(side * 0.138 + rx * cos(a), y + ry * sin(a), z) for a in angles(24)])
        patch("Driving shoe", rows, shoe, wrap=True, reverse=True)


def sleeve(cloth, panel, edge):
    # The bind pose runs along cabin +Z. Both segments share the ring at the elbow.
    rings = [
        (-0.040, 0.007, 0.007),
        (-0.031, 0.037, 0.032),
        (-0.016, 0.053, 0.051),
        (0.012, 0.060, 0.058),
        (0.042, 0.057, 0.055),
        (0.087, 0.051, 0.053),
        (0.159, 0.045, 0.048),
        (0.212, 0.039, 0.044),
        (0.249, 0.044, 0.044),
        (0.276, 0.042, 0.042),
        (0.319, 0.046, 0.044),
        (0.370, 0.042, 0.042),
        (0.435, 0.032, 0.036),
        (0.466, 0.031, 0.033),
        (0.497, 0.029, 0.030),
    ]

    def fabric(a, z, proud=0):
        w, h = curve(rings, z)
        folds = exp(-(((z - 0.258) / 0.057) ** 2)) + 0.40 * exp(-(((z - 0.440) / 0.035) ** 2))
        crease = 0.0033 * folds * sin(295 * z + 2.7 * sin(a) + 0.6 * cos(2 * a))
        return Vector(((w + proud + crease) * cos(a), (h + proud + crease) * sin(a), z))

    depth = seq(-0.040, 0.497, 78)
    patch("Shaped sleeve", [[fabric(a, z) for a in angles(30)] for z in depth], cloth, wrap=True)
    patch(
        "Elbow reinforcement",
        [[fabric(a, z, 0.0014) for a in seq(3.43, 5.91, 17)] for z in seq(0.187, 0.310, 29)],
        panel,
    )
    for a in (0.54, 2.60):
        cord("Sleeve seam", [fabric(a, z, 0.0009) for z in depth], edge, 0.00085)


def armature(sleeve_obj):
    bones = bpy.data.armatures.new("Sleeve rig")
    rig = bpy.data.objects.new("SleeveRig", bones)
    bpy.context.scene.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    upper = bones.edit_bones.new("Upper")
    upper.head, upper.tail = bl((0, 0, 0)), bl((0, 0, 0.263))
    lower = bones.edit_bones.new("Forearm")
    lower.head, lower.tail = upper.tail, bl((0, 0, 0.489))
    lower.parent = upper
    lower.use_connect = True
    bpy.ops.object.mode_set(mode="OBJECT")
    sleeve_obj.parent = rig
    mod = sleeve_obj.modifiers.new("Elbow", "ARMATURE")
    mod.object = rig
    top = sleeve_obj.vertex_groups.new(name="Upper")
    fore = sleeve_obj.vertex_groups.new(name="Forearm")
    for vertex in sleeve_obj.data.vertices:
        z = -vertex.co.y
        t = max(0, min(1, (z - 0.224) / 0.077))
        blend = t * t * (3 - 2 * t)
        if blend < 1:
            top.add([vertex.index], 1 - blend, "REPLACE")
        if blend > 0:
            fore.add([vertex.index], blend, "REPLACE")


def build_driver(destination):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    ivory = material("Ivory composite", (0.62, 0.59, 0.51), 0.07, 0.29, 0.24)
    rubber = material("Graphite seal", (0.016, 0.019, 0.022), 0.03, 0.52)
    glass = material("Driver visor", (0.018, 0.028, 0.034), 0.56, 0.13, 0.35)
    metal = material("Parkerized fastener", (0.20, 0.21, 0.21), 0.73, 0.29)
    band = material("Midnight enamel", (0.023, 0.034, 0.052), 0.10, 0.29, 0.18)
    cloth = material("Driver twill", (0.043, 0.053, 0.069), 0, 0.82)
    panel = material("Suit reinforcement", (0.022, 0.031, 0.046), 0, 0.70)
    web = material("Belt webbing", (0.045, 0.054, 0.054), 0, 0.70)
    edge = material("Slate thread", (0.128, 0.142, 0.142), 0, 0.77)
    for name, make, args in [
        ("Helmet", helmet, (ivory, rubber, glass, metal, band)),
        ("Jacket", jacket, (cloth, panel, web, edge, metal)),
        ("Legs", lower_body, (cloth, rubber)),
        ("Sleeve", sleeve, (cloth, panel, edge)),
    ]:
        before = set(bpy.context.scene.objects)
        make(*args)
        part = consolidate(name, before)
        if name == "Sleeve":
            armature(part)
    bpy.ops.export_scene.gltf(filepath=str(destination), export_format="GLB", export_animations=False)


if __name__ == "__main__":
    build_driver(Path(__file__).resolve().parents[2] / "assets/garage/s30-driver.glb")
