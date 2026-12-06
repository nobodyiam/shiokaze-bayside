import bpy, sys, os
from collections import defaultdict
v=next(c for c in bpy.data.collections if 'vehicle' in c.name)
groups=defaultdict(list)
for obj in list(v.objects):
    if obj.type=='MESH':
        key=(obj.parent.name if obj.parent else '', obj.data.materials[0].name)
        groups[key].append(obj)
for (parent,material),objs in groups.items():
    for o in objs:
        bpy.ops.object.select_all(action='DESELECT');o.select_set(True);bpy.context.view_layer.objects.active=o
        bpy.ops.object.convert(target='MESH')
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:o.select_set(True)
    first=objs[0];bpy.context.view_layer.objects.active=first
    if len(objs)>1:bpy.ops.object.join()
    first.name=(parent+' ' if parent else '')+material
bpy.ops.object.select_all(action='DESELECT')
for o in v.objects:o.select_set(True)
print('OPTIMIZED',len(groups),'draw groups')
bpy.ops.export_scene.gltf(filepath=sys.argv[sys.argv.index('--')+1],export_format='GLB',use_selection=True,export_yup=True)
