# build_arsenal.py — prepara armas del paquete "Arsenal" (john95, CC-BY 3.0, BlendSwap 7113) para GUN GAME.
# Para cada nivel: carga las mallas del .blend, las separa en metal / polímero (empuñaduras, cargadores,
# culatas), orienta el arma (cañón hacia +Y de Blender = -Z de Roblox, arriba +Z), la escala, coloca la
# mano (justo detrás y debajo del gatillo) en el origen y calcula Muzzle / Fore / SightY.
# Salida: ArsenalPack.fbx (piezas "<Id>__0" metal, "<Id>__1" polímero) + arsenal.json (mismo formato que
# pack_weapons.json, se convierte con tools/gen_pack_data.luau).
# Uso: blender -b --factory-startup --python build_arsenal.py -- <carpeta_arsenal> <salida> [solo_id]
import sys, os, json, math, bpy
from mathutils import Vector, Matrix

args = sys.argv[sys.argv.index("--") + 1:]
SRC, OUT = args[0], args[1]
ONLY = args[2] if len(args) > 2 else None
os.makedirs(OUT, exist_ok=True)

# nivel → (archivo, largo en studs, giro manual de 180° si la detección falla)
MAP = {
    "Martillo": ("REM 870", 3.4), "Tornado": ("M16", 3.3), "Vibora": ("Glock", 1.15),
    "Lince": ("Mk11 Mod 0", 3.8), "Colibri": ("AK74u", 2.3), "Prisma": ("XM8", 2.9),
    "Centinela": ("G3", 3.5), "Trueno": ("AN-94", 3.4), "Pulsar": ("G36", 3.1),
    "Mamba": ("M16 Mini", 2.5), "Halcon": ("M98B", 4.3), "Zumbido": ("AK-47", 3.3),
    "Petardo": ("RPG-7", 3.6), "Tridente": ("Scar H", 3.2), "Cobalto": ("44MAG", 1.45),
}
FLIP = {}          # id → True para invertir adelante/atrás a mano
UPSIDE = {}        # id → True para darle la vuelta (arriba/abajo) a mano
for a in args[3:]:
    k, v = a.split("=")
    (FLIP if k.startswith("flip:") else UPSIDE)[k.split(":")[1]] = v == "1"

SKIP = ("SLUG", "SHELL", "POINT")
def is_poly(name):
    n = name.upper()
    if "RELEASE" in n:
        return False
    return any(k in n for k in ("GRIP", "STOCK", "BUTT", "REST")) or n.startswith("MAG")

P = Matrix(((1, 0, 0), (0, 0, 1), (0, -1, 0)))  # Blender → Roblox (metadatos)
def rbx(v):
    r = P @ v
    return [round(r.x, 4), round(r.y, 4), round(r.z, 4)]

bpy.ops.wm.read_factory_settings(use_empty=True)
scn = bpy.context.scene
meta = {}

def join(objs, name):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    ob.name = name
    ob.data.name = name
    return ob

for wid, (fname, LENGTH) in MAP.items():
    if ONLY and wid != ONLY:
        continue
    path = os.path.join(SRC, fname + ".blend")
    with bpy.data.libraries.load(path) as (src, dst):
        dst.objects = [n for n in src.objects]
    objs = []
    for o in dst.objects:
        if o is None:
            continue
        if o.type != 'MESH' or any(s in o.name.upper() for s in SKIP):
            continue
        scn.collection.objects.link(o)
        objs.append(o)
    bpy.context.view_layer.update()
    # aplicar transformaciones y modificadores
    for o in objs:
        o.data = o.data.copy()
        o.parent = None
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.convert(target='MESH')
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    trig = next((o for o in objs if "TRIGGER" in o.name.upper()), None)
    tcen = (sum((v.co for v in trig.data.vertices), Vector()) / max(1, len(trig.data.vertices))) if trig else None
    metal = [o for o in objs if not is_poly(o.name)]
    poly = [o for o in objs if is_poly(o.name)]
    pc = None
    if poly:
        vs = [v.co for o in poly for v in o.data.vertices]
        pc = sum(vs, Vector()) / len(vs)
    pieces_objs = [join(metal, wid + "__0")]
    if poly:
        pieces_objs.append(join(poly, wid + "__1"))
    # orientación: eje largo → Y, eje fino → X, el resto → Z
    allv = [v.co.copy() for o in pieces_objs for v in o.data.vertices]
    mn = Vector([min(v[i] for v in allv) for i in range(3)])
    mx = Vector([max(v[i] for v in allv) for i in range(3)])
    d = mx - mn
    L = max(range(3), key=lambda i: d[i])
    W = min((i for i in range(3) if i != L), key=lambda i: d[i])
    U = 3 - L - W
    R = Matrix(((0, 0, 0), (0, 0, 0), (0, 0, 0)))
    R[0][W] = 1; R[1][L] = 1; R[2][U] = 1
    if R.determinant() < 0:
        R[0][W] = -1
    M = R.to_4x4() @ Matrix.Translation(-(mn + mx) / 2)
    def tf(v):
        return M @ v
    for o in pieces_objs:
        o.data.transform(M)
    if tcen is not None:
        tcen = tf(tcen)
    if pc is not None:
        pc = tf(pc)
    allv = [v.co.copy() for o in pieces_objs for v in o.data.vertices]
    maxy = max(v.y for v in allv); miny = min(v.y for v in allv)
    span = maxy - miny
    # arriba/abajo: empuñaduras y cargadores cuelgan por debajo del centro
    up_down = (pc is not None and pc.z > 0) or (pc is None and tcen is not None and tcen.z > 0)
    if UPSIDE.get(wid, False):
        up_down = not up_down
    T = Matrix.Identity(4)
    if up_down:
        T = Matrix.Rotation(math.pi, 4, 'Y') @ T
    # adelante/atrás: el extremo del cañón es el más bajo (menos alto) de los dos
    def height(vs, lo, hi):
        band = [v for v in vs if lo <= v.y <= hi]
        return (max(v.z for v in band) - min(v.z for v in band)) if band else 0
    tmp = [T @ v for v in allv]
    hfront = height(tmp, maxy - 0.12 * span, maxy)
    hback = height(tmp, miny, miny + 0.12 * span)
    flip = hfront > hback
    if FLIP.get(wid, False):
        flip = not flip
    if flip:
        T = Matrix.Rotation(math.pi, 4, 'Z') @ T
    s = LENGTH / span
    T = Matrix.Scale(s, 4) @ T
    for o in pieces_objs:
        o.data.transform(T)
    if tcen is not None:
        tcen = T @ tcen
    vs = [v.co.copy() for o in pieces_objs for v in o.data.vertices]
    maxy = max(v.y for v in vs); miny = min(v.y for v in vs)
    # mano: detrás y debajo del gatillo (o al 30 % desde atrás si no hay gatillo)
    if tcen is not None:
        grip = Vector((0, tcen.y - 0.14, tcen.z - 0.16))
    else:
        grip = Vector((0, miny + 0.3 * (maxy - miny), 0))
    for o in pieces_objs:
        o.data.transform(Matrix.Translation(-grip))
    vs = [v - grip for v in vs]
    maxy -= grip.y; miny -= grip.y
    front = [v for v in vs if v.y > maxy - 0.06]
    mz = sum(v.z for v in front) / len(front)
    pistol = LENGTH < 1.6
    fore_y = 0.25 if pistol else min(maxy * 0.55, 1.6)
    band = [v for v in vs if abs(v.y - fore_y) < 0.12]
    fore_z = (min(v.z for v in band) + 0.05) if band else 0
    near = [v for v in vs if abs(v.y) < 0.5]
    sight = max(v.z for v in near) if near else 0.4
    pieces = []
    for i, o in enumerate(pieces_objs):
        # bound_box no se actualiza tras data.transform: medir sobre los vértices
        bb = [v.co for v in o.data.vertices]
        omn = Vector((min(c.x for c in bb), min(c.y for c in bb), min(c.z for c in bb)))
        omx = Vector((max(c.x for c in bb), max(c.y for c in bb), max(c.z for c in bb)))
        center = (omn + omx) / 2
        size = omx - omn
        is_metal = i == 0
        wood = (not is_metal) and wid == "Zumbido"
        col = [0.20, 0.20, 0.21] if is_metal else ([0.36, 0.2, 0.11] if wood else [0.1, 0.1, 0.105])
        pieces.append({
            "name": o.name, "center": rbx(center),
            "size": [round(size.x, 4), round(size.z, 4), round(size.y, 4)],
            "color": col, "metal": is_metal, "wood": wood,
        })
        o.data.transform(Matrix.Translation(-center))
        o.location = center
    tris = sum(len(p.vertices) - 2 for o in pieces_objs for p in o.data.polygons)
    meta[wid] = {
        "source": "Arsenal/" + fname,
        "pieces": pieces,
        "muzzle": rbx(Vector((0, maxy + 0.02, mz))),
        "fore": rbx(Vector((0, fore_y, fore_z))),
        "sightY": round(sight + 0.05, 4),
        "length": LENGTH, "tris": tris, "flip": flip, "upside": up_down,
    }
    # separar cada arma en el espacio para la vista previa (no afecta a los metadatos)
    k = list(MAP).index(wid)
    for o in pieces_objs:
        o.location += Vector((k * 1.5, 0, 0))
    print("[GG]", wid, fname, "tris", tris, "flip", flip, "upside", up_down)

with open(os.path.join(OUT, "arsenal.json"), "w") as f:
    json.dump(meta, f, indent=1)
bpy.ops.object.select_all(action='SELECT')
for o in list(scn.objects):
    if o.type != 'MESH' or "__" not in o.name:
        o.select_set(False)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "arsenal_preview.blend"))
bpy.ops.export_scene.fbx(filepath=os.path.join(OUT, "ArsenalPack.fbx"), use_selection=True,
                         axis_forward='-Z', axis_up='Y', apply_unit_scale=True, bake_space_transform=True,
                         mesh_smooth_type='FACE')
print("[GG] listo", len(meta))
