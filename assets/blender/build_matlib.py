# build_matlib.py — biblioteca de materiales PBR para Roblox (Blender 5.x, headless).
#   blender -b --factory-startup --python assets/blender/build_matlib.py -- build/blender/props [1k|2k]
# Crea una placa por material de assets/materials/polyhaven/<clave>/ con sus mapas de color, normal
# (OpenGL) y rugosidad, y exporta GGMaterials.glb. Al importarlo con el importador 3D de Studio, Roblox
# sube las texturas; después tools/studio/setup_materials.luau crea con ellas las MaterialVariant
# (MaterialService) que sustituyen a los materiales base de los mapas.
import bpy, os, sys, shutil, tempfile

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = args[0] if args else "build/blender/props"
RES = args[1] if len(args) > 1 else "1k"
LIB = os.path.join("assets", "materials", "polyhaven")
os.makedirs(OUT, exist_ok=True)
# Windows limita las rutas a 260 caracteres y el Python de Blender no admite rutas largas: las texturas se
# copian primero (con el prefijo \?\ de rutas largas) a una carpeta temporal de ruta corta.
LONG = chr(92) * 2 + "?" + chr(92)  # prefijo de rutas largas de Windows
SHORT = os.path.join(tempfile.gettempdir(), "ggmat")
os.makedirs(SHORT, exist_ok=True)
def short_copy(path):
    dst = os.path.join(SHORT, os.path.basename(path))
    shutil.copyfile(LONG + os.path.abspath(path), dst)
    return dst
def long_exists(path):
    return os.path.exists(LONG + os.path.abspath(path))

bpy.ops.wm.read_factory_settings(use_empty=True)
keys = sorted(k for k in os.listdir(LIB) if os.path.isdir(os.path.join(LIB, k)))
n = 0
for i, key in enumerate(keys):
    files = {t: os.path.join(LIB, key, f"{key}_{t}_{RES}.jpg") for t in ("color", "normal", "rough")}
    if not all(long_exists(f) for f in files.values()):
        print("[GGMATLIB] incompleto, se omite:", key)
        continue
    m = bpy.data.materials.new("Mat_" + key)
    m.use_nodes = True
    nt = m.node_tree
    pb = nt.nodes["Principled BSDF"]
    pb.inputs["Metallic"].default_value = 0.0
    def tex(path, non_color):
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = bpy.data.images.load(short_copy(path))
        if non_color:
            t.image.colorspace_settings.name = "Non-Color"
        return t
    nt.links.new(tex(files["color"], False).outputs["Color"], pb.inputs["Base Color"])
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(tex(files["normal"], True).outputs["Color"], nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], pb.inputs["Normal"])
    nt.links.new(tex(files["rough"], True).outputs["Color"], pb.inputs["Roughness"])
    bpy.ops.mesh.primitive_plane_add(size=4, location=(i * 5, 0, 0))
    ob = bpy.context.active_object
    ob.name = ob.data.name = "Mat_" + key
    ob.data.materials.append(m)
    n += 1

bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "GGMaterials.glb"), export_format='GLB', export_image_format='JPEG')
print("[GGMATLIB] OK", n, "materiales ->", os.path.join(OUT, "GGMaterials.glb"))
