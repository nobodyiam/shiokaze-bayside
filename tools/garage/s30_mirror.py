"""Sample the rigid S30 flanks seen in its convex fender mirrors, in vehicle coordinates."""

from pathlib import Path
import struct
import zlib
import bpy
from mathutils import Vector

TILE = 256
SPAN = 0.70
REST_EYE = Vector((0.353, 1.110, 0.384))


def blender(p):
    return Vector((p.x, -p.z, p.y))


def vehicle(p):
    return Vector((p.x, p.z, -p.y))


def png(path, width, height, rgba):
    def chunk(tag, content):
        return (
            struct.pack(">I", len(content))
            + tag
            + content
            + struct.pack(">I", zlib.crc32(tag + content))
        )

    lines = b"".join(
        b"\0" + rgba[i * width * 4 : (i + 1) * width * 4] for i in range(height)
    )
    path.write_bytes(
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", struct.pack(">2I5B", width, height, 8, 6, 0, 0, 0))
        + chunk(b"IDAT", zlib.compress(lines, 9))
        + chunk(b"IEND", b"")
    )


def srgb(value):
    return 12.92 * value if value < 0.0031308 else 1.055 * value ** (1 / 2.4) - 0.055


def bake(destination):
    size = 2 * TILE
    pixels = bytearray(size * size * 4)
    graph = bpy.context.evaluated_depsgraph_get()
    scene = bpy.context.scene
    finishes = {}
    counts = {}
    for tile, side in enumerate((-1, 1)):
        axis = Vector((-0.076 if side > 0 else 0.302, 0.105, 1)).normalized()
        silver = Vector((side * 0.718, 0.838, -0.950)) + axis * 0.062
        incident = silver - REST_EYE
        chief = incident.normalized().reflect(axis)
        eye = silver - chief / (1 / incident.length + 2 * 1.44)
        for y in range(TILE):
            for x in range(TILE):
                sx = -chief.x / chief.z + ((x + 0.5) / TILE - 0.5) * SPAN
                sy = chief.y / chief.z + (0.5 - (y + 0.5) / TILE) * SPAN
                ray = Vector((-sx, sy, 1)).normalized()
                start = eye + ray * ((silver.z - eye.z + 0.040) / ray.z)
                ok, pos, normal, face, obj, _ = scene.ray_cast(
                    graph, blender(start), blender(ray), distance=6.0
                )
                if not ok:
                    continue
                geo = obj.evaluated_get(graph)
                mat = geo.material_slots[
                    geo.data.polygons[face].material_index
                ].material
                if mat not in finishes:
                    shader = next(
                        n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"
                    )
                    color = shader.inputs["Base Color"].default_value
                    metallic = shader.inputs["Metallic"].default_value
                    kind = (
                        1
                        if mat.name.endswith(" enamel")
                        else 2
                        if "laminated glass" in mat.name
                        else 3
                        if metallic > 0.52
                        else 4
                    )
                    finishes[mat] = bytes(
                        [round(255 * min(1, srgb(c))) for c in color[:3]] + [kind * 51]
                    )
                counts[mat.name] = counts.get(mat.name, 0) + 1
                n = vehicle(normal).normalized()
                n /= abs(n.x) + abs(n.y) + abs(n.z)
                nx, ny = n.x, n.y
                if n.z < 0:
                    nx = (1 - abs(n.y)) * (1 if n.x >= 0 else -1)
                    ny = (1 - abs(n.x)) * (1 if n.y >= 0 else -1)
                z = max(0.26, vehicle(pos).z - eye.z)
                i = 4 * (y * size + tile * TILE + x)
                pixels[i : i + 4] = bytes(
                    (
                        round(127.5 * (nx + 1)),
                        round(127.5 * (ny + 1)),
                        round(255 * 0.25 / z),
                        255,
                    )
                )
                j = i + 4 * TILE * size
                pixels[j : j + 4] = finishes[mat]
    png(Path(destination), size, size, pixels)
    print("Flanks", sorted(counts.items(), key=lambda item: -item[1])[:12])


if __name__ == "__main__":
    import sys

    bake(sys.argv[-1])
