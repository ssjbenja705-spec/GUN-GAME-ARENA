# render_hands.py — vista previa de GGHands.glb sobre la empuñadura (para revisar el agarre).
#   blender -b --factory-startup --python render_hands.py -- <GGHands.glb> <salida.png> [variante]
import bpy, sys, math
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
GLB, PNG = argv[0], argv[1]
SHOW = argv[2] if len(argv) > 2 else "HandR_Real"
for o in list(bpy.data.objects):
    bpy.data.objects.remove(o)
bpy.ops.import_scene.gltf(filepath=GLB)
for o in list(bpy.data.objects):
    if o.type == 'MESH' and not (o.name.startswith(SHOW) or (SHOW.startswith("HandR") and o.name.startswith("HandR_Sleeve"))):
        o.hide_render = True
S = 10.0
c = {"HandR_Real": 0.02, "HandL_Fore": 0.0, "HandL_Pistol": -0.02}.get(SHOW, 0.02)
ab = {"HandL_Fore": (0.085, 0.085), "HandL_Pistol": (0.075, 0.1)}.get(SHOW, (0.055, 0.08))
bpy.ops.mesh.primitive_cylinder_add(radius=1.0, depth=0.7 * S, location=(c * S, 0, -0.05 * S))
bpy.context.object.scale = (ab[0] * S, ab[1] * S, 1)
g = bpy.context.object
m = bpy.data.materials.new("grip")
m.diffuse_color = (0.15, 0.15, 0.17, 1)
g.data.materials.append(m)
sc = bpy.context.scene
sc.render.engine = 'BLENDER_WORKBENCH'
sc.display.shading.light = 'STUDIO'
sc.display.shading.color_type = "TEXTURE"
sc.render.resolution_x, sc.render.resolution_y = 900, 600
cam = bpy.data.cameras.new("c")
co = bpy.data.objects.new("c", cam)
sc.collection.objects.link(co)
sc.camera = co
views = {"a": Vector((7, 6, 4)), "b": Vector((-7, 5, 3)), "c": Vector((0.5, 2, 9))}
for k, pos in views.items():
    co.location = pos
    d = (Vector((0, 0, 0)) - pos)
    co.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()
    cam.lens = 35
    sc.render.filepath = PNG.replace(".png", "_" + k + ".png")
    bpy.ops.render.render(write_still=True)
print("[RENDER] ok")
