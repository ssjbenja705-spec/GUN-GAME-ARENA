# build_earth.py — texturas para el fondo del menú a partir de la imagen "Earth at Night" de la NASA
# (NASA Earth Observatory, dominio público). Genera:
#   earth_night_1024.png  (1024x512, océanos oscuros y luces de ciudad realzadas en tono ámbar)
#   earth_glow.png        (512x512, halo radial de atmósfera con transparencia)
# Uso: blender -b --factory-startup --python build_earth.py -- <imagen_nasa> <salida>
import sys, os, bpy
import numpy as np

args = sys.argv[sys.argv.index("--") + 1:]
SRC, OUT = args[0], args[1]
os.makedirs(OUT, exist_ok=True)

img = bpy.data.images.load(SRC)
img.scale(1024, 512)
px = np.array(img.pixels[:], dtype=np.float32).reshape(512, 1024, 4)
rgb = px[..., :3]
lum = rgb.mean(axis=2, keepdims=True)
lights = np.clip((lum - 0.12) * 2.2, 0, 1)  # solo las zonas iluminadas
amber = np.array([1.0, 0.62, 0.22], dtype=np.float32)
base = rgb * 0.35 + np.array([0.01, 0.015, 0.03], dtype=np.float32)  # continentes tenues, mar oscuro
out = np.clip(base + lights * amber * 1.4, 0, 1)
px[..., :3] = out
px[..., 3] = 1
tex = bpy.data.images.new("earth_night_1024", 1024, 512, alpha=False)
tex.pixels[:] = px.ravel()
tex.filepath_raw = os.path.join(OUT, "earth_night_1024.png")
tex.file_format = 'PNG'
tex.save()

# halo de atmósfera: anillo suave alrededor del borde del planeta
n = 512
y, x = np.mgrid[0:n, 0:n].astype(np.float32)
r = np.sqrt((x - n / 2) ** 2 + (y - n / 2) ** 2) / (n / 2)
ring = np.exp(-((r - 0.78) / 0.11) ** 2)          # borde brillante
inner = np.clip(1 - r / 0.78, 0, 1) ** 3 * 0.15   # leve brillo interior
alpha = np.clip(ring + inner, 0, 1) * (r < 1)
glow = np.zeros((n, n, 4), dtype=np.float32)
glow[..., 0], glow[..., 1], glow[..., 2] = 1.0, 1.0, 1.0
glow[..., 3] = alpha
g = bpy.data.images.new("earth_glow", n, n, alpha=True)
g.pixels[:] = glow.ravel()
g.filepath_raw = os.path.join(OUT, "earth_glow.png")
g.file_format = 'PNG'
g.save()
print("[GG] texturas de la Tierra listas")
