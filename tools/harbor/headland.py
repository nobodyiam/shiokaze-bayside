"""Build the breakwater headland from Poly Haven's Coastal Cliff 01 and 04 2K glTF scans.

Run with a source directory containing both unpacked models and an output directory.
Requires numpy, scipy, numba and Pillow. Coordinates in the outputs use Godot metres.
"""
import argparse
import json
import struct
from pathlib import Path

import numpy as np
from numba import njit
from PIL import Image
from scipy import ndimage

WATER = -4.05
MAP_ORIGIN = np.array([-120.0, -250.0])
MAP_SIZE = np.array([260.0, 430.0])


@njit
def raster(points, faces, attributes, width, height):
    """Orthographic frontmost triangle, with pixel-centred barycentric attributes."""
    depth = np.full((height, width), -1e5, np.float32)
    field = np.zeros((height, width, attributes.shape[1]), np.float32)
    for a, b, c in faces:
        ax, ay, az = points[a]
        bx, by, bz = points[b]
        cx, cy, cz = points[c]
        det = (bx-ax)*(cy-ay)-(cx-ax)*(by-ay)
        if abs(det) < 1e-8:
            continue
        for y in range(max(0, int(np.ceil(min(ay, by, cy)))), min(height, int(max(ay, by, cy))+1)):
            for x in range(max(0, int(np.ceil(min(ax, bx, cx)))), min(width, int(max(ax, bx, cx))+1)):
                v = ((x-ax)*(cy-ay)-(cx-ax)*(y-ay))/det
                w = ((bx-ax)*(y-ay)-(x-ax)*(by-ay))/det
                u = 1-v-w
                z = u*az+v*bz+w*cz
                if min(u, v, w) >= 0 and z > depth[y, x]:
                    depth[y, x] = z
                    field[y, x] = u*attributes[a]+v*attributes[b]+w*attributes[c]
    return depth, field


def scan(folder, key, width, height):
    gltf = json.loads((folder/key/(key+'.gltf')).read_text())
    blob = (folder/key/gltf['buffers'][0]['uri']).read_bytes()

    def read(index):
        a = gltf['accessors'][index]
        view = gltf['bufferViews'][a['bufferView']]
        n = {'VEC3': 3, 'VEC2': 2, 'SCALAR': 1}[a['type']]
        dtype = {5126: '<f4', 5125: '<u4', 5123: '<u2'}[a['componentType']]
        return np.frombuffer(blob, dtype, a['count']*n, view.get('byteOffset', 0)+a.get('byteOffset', 0)).reshape(-1, n)

    primitive = gltf['meshes'][0]['primitives'][0]
    pos = read(primitive['attributes']['POSITION'])
    tex = read(primitive['attributes']['TEXCOORD_0'])
    faces = read(primitive['indices']).reshape(-1, 3)
    # Tilt the projection toward the crown to retain bedding ledges and overhangs.
    v = pos[:, 1]-0.64*pos[:, 2]
    xlo, xhi = np.percentile(pos[:, 0], [3, 97])
    vlo, vhi = v.min()-0.1, v.max()+0.1
    proj = np.column_stack(((pos[:, 0]-xlo)/(xhi-xlo)*(width-1), (v-vlo)/(vhi-vlo)*511, pos[:, 2]))
    depth, source_uv = raster(proj, faces, tex, width, 512)
    valid = depth > -100
    near = ndimage.distance_transform_edt(~valid, return_distances=False, return_indices=True)
    lo = ndimage.gaussian_filter1d(np.argmax(valid, axis=0).astype(float), 3)+2
    hi = 509-ndimage.gaussian_filter1d(np.argmax(valid[::-1], axis=0).astype(float), 3)
    rows = np.linspace(lo, hi, height)
    coords = np.array([rows, np.broadcast_to(np.arange(width), rows.shape)])
    def sample(field):
        return ndimage.map_coordinates(field[tuple(near)], coords, order=1, mode='nearest')
    z = sample(depth)
    y = rows/511*(vhi-vlo)+vlo+0.64*z
    uv = np.stack([sample(source_uv[:, :, k]) for k in range(2)])
    original = np.asarray(Image.open(folder/key/'textures'/(key+'_diff_2k.jpg')).convert('RGB'))
    pixels = [uv[1]*(original.shape[0]-1), uv[0]*(original.shape[1]-1)]
    color = np.stack([ndimage.map_coordinates(original[:, :, k], pixels, order=1) for k in range(3)], axis=-1)
    return z, y, color


def unit(v):
    return v / np.maximum(1e-8, np.linalg.norm(v, axis=-1, keepdims=True))


def formation(folder, out, key, name, centre, length, tall, spread, side):
    width, rows = 1537, 289
    z, y, rgb = scan(folder, key, width, rows)
    t = np.linspace(0, 1, width)
    edge = np.sin(np.pi*t)**0.78
    peak = 0.79+0.18*np.cos((t-0.31)*8.3)+0.13*np.sin(16*t+side)
    toe = ndimage.gaussian_filter1d(y[0], 10)
    lift = (y-toe)*tall*edge*peak
    elevation = -6.8+lift
    spine = centre[0]+4.3*np.sin(7*t+side)+2.8*np.sin(14*t)
    span = spread*(0.6+0.4*peak)*edge
    radius = np.maximum(1.0, span + (z-z[-1])*1.75)
    along = centre[1] + (0.5-t)*length
    front = np.stack(np.broadcast_arrays(spine+side*radius, elevation, along), axis=-1)
    back = np.stack(np.broadcast_arrays(spine-side*radius*0.83, elevation, along+3.1*edge), axis=-1)
    # A saddle joins the two scanned brows. It sinks into the sea at both ends.
    cross = np.linspace(0, 1, 97)[:, None, None]
    crown = front[-1]*(1-cross)+back[-1]*cross
    crown[:, :, 1] += np.sin(np.pi*cross[:, :, 0])*(2.9+2.2*np.sin(t*19))*edge
    p = np.concatenate((front, crown[1:-1], back[::-1]), axis=0)
    # Sample alternating strips of the actual upper ledges across the crown.
    cap_rows = rows-1-(11*np.sin(np.pi*cross[:, 0, 0])**2).astype(int)
    color = np.concatenate((rgb, rgb[cap_rows[1:-1]], rgb[::-1]))
    normal = unit(np.cross(np.gradient(p, axis=1), np.gradient(p, axis=0))*side)
    normal = unit(ndimage.gaussian_filter(normal, (0.9, 0.9, 0)))
    Image.fromarray(color).save(out/(name+'-color.jpg'), quality=88, subsampling=0)
    Image.fromarray(np.uint8(np.clip((normal+1)*127.5, 0, 255))).save(out/(name+'-normal.jpg'), quality=90, subsampling=0)
    v = np.unique(np.r_[np.arange(0, len(p), 9), rows-1, rows+95, len(p)-1])
    u = np.arange(0, width, 8)
    xyz = p[np.ix_(v, u)].astype('<f4')
    normals = normal[np.ix_(v, u)].astype('<f4')
    vertex_uv = np.stack(np.meshgrid((u+0.5)/width, (v+0.5)/len(p)), axis=-1)
    ix = np.arange(len(u)*len(v)).reshape(len(v), len(u))
    a, b, c, d = ix[:-1, :-1], ix[:-1, 1:], ix[1:, 1:], ix[1:, :-1]
    triangles = np.stack([a, b, c, a, c, d], axis=-1).reshape(-1, 3)
    if side < 0:
        triangles = triangles[:, ::-1]
    # Windbreaks occupy sheltered pockets in the photographed upper ledges.
    colonies = [(0.23, 0.3, 3), (0.46, 0.48, 5), (0.58, 0.28, 4), (0.77, 0.65, 3)]
    if side < 0:
        colonies = [(0.26, 0.38, 2), (0.55, 0.66, 4), (0.73, 0.41, 2)]
    rng = np.random.default_rng(413 if side>0 else 109)
    roots = []
    for along_crown, across_crown, count in colonies:
        for i in range(count):
            col = round((along_crown+0.023*rng.normal())*(width-1))
            row = round(np.clip(across_crown+0.13*rng.normal(), 0.05, 0.95)*96)+rows-1
            base = p[row, col].copy()
            base[1] -= 0.27
            if all(np.linalg.norm(base[[0,2]]-r[0][[0,2]])>2.7 for r in roots):
                roots.append((base, rng.uniform(3.0, 7.4)))
    write_glb(out/(name+'.glb'), name, xyz, normals, vertex_uv, triangles, roots)
    grey = color[np.ix_(v, u)].mean(axis=-1)/255
    return xyz.reshape(-1, 3), triangles.copy(), grey.ravel()


def write_glb(path, name, xyz, normals, uv, faces, roots):
    blocks = [xyz.tobytes(), normals.tobytes(), uv.astype('<f4').tobytes(), faces.astype('<u2').tobytes()]
    data = b''
    views = []
    for block in blocks:
        views.append(dict(buffer=0, byteOffset=len(data), byteLength=len(block)))
        data += block + bytes((-len(block)) % 4)
    access = [dict(bufferView=i, componentType=5126, count=xyz.size//3, type=k)
              for i, k in enumerate(['VEC3', 'VEC3', 'VEC2'])]
    access[0].update(min=xyz.reshape(-1, 3).min(axis=0).tolist(), max=xyz.reshape(-1, 3).max(axis=0).tolist())
    access.append(dict(bufferView=3, componentType=5123, count=faces.size, type='SCALAR'))
    primitive = dict(attributes=dict(POSITION=0, NORMAL=1, TEXCOORD_0=2), indices=3)
    gltf = dict(asset=dict(version='2.0'), scene=0, scenes=[dict(nodes=[0])], nodes=[dict(name=name, mesh=0)],
                meshes=[dict(primitives=[primitive])], accessors=access, buffers=[dict(byteLength=len(data))], bufferViews=views)
    for number, (base, height) in enumerate(roots):
        gltf['nodes'].append(dict(name=f'WindPine{number:02}', translation=base.tolist(), scale=[height]*3))
    gltf['nodes'][0]['children'] = list(range(1, len(gltf['nodes'])))
    meta = json.dumps(gltf, separators=(',', ':')).encode()
    meta += b' '*((-len(meta)) % 4)
    header = struct.pack('<4sIIII', b'glTF', 2, 28+len(meta)+len(data), len(meta), 0x4E4F534A)
    path.write_bytes(header+meta+struct.pack('<II', len(data), 0x004E4942)+data)


def bake_shoal(models, out):
    size = np.array([384, 576])
    heights = np.full(tuple(size[::-1]), -9., np.float32)
    rock = np.zeros_like(heights)
    for xyz, faces, grey in models:
        uv = (xyz[:, [0, 2]]-MAP_ORIGIN)/MAP_SIZE*size-0.5
        h, tone = raster(np.column_stack((uv, xyz[:, 1])), faces, grey[:, None], *size)
        rock = np.where(h > heights, tone[:, :, 0], rock)
        heights = np.maximum(h, heights)
    land = heights >= WATER
    spacing = (MAP_SIZE/size)[::-1]
    shore = ndimage.distance_transform_edt(~land, sampling=spacing)-ndimage.distance_transform_edt(land, sampling=spacing)
    bank = np.stack(((heights+9)/64, rock, np.clip(shore/32+0.5, 0, 1)), axis=-1)
    Image.fromarray(np.uint8(np.clip(bank*255, 0, 255))).save(out/'headland-shoal.png')


if __name__ == '__main__':
    args = argparse.ArgumentParser(description=__doc__)
    args.add_argument('scans', type=Path)
    args.add_argument('output', type=Path)
    opts = args.parse_args()
    opts.output.mkdir(exist_ok=True, parents=True)
    hills = [
        formation(opts.scans, opts.output, 'coastal_cliff_01', 'seaward-cape', (-60, 33), 248, 4.7, 19, 1),
        formation(opts.scans, opts.output, 'coastal_cliff_04', 'inshore-spur', (74, -130), 164, 3.9, 12, -1),
    ]
    bake_shoal(hills, opts.output)
