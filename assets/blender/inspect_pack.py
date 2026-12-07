# inspect_pack.py — importa las armas del paquete CC0 de Quaternius y reporta dimensiones/orientación.
# Uso: blender -b --factory-startup --python inspect_pack.py -- <carpeta_FBX> <salida>
import sys, os, json, bpy
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:]
SRC, OUT = args[0], args[1]
os.makedirs(OUT, exist_ok=True)
names = ["Pistol_1", "SubmachineGun_1", "AssaultRifle_2", "Shotgun_1", "AssaultRifle_1", "Pistol_3", "SniperRifle_2",
         "SubmachineGun_3", "Bullpup_1", "Shotgun_SawedOff", "AssaultRifle2_1", "AssaultRifle_5", "Bullpup_2",
         "SubmachineGun_2", "SniperRifle_1", "SubmachineGun_4", "Shotgun_ShortStock", "Shotgun_2", "AssaultRifle2_2",
         "Bullpup_3", "Revolver_1", "SniperRifle_3", "Revolver_3"]
bpy.ops.wm.read_factory_settings(use_empty=True)
report = {}
for i, n in enumerate(names):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.fbx(filepath=os.path.join(SRC, n + ".fbx"))
    new = [o for o in bpy.data.objects if o not in before and o.type == 'MESH']
    bpy.context.view_layer.update()
    pts = [o.matrix_world @ Vector(c) for o in new for c in o.bound_box]
    mn = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    mx = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    report[n] = {"min": list(mn), "max": list(mx), "objects": len(new), "mats": sorted({s.material.name for o in new for s in o.material_slots if s.material})}
    # colocar en cuadrícula para la hoja de contacto
    off = Vector(((i % 6) * 4 - mn.x, -(i // 6) * 3 - mn.y, -mn.z))
    for o in new:
        o.location += off
with open(os.path.join(OUT, "pack_report.json"), "w") as f:
    json.dump(report, f, indent=1)
scn = bpy.context.scene
scn.render.engine = 'BLENDER_WORKBENCH'
scn.display.shading.color_type = 'MATERIAL'
scn.render.resolution_x, scn.render.resolution_y = 1280, 720
cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
scn.collection.objects.link(cam)
cam.location = (11, -5, 28)
cam.rotation_euler = (0, 0, 0)
cam.data.type = 'ORTHO'
cam.data.ortho_scale = 26
scn.camera = cam
scn.render.filepath = os.path.join(OUT, "pack_sheet.png")
bpy.ops.render.render(write_still=True)
print("[GG] inspeccionadas", len(report))
