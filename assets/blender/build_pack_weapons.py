# build_pack_weapons.py — prepara las armas del paquete CC0 "Ultimate Gun Pack" (Quaternius) para GUN GAME.
# Para cada nivel: importa el FBX, lo orienta (cañón hacia +Y de Blender = adelante en Roblox),
# lo escala, lo separa por material (Roblox: una pieza por color) y calcula Muzzle/Fore/SightY.
# Salida: GunGameWeaponsPack.fbx (todas las piezas, nombre "<Id>__<n>") + pack_weapons.json (metadatos).
# Uso: blender -b --factory-startup --python build_pack_weapons.py -- <carpeta_FBX> <salida>
import sys, os, json, math, bpy, bmesh
from mathutils import Vector, Matrix

args = sys.argv[sys.argv.index("--") + 1:]
SRC, OUT = args[0], args[1]
os.makedirs(OUT, exist_ok=True)
SCALE = 0.62

# nivel → modelo del paquete (PulsoFinal y Cuchillos siguen siendo modelos propios)
MAP = {
    "Chispa": "Pistol_1", "Avispa": "SubmachineGun_1", "Rafaga": "AssaultRifle_2", "Martillo": "Shotgun_1",
    "Tornado": "AssaultRifle_1", "Vibora": "Pistol_3", "Lince": "SniperRifle_2", "Colibri": "SubmachineGun_3",
    "Prisma": "Bullpup_1", "Bisonte": "Shotgun_SawedOff", "Centinela": "AssaultRifle2_1", "Trueno": "AssaultRifle_5",
    "Pulsar": "Bullpup_2", "Mamba": "SubmachineGun_2", "Halcon": "SniperRifle_1", "Zumbido": "SubmachineGun_4",
    "Petardo": "Shotgun_ShortStock", "Rompeolas": "Shotgun_2", "Tridente": "AssaultRifle2_2", "Nebula": "Bullpup_3",
    "Cobalto": "Revolver_1", "Arpon": "SniperRifle_3", "Bengala": "Revolver_3",
}

bpy.ops.wm.read_factory_settings(use_empty=True)
meta = {}
P = Matrix(((1, 0, 0), (0, 0, 1), (0, -1, 0)))  # Blender → Roblox (para los metadatos)

def rbx(v):
    r = P @ v
    return [round(r.x, 4), round(r.y, 4), round(r.z, 4)]

for wid, src in MAP.items():
    before = set(bpy.data.objects)
    bpy.ops.import_scene.fbx(filepath=os.path.join(SRC, src + ".fbx"))
    new = [o for o in bpy.data.objects if o not in before]
    meshes = [o for o in new if o.type == 'MESH']
    for o in new:
        if o.type != 'MESH':
            bpy.data.objects.remove(o)
    bpy.ops.object.select_all(action='DESELECT')
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    # orientar: cañón +X → +Y; escalar; aplicar transformaciones
    ob.matrix_world = Matrix.Rotation(math.radians(90), 4, 'Z') @ Matrix.Diagonal((SCALE, SCALE, SCALE, 1)) @ ob.matrix_world
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    me = ob.data
    vs = [v.co.copy() for v in me.vertices]
    maxy = max(v.y for v in vs)
    miny = min(v.y for v in vs)
    front = [v for v in vs if v.y > maxy - 0.08]
    mz = sum(v.z for v in front) / len(front)
    mx = sum(v.x for v in front) / len(front)
    near = [v for v in vs if abs(v.y) < 0.35]
    sight = max(v.z for v in near) if near else 0.3
    fore_y = maxy * 0.45
    band = [v for v in vs if abs(v.y - fore_y) < 0.15]
    fore_z = min(v.z for v in band) + 0.05 if band else 0
    # separar por material: una pieza por color
    bpy.ops.object.select_all(action='DESELECT')
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.separate(type='MATERIAL')
    bpy.ops.object.mode_set(mode='OBJECT')
    pieces = []
    for i, o in enumerate([o for o in bpy.context.selected_objects if o.type == 'MESH']):
        mat = o.active_material
        col = list(mat.diffuse_color[:3]) if mat else [0.2, 0.2, 0.2]
        if mat and mat.use_nodes:
            bsdf = next((n for n in mat.node_tree.nodes if n.type == 'BSDF_PRINCIPLED'), None)
            if bsdf:
                col = list(bsdf.inputs['Base Color'].default_value[:3])
        name = f"{wid}__{i}"
        o.name = name
        o.data.name = name
        bb = [Vector(c) for c in o.bound_box]
        mn = Vector((min(c.x for c in bb), min(c.y for c in bb), min(c.z for c in bb)))
        mxv = Vector((max(c.x for c in bb), max(c.y for c in bb), max(c.z for c in bb)))
        center = (mn + mxv) / 2
        size = mxv - mn
        nm = (mat.name if mat else "").lower()
        pieces.append({
            "name": name,
            "center": rbx(center),
            "size": [round(size.x, 4), round(size.z, 4), round(size.y, 4)],
            "color": [round(c ** (1 / 2.2), 4) for c in col],  # lineal → sRGB para Roblox
            "metal": "metal" in nm,
            "wood": "wood" in nm,
        })
        # pivote al centro de cada pieza (Roblox coloca MeshParts por su centro); el arma queda montada
        o.data.transform(Matrix.Translation(-center))
        o.location = center
    meta[wid] = {
        "source": src,
        "pieces": pieces,
        "muzzle": rbx(Vector((mx, maxy + 0.02, mz))),
        "fore": rbx(Vector((0, fore_y, fore_z))),
        "sightY": round(sight + 0.05, 4),
        "length": round(maxy - miny, 4),
    }
    # mover el arma lejos para que no se mezclen en el FBX (se recolocan por metadatos)
    for p in pieces:
        bpy.data.objects[p["name"]].location += Vector((0, 0, 0))

with open(os.path.join(OUT, "pack_weapons.json"), "w") as f:
    json.dump(meta, f, indent=1)
bpy.ops.object.select_all(action='SELECT')
bpy.ops.export_scene.fbx(filepath=os.path.join(OUT, "GunGameWeaponsPack.fbx"), use_selection=True,
                         axis_forward='-Z', axis_up='Y', apply_unit_scale=True, bake_space_transform=True,
                         mesh_smooth_type='FACE', add_leaf_bones=False)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "pack_weapons.blend"))
print("[GG] armas del paquete:", len(meta), "piezas:", sum(len(m["pieces"]) for m in meta.values()))
