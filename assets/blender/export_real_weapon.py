# export_real_weapon.py — prepara un arma real (BlendSwap, CC0/CC-BY) para Roblox.
# Une las mallas indicadas, la orienta (cañón hacia -Z de Roblox = +Y de Blender), la escala a una
# longitud en studs, y exporta:
#   <out>/<id>.fbx                       malla única (MeshPart)
#   <out>/<id>_color.png / _normal.png / _metal.png / _rough.png  (1024 px, para SurfaceAppearance)
#   <out>/<id>.json                      tamaño final y número de triángulos
# Uso: blender -b <archivo.blend> --python export_real_weapon.py -- <id> <out> <largo_studs> <objetos,separados|*> [eje_largo] [voltear]
#   eje_largo: x|y|z eje del .blend a lo largo del cañón (por defecto el más largo)
#   voltear:   1 si la boca del cañón queda hacia atrás
import bpy, sys, os, json, math, mathutils

a = sys.argv[sys.argv.index("--") + 1:]
WID, OUT, LENGTH, NAMES = a[0], a[1], float(a[2]), a[3]
AXIS = a[4] if len(a) > 4 and a[4] in "xyz" and a[4] else None
FLIP = len(a) > 5 and a[5] == "1"
os.makedirs(OUT, exist_ok=True)

scn = bpy.context.scene
if bpy.context.object and bpy.context.object.mode != 'OBJECT':
    bpy.ops.object.mode_set(mode='OBJECT')
if NAMES == "*":
    objs = [o for o in scn.objects if o.type == 'MESH' and not o.hide_render and not o.name.lower().startswith(("plane", "floor", "ground", "backdrop"))]
else:
    want = NAMES.split(",")
    objs = [bpy.data.objects[n] for n in want]

# imágenes del material principal (antes de unir)
def find_maps(objs):
    maps = {}
    for o in objs:
        for slot in o.material_slots:
            m = slot.material
            if not m or not m.use_nodes:
                continue
            for n in m.node_tree.nodes:
                if n.type != 'TEX_IMAGE' or not n.image:
                    continue
                nm = (n.image.name + " " + n.label).lower()
                key = ("normal" if "normal" in nm else "metal" if "metal" in nm else "rough" if "rough" in nm
                       else None if ("ambient" in nm or "occlusion" in nm or "height" in nm or nm.startswith("ao")) else "color")
                if key and key not in maps:
                    maps[key] = n.image
    return maps

maps = find_maps(objs)

# unir en una sola malla
bpy.ops.object.select_all(action='DESELECT')
for o in objs:
    o.hide_set(False)
    o.select_set(True)
bpy.context.view_layer.objects.active = objs[0]
for o in objs:
    if o.parent and o.parent not in objs:
        mw = o.matrix_world.copy(); o.parent = None; o.matrix_world = mw
bpy.ops.object.make_single_user(object=True, obdata=True)
for o in objs:
    for mod in list(o.modifiers):
        try:
            bpy.context.view_layer.objects.active = o
            bpy.ops.object.modifier_apply(modifier=mod.name)
        except Exception:
            o.modifiers.remove(mod)
bpy.context.view_layer.objects.active = objs[0]
if len(objs) > 1:
    bpy.ops.object.join()
ob = bpy.context.view_layer.objects.active
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

# orientar: eje largo -> +Y (Blender) ; Roblox: -Z adelante tras la conversión del exportador
me = ob.data
co = [v.co.copy() for v in me.vertices]
mn = mathutils.Vector((min(c.x for c in co), min(c.y for c in co), min(c.z for c in co)))
mx = mathutils.Vector((max(c.x for c in co), max(c.y for c in co), max(c.z for c in co)))
d = mx - mn
ax = "xyz".index(AXIS) if AXIS else max(range(3), key=lambda i: d[i])
R = mathutils.Matrix.Identity(4)
if ax == 0:
    R = mathutils.Matrix.Rotation(math.radians(90), 4, 'Z')    # X -> Y
elif ax == 2:
    R = mathutils.Matrix.Rotation(math.radians(-90), 4, 'X')   # Z -> Y
if FLIP:
    R = mathutils.Matrix.Rotation(math.pi, 4, 'Z') @ R
me.transform(R)
me.update()
co = [v.co for v in me.vertices]
mn = mathutils.Vector((min(c.x for c in co), min(c.y for c in co), min(c.z for c in co)))
mx = mathutils.Vector((max(c.x for c in co), max(c.y for c in co), max(c.z for c in co)))
ctr = (mn + mx) / 2
s = LENGTH / (mx.y - mn.y)
me.transform(mathutils.Matrix.Scale(s, 4) @ mathutils.Matrix.Translation(-ctr))
me.update()
ob.location = (0, 0, 0)
size = [(mx[i] - mn[i]) * s for i in range(3)]
tris = sum(len(p.vertices) - 2 for p in me.polygons)
# Roblox admite hasta 20.000 triángulos por MeshPart: reducir si hace falta
if tris > 19000:
    dec = ob.modifiers.new("GGDecimate", 'DECIMATE')
    dec.ratio = 18000 / tris
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.modifier_apply(modifier=dec.name)
    tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)

# texturas a 1024 px
def save(img, path, nonColor=False):
    im = img.copy()
    if im.size[0] > 1024 or im.size[1] > 1024:
        im.scale(min(1024, im.size[0]), min(1024, im.size[1]))
    im.filepath_raw = path
    im.file_format = 'PNG'
    im.save()
saved = {}
for k, img in maps.items():
    p = os.path.join(OUT, f"{WID}_{k}.png")
    try:
        save(img, p)
        saved[k] = os.path.basename(p)
    except Exception as e:
        print("[GG] no se pudo guardar", k, e)

# exportar solo esta malla
bpy.ops.object.select_all(action='DESELECT')
ob.select_set(True)
ob.name = WID
bpy.ops.export_scene.fbx(filepath=os.path.join(OUT, f"{WID}.fbx"), use_selection=True, apply_unit_scale=True,
                         global_scale=1.0, axis_forward='-Z', axis_up='Y', mesh_smooth_type='FACE', path_mode='STRIP', bake_space_transform=True)
info = {"id": WID, "tris": tris, "size_blender_xyz": [round(v, 3) for v in size], "maps": saved}
json.dump(info, open(os.path.join(OUT, f"{WID}.json"), "w"), indent=1)
print("[GG] OK", json.dumps(info))
