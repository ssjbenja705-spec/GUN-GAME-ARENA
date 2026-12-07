# render_earth.py — Tierra de noche cinematográfica para el menú (render de Blender, Cycles).
# Usa la imagen "Earth at Night" de NASA Earth Observatory (dominio público).
# Sombreado emisivo (luces de ciudad ámbar + continentes tenues), atmósfera azul con efecto fresnel,
# fondo transparente. Genera N fotogramas de una vuelta completa: earth_00.png ... earth_NN.png
# Uso: blender -b --factory-startup --python render_earth.py -- <imagen_nasa> <salida> [frames]
import sys, os, math, bpy

args = sys.argv[sys.argv.index("--") + 1:]
SRC, OUT = args[0], args[1]
N = int(args[2]) if len(args) > 2 else 24
os.makedirs(OUT, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
scn = bpy.context.scene
scn.render.engine = 'CYCLES'
scn.cycles.samples = 12
scn.cycles.use_denoising = True
scn.render.film_transparent = True
scn.render.resolution_x = scn.render.resolution_y = 1024
scn.render.image_settings.file_format = 'PNG'
scn.render.image_settings.color_mode = 'RGBA'
scn.view_settings.view_transform = 'AgX'
scn.view_settings.look = 'AgX - Punchy'

img = bpy.data.images.load(SRC)

# planeta
bpy.ops.mesh.primitive_uv_sphere_add(segments=96, ring_count=48, radius=1)
earth = bpy.context.active_object
bpy.ops.object.shade_smooth()
m = bpy.data.materials.new("EarthNight")
m.use_nodes = True
nt = m.node_tree
nt.nodes.clear()
out = nt.nodes.new("ShaderNodeOutputMaterial")
tex = nt.nodes.new("ShaderNodeTexImage"); tex.image = img
# luces de ciudad: emisión ámbar sobre las zonas brillantes; continentes muy tenues
ramp = nt.nodes.new("ShaderNodeValToRGB")
ramp.color_ramp.elements[0].position = 0.18
ramp.color_ramp.elements[1].position = 0.75
mix_col = nt.nodes.new("ShaderNodeMix"); mix_col.data_type = 'RGBA'
mix_col.inputs[6].default_value = (0.0015, 0.002, 0.005, 1)   # A: noche (casi negro)
mix_col.inputs[7].default_value = (1.0, 0.58, 0.18, 1)      # B: ámbar
emis = nt.nodes.new("ShaderNodeEmission"); emis.inputs["Strength"].default_value = 9.0
base = nt.nodes.new("ShaderNodeEmission"); base.inputs["Strength"].default_value = 0.015
add = nt.nodes.new("ShaderNodeAddShader")
nt.links.new(tex.outputs["Color"], ramp.inputs["Fac"])
nt.links.new(ramp.outputs["Color"], mix_col.inputs[0])
nt.links.new(mix_col.outputs[2], emis.inputs["Color"])
nt.links.new(tex.outputs["Color"], base.inputs["Color"])
nt.links.new(emis.outputs[0], add.inputs[0])
nt.links.new(base.outputs[0], add.inputs[1])
diff = nt.nodes.new("ShaderNodeBsdfDiffuse")
# océanos y tierra oscuros (la luz del sol solo marca el lado de día con un tono frío)
dark = nt.nodes.new("ShaderNodeMix"); dark.data_type = 'RGBA'; dark.blend_type = 'MULTIPLY'
dark.inputs[0].default_value = 1.0
dark.inputs[7].default_value = (0.18, 0.2, 0.26, 1)
nt.links.new(tex.outputs["Color"], dark.inputs[6])
nt.links.new(dark.outputs[2], diff.inputs["Color"])
add2 = nt.nodes.new("ShaderNodeAddShader")
nt.links.new(add.outputs[0], add2.inputs[0])
nt.links.new(diff.outputs[0], add2.inputs[1])
nt.links.new(add2.outputs[0], out.inputs["Surface"])
earth.data.materials.append(m)

# atmósfera: esfera algo mayor con emisión azul en el borde (fresnel) y transparente en el centro
bpy.ops.mesh.primitive_uv_sphere_add(segments=96, ring_count=48, radius=1.012)
atmo = bpy.context.active_object
bpy.ops.object.shade_smooth()
a = bpy.data.materials.new("Atmosphere")
a.use_nodes = True
at = a.node_tree
at.nodes.clear()
ao = at.nodes.new("ShaderNodeOutputMaterial")
lw = at.nodes.new("ShaderNodeLayerWeight"); lw.inputs["Blend"].default_value = 0.12
pw = at.nodes.new("ShaderNodeMath"); pw.operation = 'POWER'; pw.inputs[1].default_value = 5.0
ae = at.nodes.new("ShaderNodeEmission"); ae.inputs["Color"].default_value = (0.18, 0.42, 1.0, 1); ae.inputs["Strength"].default_value = 3.2
tr = at.nodes.new("ShaderNodeBsdfTransparent")
mx = at.nodes.new("ShaderNodeMixShader")
at.links.new(lw.outputs["Facing"], pw.inputs[0])
at.links.new(pw.outputs[0], mx.inputs["Fac"])
at.links.new(tr.outputs[0], mx.inputs[1])
at.links.new(ae.outputs[0], mx.inputs[2])
at.links.new(mx.outputs[0], ao.inputs["Surface"])
a.blend_method = 'BLEND' if hasattr(a, "blend_method") else None
atmo.data.materials.append(a)

sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
sun.data.energy = 8.0
sun.data.color = (1.0, 0.92, 0.82)
# sol a contraluz (detrás y a la derecha del planeta): solo ilumina un creciente en el borde
import mathutils
sun.rotation_euler = mathutils.Vector((-0.62, -0.72, -0.15)).to_track_quat('-Z', 'Y').to_euler()
scn.collection.objects.link(sun)

# cámara y encuadre (eje terrestre inclinado 23.5°)
cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
scn.collection.objects.link(cam)
cam.data.lens = 85
cam.location = (0, -7.2, 0.45)
cam.rotation_euler = (math.radians(86), 0, 0)
scn.camera = cam
pivot = bpy.data.objects.new("Pivot", None)
scn.collection.objects.link(pivot)
pivot.rotation_euler = (0, math.radians(23.5), 0)
earth.parent = pivot

ONLY = int(args[3]) if len(args) > 3 else -1   # prueba: renderiza solo ese fotograma
for i in range(N):
    if ONLY >= 0 and i != ONLY:
        continue
    earth.rotation_euler = (0, 0, math.radians(-30 + i * 360 / N))
    scn.render.filepath = os.path.join(OUT, f"earth_{i:02d}.png")
    bpy.ops.render.render(write_still=True)
    print(f"[GG] fotograma {i + 1}/{N}", flush=True)
print("[GG] render terminado")
