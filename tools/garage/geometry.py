"""Small mesh primitives for coachwork in metres. X is across, Y forward, Z up."""

from math import cos, pi, sin

import bpy
from mathutils import Vector


def material(name, color, metal=0, rough=0.35, coat=0, glow=0):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*color, 1)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    for socket, value in {
        "Base Color": (*color, 1),
        "Metallic": metal,
        "Roughness": rough,
        "Coat Weight": coat,
        "Coat Roughness": 0.17,
        "Emission Color": (*color, 1),
        "Emission Strength": glow,
    }.items():
        bsdf.inputs[socket].default_value = value
    return mat


def mesh(name, vertices, faces, mat, smooth=True):
    data = bpy.data.meshes.new(name)
    data.from_pydata(vertices, [], faces)
    data.materials.append(mat)
    data.update()
    for polygon in data.polygons:
        polygon.use_smooth = smooth
    obj = bpy.data.objects.new(name, data)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def surface(name, rows, mat, reverse=False, wrap=False, smooth=True):
    n = len(rows[0])
    faces = []
    for j in range(len(rows) - 1):
        for i in range(n if wrap else n - 1):
            a, b = j * n + i, j * n + (i + 1) % n
            quad = (a, b, b + n, a + n)
            faces.append(quad[::-1] if reverse else quad)
    return mesh(name, [p for row in rows for p in row], faces, mat, smooth)


def box(name, p, size, mat, bevel=0.01, rotation=None):
    x, y, z = (v * 0.5 for v in size)
    points = [
        (-x, -y, -z),
        (x, -y, -z),
        (x, y, -z),
        (-x, y, -z),
        (-x, -y, z),
        (x, -y, z),
        (x, y, z),
        (-x, y, z),
    ]
    faces = [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
    obj = mesh(name, points, faces, mat, False)
    obj.location = p
    if rotation:
        obj.rotation_euler = rotation
    if bevel:
        mod = obj.modifiers.new("Radiused corners", "BEVEL")
        mod.width, mod.segments = bevel, 4
        mod = obj.modifiers.new("Face normals", "WEIGHTED_NORMAL")
        mod.keep_sharp = True
    return obj


def tube(name, points, mat, radius, closed=False, count=8):
    """Parallel-transport a small round profile along a polyline."""
    path = [Vector(p) for p in points]
    rows = []
    axis = None
    for i, p in enumerate(path):
        prev = path[(i - 1) % len(path)] if closed or i else p
        after = path[(i + 1) % len(path)] if closed or i + 1 < len(path) else p
        tangent = (after - prev).normalized()
        if axis is None:
            axis = tangent.orthogonal().normalized()
        axis = (axis - tangent * axis.dot(tangent)).normalized()
        normal = tangent.cross(axis)
        rows.append([p + radius * (axis * cos(a) + normal * sin(a)) for a in angles(count)])
    if closed:
        rows.append(rows[0])
    return surface(name, rows, mat, wrap=True)


def angles(n):
    return [2 * pi * i / n for i in range(n)]


def seq(a, b, count):
    return [a + (b - a) * i / (count - 1) for i in range(count)]


def turned(name, center, axis, profile, mat, count=48):
    """Surface of revolution. Profile goes from rear face out and towards the front."""
    axis = Vector(axis).normalized()
    u = axis.orthogonal().normalized()
    v = axis.cross(u)
    c = Vector(center)
    rows = [[c + axis * d + r * (u * cos(a) + v * sin(a)) for a in angles(count)] for d, r in profile]
    return surface(name, rows, mat, wrap=True)


def ellipsoid(name, p, scale, mat, tilt=0):
    rows = []
    for lat in seq(-pi / 2 + 0.002, pi / 2 - 0.002, 18):
        row = []
        for a in angles(36):
            x = scale[0] * cos(lat) * cos(a)
            y = scale[1] * cos(lat) * sin(a)
            z = scale[2] * sin(lat)
            row.append(
                (p[0] + x, p[1] + y * cos(tilt) - z * sin(tilt), p[2] + y * sin(tilt) + z * cos(tilt))
            )
        rows.append(row)
    return surface(name, rows, mat, wrap=True)


def curve(table, v):
    """Shape-preserving cubic interpolation, including flat ends at local extrema."""
    if v <= table[0][0]:
        return table[0][1:]
    if v >= table[-1][0]:
        return table[-1][1:]
    i = next(j for j in range(len(table) - 1) if table[j + 1][0] >= v)
    a, b = table[i : i + 2]
    h = b[0] - a[0]
    t = (v - a[0]) / h

    def slope(j, k):
        u, w = table[max(0, j - 1)], table[min(len(table) - 1, j + 1)]
        if u == table[j] or w == table[j]:
            return (w[k] - u[k]) / (w[0] - u[0])
        d = (table[j][k] - u[k]) / (table[j][0] - u[0])
        e = (w[k] - table[j][k]) / (w[0] - table[j][0])
        return 2 * d * e / (d + e) if d * e > 0 else 0

    return tuple(
        (2 * t**3 - 3 * t * t + 1) * a[k]
        + (t**3 - 2 * t * t + t) * h * slope(i, k)
        + (-2 * t**3 + 3 * t * t) * b[k]
        + (t**3 - t * t) * h * slope(i + 1, k)
        for k in range(1, len(a))
    )
