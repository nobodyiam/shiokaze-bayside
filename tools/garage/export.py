"""Export an edited source, combining static pieces per wheel and body."""

import sys
from pathlib import Path

import bpy


def export_car(file):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in bpy.context.scene.objects:
        if obj.type in {"MESH", "FONT", "CURVE"}:
            obj.select_set(True)
            bpy.context.view_layer.objects.active = obj
    bpy.ops.object.convert(target="MESH")
    pivots = [obj for obj in bpy.context.scene.objects if obj.type == "EMPTY"]
    for parent in [None] + pivots:
        pieces = [
            obj for obj in bpy.context.scene.objects if obj.type == "MESH" and obj.parent == parent
        ]
        if parent is not None and parent.name.startswith("Wheel"):
            caliper = next(obj for obj in pieces if obj.name.startswith("Brake calliper"))
            hardware = [obj for obj in pieces if obj == caliper or obj.name.startswith("Caliper ")]
            pieces = [obj for obj in pieces if obj not in hardware]
            bpy.ops.object.select_all(action="DESELECT")
            for obj in hardware:
                obj.select_set(True)
            bpy.context.view_layer.objects.active = caliper
            if len(hardware) > 1:
                bpy.ops.object.join()
            caliper.name = parent.name + "Caliper"
        if not pieces:
            continue
        bpy.ops.object.select_all(action="DESELECT")
        for obj in pieces:
            obj.select_set(True)
        bpy.context.view_layer.objects.active = pieces[0]
        if len(pieces) > 1:
            bpy.ops.object.join()
        bpy.context.object.name = "Coachwork" if parent is None else parent.name + "Assembly"
    bpy.ops.export_scene.gltf(
        filepath=str(file), export_format="GLB", export_yup=True, export_animations=False
    )


if __name__ == "__main__":
    export_car(Path(sys.argv[sys.argv.index("--") + 1]).resolve())
