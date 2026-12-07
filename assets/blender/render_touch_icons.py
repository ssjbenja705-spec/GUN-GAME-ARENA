# render_touch_icons.py — hoja de iconos blancos (fondo transparente) para los botones táctiles.
# Cuadrícula de 4 x 3 celdas de 128 px (512 x 384). Orden de celdas (fila a fila):
#   0 Disparar (bala) · 1 Apuntar (retícula) · 2 Recargar · 3 Cuchillo
#   4 Correr · 5 Agacharse · 6 Saltar · 7 Marcador · 8 Pausa · 9 Granada (reserva)
# Uso: blender -b --factory-startup --python render_touch_icons.py -- <salida.png>
import sys, math, bpy, bmesh

OUT = sys.argv[sys.argv.index("--") + 1]
bpy.ops.wm.read_factory_settings(use_empty=True)
scn = bpy.context.scene

def cell(i):
    c, r = i % 4, i // 4
    return (-3 + 2 * c, 2 - 2 * r)

def poly(i, pts, rot=0.0, scale=1.0, off=(0, 0)):
    cx, cy = cell(i)
    cr, sr = math.cos(rot), math.sin(rot)
    me = bpy.data.meshes.new("p")
    bm = bmesh.new()
    vs = []
    for (x, y) in pts:
        x, y = x * scale + off[0], y * scale + off[1]
        vs.append(bm.verts.new((cx + x * cr - y * sr, cy + x * sr + y * cr, 0)))
    bm.faces.new(vs)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("p", me)
    scn.collection.objects.link(ob)

def rect(i, x0, y0, x1, y1, rot=0.0, off=(0, 0)):
    poly(i, [(x0, y0), (x1, y0), (x1, y1), (x0, y1)], rot, 1.0, off)

def arc(i, r, w, a0, a1, n=64, off=(0, 0)):
    pts_o, pts_i = [], []
    for k in range(n + 1):
        a = a0 + (a1 - a0) * k / n
        pts_o.append((off[0] + math.cos(a) * (r + w / 2), off[1] + math.sin(a) * (r + w / 2)))
        pts_i.append((off[0] + math.cos(a) * (r - w / 2), off[1] + math.sin(a) * (r - w / 2)))
    # anillo en segmentos (cuadriláteros) para evitar polígonos cóncavos
    for k in range(n):
        poly(i, [pts_i[k], pts_o[k], pts_o[k + 1], pts_i[k + 1]])

def disc(i, r, off=(0, 0), n=48):
    poly(i, [(off[0] + math.cos(2 * math.pi * k / n) * r, off[1] + math.sin(2 * math.pi * k / n) * r) for k in range(n)])

def chevron(i, w, h, t, off=(0, 0), down=False):
    # "^" grueso: dos brazos que se unen en la punta (hacia abajo si down)
    s = -1 if down else 1
    top = (off[0], off[1] + h * s)
    for side in (-1, 1):
        base = (off[0] + side * w, off[1] - h * s)
        poly(i, [base, top, (top[0], top[1] - t * 1.5 * s), (base[0] - side * t * 1.1, base[1])])

# 0 · bala
tip = [(0.2 * math.cos(a), 0.18 + 0.52 * math.sin(a)) for a in [math.pi * k / 20 for k in range(21)]]
poly(0, [(0.2, 0.18)] + tip[1:-1] + [(-0.2, 0.18)], rot=-0.6)
poly(0, [(-0.2, 0.1), (0.2, 0.1), (0.2, -0.5), (-0.2, -0.5)], rot=-0.6)
poly(0, [(-0.24, -0.56), (0.24, -0.56), (0.24, -0.7), (-0.24, -0.7)], rot=-0.6)

# 1 · retícula
arc(1, 0.5, 0.08, 0, 2 * math.pi)
for a in range(4):
    r = a * math.pi / 2
    rect(1, 0.22, -0.035, 0.72, 0.035, rot=r)
disc(1, 0.07)

# 2 · recargar (flecha circular)
arc(2, 0.48, 0.13, math.radians(40), math.radians(330))
ax, ay = math.cos(math.radians(40)) * 0.48, math.sin(math.radians(40)) * 0.48
poly(2, [(ax - 0.24, ay + 0.02), (ax + 0.2, ay - 0.06), (ax - 0.02, ay + 0.36)])

# 3 · cuchillo
blade = [(-0.08, -0.05), (0.09, -0.05), (0.1, 0.45), (0.0, 0.78), (-0.08, 0.55)]
poly(3, blade, rot=-0.75)
rect(3, -0.2, -0.12, 0.2, -0.05, rot=-0.75)
rect(3, -0.075, -0.62, 0.075, -0.12, rot=-0.75)

# 4 · correr (doble flecha adelante)
chevron(4, 0.36, 0.22, 0.17, off=(0, 0.2))
chevron(4, 0.36, 0.22, 0.17, off=(0, -0.22))

# 5 · agacharse (flecha abajo sobre el suelo)
chevron(5, 0.4, 0.22, 0.18, off=(0, 0.12), down=True)
rect(5, -0.5, -0.5, 0.5, -0.36)

# 6 · saltar (flecha arriba sobre el suelo)
chevron(6, 0.4, 0.22, 0.18, off=(0, 0.12))
rect(6, -0.5, -0.5, 0.5, -0.36)

# 7 · marcador (lista)
for k in range(3):
    y = 0.36 - k * 0.36
    rect(7, -0.5, y - 0.07, -0.34, y + 0.07)
    rect(7, -0.24, y - 0.07, 0.52, y + 0.07)

# 8 · pausa
rect(8, -0.32, -0.45, -0.1, 0.45)
rect(8, 0.1, -0.45, 0.32, 0.45)

# 9 · granada (reserva)
disc(9, 0.4, off=(0, -0.12))
rect(9, -0.14, 0.22, 0.14, 0.42)
arc(9, 0.14, 0.06, 0, math.pi, off=(0.22, 0.42))

# cámara ortográfica cenital
cam = bpy.data.cameras.new("c")
cam.type = 'ORTHO'
cam.ortho_scale = 8
co = bpy.data.objects.new("c", cam)
co.location = (0, 0, 10)
scn.collection.objects.link(co)
scn.camera = co
scn.render.engine = 'BLENDER_WORKBENCH'
scn.display.shading.light = 'FLAT'
scn.display.shading.color_type = 'SINGLE'
scn.display.shading.single_color = (1, 1, 1)
scn.view_settings.view_transform = 'Standard'
scn.render.film_transparent = True
scn.render.resolution_x = 512
scn.render.resolution_y = 384
scn.render.image_settings.file_format = 'PNG'
scn.render.image_settings.color_mode = 'RGBA'
scn.display.render_aa = '16'
scn.render.filepath = OUT
bpy.ops.render.render(write_still=True)
print("[GG] iconos", OUT)
