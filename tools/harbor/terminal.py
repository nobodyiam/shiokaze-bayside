"""Build the waterfront process plant and bake its static lighting.

Run blender -b -P tools/harbor/terminal.py from the project root.
The lamps occupy the same positions in Blender and the game. UV holds the
two irradiance channels so the runtime can change exposure with the sky.
"""

from math import ceil, cos, pi, sin, sqrt
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

STEEL = (0.34, 0.39, 0.41)
ZINC = (0.63, 0.67, 0.65)
CREAM = (0.71, 0.65, 0.52)
IRON = (0.25, 0.28, 0.31)
OCHRE = (0.63, 0.38, 0.15)
UP = Vector((0, 0, 1))
vertices, faces, normals, colors, lamps = [], [], [], [], []


def vertex(point, normal, color):
    vertices.append(tuple(point))
    normals.append(tuple(normal))
    colors.append(color)
    return len(vertices) - 1


def cylinder(a, b, radius, color, sides=10, step=5, taper=1):
    a, b = Vector(a), Vector(b)
    axis = (b - a).normalized()
    span = (b - a).length
    u = axis.orthogonal().normalized()
    v = axis.cross(u)
    angles = [2 * pi * j / sides for j in range(sides)]
    rays = [u * cos(t) + v * sin(t) for t in angles]
    previous = None
    for s in np.linspace(0, 1, 1 + ceil(span / step)):
        centre = a.lerp(b, s)
        r = (1 + s * (taper - 1)) * radius
        ring = [
            vertex(centre + d * r, (d - axis * (radius * (taper - 1) / span)).normalized(), color)
            for d in rays
        ]
        if previous:
            for j in range(sides):
                faces.append((previous[j - 1], previous[j], ring[j], ring[j - 1]))
        previous = ring
    for p, r, direction in [(a, radius, -1), (b, radius * taper, 1)]:
        faces.append(tuple(vertex(p + d * r, axis * direction, color) for d in rays[::direction]))


def beam(a, b, width, color=STEEL, depth=None):
    a, b = Vector(a), Vector(b)
    axis = (b - a).normalized()
    u = axis.cross(UP).normalized() if abs(axis.z) < 0.99 else Vector((1, 0, 0))
    v = axis.cross(u)
    cross = [
        u * (i * width / 2) + v * (j * (depth or width) / 2)
        for i, j in [(-1, -1), (1, -1), (1, 1), (-1, 1)]
    ]
    for i in range(4):
        edge = (cross[i - 1], cross[i])
        n = (edge[1] - edge[0]).cross(axis).normalized()
        prev = None
        for s in np.linspace(0, 1, 1 + ceil((b - a).length / 5)):
            pair = [vertex(a.lerp(b, s) + d, n, color) for d in edge]
            if prev:
                faces.append(tuple(prev + pair[::-1]))
            prev = pair
    for p, sign in [(a, -1), (b, 1)]:
        faces.append(tuple(vertex(p + d, axis * sign, color) for d in cross[::sign]))


def fixture(base, kind, out=(0, -1, 0)):
    a = Vector(base)
    b = a + UP * 2.1
    c = b + Vector(out) * 0.54
    beam(a, b, 0.11)
    beam(b, c, 0.12)
    beam(c - UP * 0.06, c + UP * 0.12, 0.57, IRON, 0.34)
    lamps.append((c - UP * 0.16, kind))


def column(x, y, r, h, color, levels):
    origin = Vector((x, y, 0))

    def band(z, height, radius, paint, taper=1):
        cylinder(origin + UP * z, origin + UP * (z + height), radius, paint, 20, 1.75, taper)

    band(0, 4.2, r + 0.2, IRON)
    band(4.2, h - 4.2, r, color)
    band(h, r * 0.36, r, color, 0.67)
    band(h + r * 0.36, 0.24 * r, r * 0.67, color, 0.23)
    angles = [2 * pi * i / 10 for i in range(10)]
    radial = [Vector((cos(a), sin(a), 0)) for a in angles]
    for level, height in enumerate(levels):
        band(height, 0.33, r + 1.07, STEEL)
        deck = [origin + UP * (height + 0.33) + ray * (r + 0.95) for ray in radial]
        for j, post in enumerate(deck):
            beam(post, post + UP * 1.16, 0.09, OCHRE)
            beam(post + UP * 1.16, deck[j - 1] + UP * 1.16, 0.10, OCHRE)
        i = 6 + level % 3
        fixture(deck[i], int((x + level) % 3 != 0), radial[i])
        fixture(deck[(i + 4) % 10], 0, radial[(i + 4) % 10])
    # The riser clears the platforms before turning into the top head.
    p = origin + Vector((r + 1.8, 0, 0))
    crown = p + UP * (h + r * 0.55 + 1.55)
    bend = Vector((x, y, crown.z))
    cylinder(p, crown, 0.53, ZINC)
    cylinder(crown, bend, 0.53, ZINC)
    cylinder(bend, (x, y, h), 0.53, ZINC)
    for level in levels:
        cylinder(p + UP * level, p + UP * (level + 0.25), 0.72, IRON)


def gallery(start, end, y, h):
    divisions = ceil((end - start) / 10)
    spots = np.linspace(start, end, divisions + 1)
    floors = [h - 5, h]
    for j, x in enumerate(spots):
        for z in floors:
            beam((x, y - 4, z), (x, y + 4, z), 0.35, STEEL, 0.48)
        for side in (y - 4, y + 4):
            beam((x, side, 0), (x, side, h + 1.7), 0.42)
            if j > 0:
                direction = (-1) ** j
                beam(
                    (spots[j - 1], side, h - 2.5 - direction * 2.5),
                    (x, side, h - 2.5 + direction * 2.5),
                    0.24,
                )
        fixture((x, y - 4, h), int(j % 4 == 0))
    for z in floors:
        for side in (y - 4, y + 4):
            beam((start, side, z), (end, side, z), 0.40, STEEL, 0.52)
        for j in range(5):
            v = y + 1.32 * (j - 2)
            r = [0.32, 0.51, 0.48, 0.26, 0.42][j]
            cylinder((start, v, z + r + 0.25), (end, v, z + r + 0.25), r, [CREAM, ZINC, IRON][j % 3])


def furnace(x, y, h):
    # Boiler house with outdoor flues and open maintenance floors.
    for side in (-1, 1):
        cylinder((x + side * 3, y, 3), (x + side * 3, y, h + 2), 2.55, STEEL, 14, 2)
        for end in (-1, 1):
            beam((x + side * 7, y + end * 5, 0), (x + side * 7, y + end * 5, h + 1.0), 0.40)
    for j, z in enumerate(range(4, h + 1, 6)):
        for side in (-1, 1):
            beam((x - 7, y + side * 5, z), (x + 7, y + side * 5, z), 1.05, IRON, 0.36)
            beam((x - 7, y + side * 5, z + 1.2), (x + 7, y + side * 5, z + 1.2), 0.12, OCHRE)
            beam((x + side * 7, y - 5, z), (x + side * 7, y + 5, z), 0.80, IRON, 0.36)
            if z > 4:
                beam((x + side * 7, y - 5, z), (x + side * 7, y + 5, z - 6), 0.31)
        fixture((x + 4 * (-1) ** j, y - 5, z), 0)
        if z > 4:
            run = (-1) ** j * 4.8
            beam((x + run, y - 5.45, z), (x - run, y - 5.45, z - 6), 1.05, ZINC, 0.28)


def build():
    column(-3, -2, 4.4, 53, ZINC, (14, 24, 31, 43, 51))
    column(11, -15, 2.7, 34, CREAM, (9, 20, 27, 32))
    column(-14, 16, 3.3, 41, STEEL, (11, 19, 28, 39))
    furnace(-13, -18, 28)
    furnace(11, 13, 34)
    gallery(-21, 20, -33, 14)
    gallery(-9, 91, 29, 19)
    furnace(60, 44, 28)
    column(77, 44, 3.7, 38, ZINC, (16, 27, 36))
    column(92, 44, 2.8, 30, CREAM, (11, 21, 28))
    for x in (-19, -16, 17):
        cylinder((x, -30, 10.1), (x, 25, 10.1), 0.43, ZINC)
    for x in (-19, -7, 5):
        cylinder((x, -46, 3.35), (x + 9, -46, 3.35), 2.8, CREAM, 16)
        for dx in (1.5, 7.5):
            beam((x + dx, -46, 0), (x + dx, -46, 1.8), 0.71, IRON, 4.8)


def bake():
    tree = BVHTree.FromPolygons(vertices, faces)
    ambient = []
    directions = []
    # Equal area samples of a sphere, weighted by the receiving cosine.
    for j in range(40):
        z = (j + 0.5) / 20 - 1
        r = sqrt(1 - z * z)
        a = j * pi * (3 - sqrt(5))
        directions.append(Vector((r * cos(a), r * sin(a), z)))
    points = np.array([position for position, _ in lamps])
    light = np.zeros((len(vertices), 2), np.float32)
    for i, vertex in enumerate(vertices):
        n = Vector(normals[i])
        p = Vector(vertex) + n * 0.026
        loss = 0.0
        for ray in directions:
            cosine = n.dot(ray)
            if cosine <= 0:
                continue
            _, _, _, d = tree.ray_cast(p, ray, 9.5)
            if d is not None:
                loss += cosine * (1 - d / 9.5)
        ambient.append(1.0 - min(0.70, loss * 0.079))
        distance = np.sum((points - p) ** 2, axis=1)
        for j in np.argpartition(distance, 6)[:6]:
            lamp, kind = lamps[j]
            ray = (lamp - p).normalized()
            diffuse = max(0, n.dot(ray)) * min(1, max(0, 0.87 + 0.85 * ray.z))
            if diffuse > 0 and tree.ray_cast(p, ray, sqrt(distance[j]))[0] is not None:
                diffuse = 0
            light[i, kind] += (diffuse + 0.048 * ambient[-1]) * 16 / (2 + distance[j])
    return np.array(ambient), np.sqrt(light)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    build()
    ao, light = bake()
    mesh = bpy.data.meshes.new("Pipework")
    mesh.from_pydata(vertices, [], faces)
    mesh.normals_split_custom_set_from_vertices(normals)
    rgba = np.column_stack((np.array(colors) * ao[:, None], np.ones(len(ao))))
    layer = mesh.color_attributes.new("Enamel", "FLOAT_COLOR", "POINT")
    layer.data.foreach_set("color", rgba.astype("f").ravel())
    uv = mesh.uv_layers.new(name="Floods")
    corners = np.empty(len(mesh.loops), np.int32)
    mesh.loops.foreach_get("vertex_index", corners)
    light[:, 1] = 1 - light[:, 1]  # Blender flips V when writing glTF.
    uv.data.foreach_set("uv", light[corners].ravel())
    scene = bpy.context.scene.collection
    scene.objects.link(bpy.data.objects.new("Pipework", mesh))
    for i, (position, kind) in enumerate(lamps):
        anchor = bpy.data.objects.new(("Warm" if kind == 0 else "Cool") + str(i), None)
        anchor.location = position
        scene.objects.link(anchor)
    output = Path(__file__).resolve().parents[2] / "assets/harbor/terminal.glb"
    bpy.ops.export_scene.gltf(
        filepath=str(output),
        export_format="GLB",
        export_materials="NONE",
        export_vertex_color="ACTIVE",
        export_animations=False,
    )


if __name__ == "__main__":
    main()
