# build_yacht_skin.py — "piel" detallada del yate MAREA NEGRA (diseño propio).
# Las piezas de colisión siguen siendo las de build_maps.py; esto añade superficies curvas encima:
#   casco con arrufo (la borda sube hacia la proa), abanico y regala con grosor real; franjas azules;
#   cubierta de proa de teca; toldo curvo en popa; faldones redondeados en las cubiertas superiores.
# Coordenadas: las mismas de map_marea() SIN escalar; aquí se aplica MAP_SCALE en X/Y.
# Salida: YachtSkin.fbx (una malla por pieza) + yacht_skin.json (centro/tamaño en Roblox, color, material)
#         + yacht_skin_preview.png
# Uso: blender -b --factory-startup --python build_yacht_skin.py -- <carpeta_salida>
import sys, os, math, json, bpy, bmesh
from mathutils import Vector, Matrix

OUT = sys.argv[sys.argv.index("--") + 1]
os.makedirs(OUT, exist_ok=True)
S = 2.0  # MAP_SCALE de build_maps.py
bpy.ops.wm.read_factory_settings(use_empty=True)
scn = bpy.context.scene

WHITE, NAVY, BLUE, TEAK, GLASS = (0.95, 0.95, 0.93), (0.07, 0.1, 0.17), (0.17, 0.35, 0.7), (0.62, 0.36, 0.2), (0.25, 0.45, 0.6)
pieces = []  # (objeto, color, material, colisión, transparencia)

def smooth(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)

# ------------------------------------------------------------------ casco
X_STERN, X_TIP, X_FULL, B = -81.7, 94.0, 58.0, 18.95

def beam(x):
    if x <= X_FULL:
        return B
    t = min(1.0, (x - X_FULL) / (X_TIP - X_FULL))
    return B * max(0.0, 1 - t ** 1.8) ** 0.55

def sheer(x):
    return 12.2 + 2.6 * max(0.0, (x - 36) / (X_TIP - 36)) ** 2

def flare(z):
    return 1.0 + 0.035 * smooth((z - 1) / 11)

def stations():
    xs, x = [], X_STERN
    while x < X_TIP - 0.01:
        xs.append(x)
        x += 4.0 if x < 40 else 1.6
    xs.append(X_TIP)
    return xs

def W(x, y, z):
    return Vector((x * S, y * S, z))

def shell_band(name, z0f, z1f, nz=3):
    """Banda del costado entre dos alturas (funciones de x), ambos costados, como una sola malla."""
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    xs = stations()
    for side in (-1, 1):
        grid = []
        for x in xs:
            col = []
            z0, z1 = z0f(x), z1f(x)
            for k in range(nz + 1):
                z = z0 + (z1 - z0) * k / nz
                col.append(bm.verts.new(W(x, side * beam(x) * flare(z), z)))
            grid.append(col)
        for i in range(len(xs) - 1):
            for k in range(nz):
                q = [grid[i][k], grid[i + 1][k], grid[i + 1][k + 1], grid[i][k + 1]]
                if side < 0:
                    q.reverse()
                if len({v.co.to_tuple(4) for v in q}) >= 3:
                    bm.faces.new(q)
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.001)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    scn.collection.objects.link(ob)
    return ob

def solidify(ob, t):
    m = ob.modifiers.new("s", 'SOLIDIFY')
    m.thickness = t
    m.offset = -1  # hacia dentro
    m.use_even_offset = True
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.modifier_apply(modifier="s")
    ob.select_set(False)

def bevel_smooth(ob):
    for p in ob.data.polygons:
        p.use_smooth = True

c = lambda v: (lambda x: v)
hull_navy = shell_band("HullNavy", c(-6.0), c(2.0), 3)
hull_w1 = shell_band("HullWhiteA", c(2.0), c(5.2), 2)
hull_s1 = shell_band("HullBlueA", c(5.2), c(5.6), 1)
hull_w2 = shell_band("HullWhiteB", c(5.6), c(8.6), 2)
hull_s2 = shell_band("HullBlueB", c(8.6), c(9.4), 1)
hull_w3 = shell_band("HullWhiteC", c(9.4), sheer, 3)
for ob in (hull_navy, hull_w1, hull_s1, hull_w2, hull_s2, hull_w3):
    solidify(ob, 0.45)
    bevel_smooth(ob)

# espejo de popa (transom) blanco con franja
def quad_obj(name, pts):
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    vs = [bm.verts.new(p) for p in pts]
    bm.faces.new(vs)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    scn.collection.objects.link(ob)
    return ob

transom = quad_obj("Transom", [W(X_STERN - 0.02, -B * flare(z), z) for z in (-6.0,)] +
                   [W(X_STERN - 0.02, B * flare(-1.0), -6.0), W(X_STERN - 0.02, B * flare(12.2), 12.2), W(X_STERN - 0.02, -B * flare(12.2), 12.2)])
solidify(transom, 0.4)

# unir blancos y azules en piezas únicas
def join(objs, name):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    ob.name = name
    ob.data.name = name
    ob.select_set(False)
    return ob

hull_white = join([hull_w1, hull_w2, hull_w3, transom], "YS_HullWhite")
hull_blue = join([hull_s1, hull_s2], "YS_HullBlue")
hull_navy.name = "YS_HullNavy"
pieces += [(hull_white, WHITE, "SmoothPlastic", False, 0), (hull_blue, BLUE, "SmoothPlastic", False, 0),
           (hull_navy, NAVY, "SmoothPlastic", False, 0)]

# ------------------------------------------------------------------ cubierta de proa (teca, con colisión)
def outline_plate(name, x0, x1, z, t, inset):
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    xs = [x for x in stations() if x >= x0] + [X_TIP - 0.5]
    xs = sorted(set([x0] + [x for x in xs if x <= x1]))
    top = [bm.verts.new(W(x, -max(0.3, beam(x) - inset), z)) for x in xs] + \
          [bm.verts.new(W(x, max(0.3, beam(x) - inset), z)) for x in reversed(xs)]
    f = bm.faces.new(top)
    r = bmesh.ops.extrude_face_region(bm, geom=[f])
    vs = [e for e in r["geom"] if isinstance(e, bmesh.types.BMVert)]
    bmesh.ops.translate(bm, verts=vs, vec=(0, 0, -t))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    scn.collection.objects.link(ob)
    return ob

bow_deck = outline_plate("YS_BowDeck", 58.0, X_TIP - 0.5, 11.03, 1.0, 0.5)
pieces.append((bow_deck, TEAK, "WoodPlanks", True, 0))

# ------------------------------------------------------------------ toldo curvo de popa
def canopy(name, x0, x1, hw, z0, rise, nx=10, ny=16):
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    grid = []
    for i in range(nx + 1):
        x = x0 + (x1 - x0) * i / nx
        row = []
        for j in range(ny + 1):
            y = -hw + 2 * hw * j / ny
            z = z0 + 0.06 * (x - x0) + rise * (1 - (y / hw) ** 2)
            row.append(bm.verts.new(W(x, y, z)))
        grid.append(row)
    for i in range(nx):
        for j in range(ny):
            bm.faces.new([grid[i][j], grid[i][j + 1], grid[i + 1][j + 1], grid[i + 1][j]])
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    scn.collection.objects.link(ob)
    solidify(ob, 0.35)
    bevel_smooth(ob)
    return ob

pieces.append((canopy("YS_Canopy", -81.0, -61.5, 14.6, 17.4, 1.3), WHITE, "SmoothPlastic", False, 0))

# ------------------------------------------------------------------ faldones redondeados (cubiertas altas)
def rounded_rect(x0, y0, x1, y1, r, n=6):
    pts = []
    for (cx, cy, a0) in ((x1 - r, y0 + r, -90), (x1 - r, y1 - r, 0), (x0 + r, y1 - r, 90), (x0 + r, y0 + r, 180)):
        for k in range(n + 1):
            a = math.radians(a0 + 90 * k / n)
            pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return pts

def ribbon(name, pts, z0, z1, t=0.3):
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    lo = [bm.verts.new(W(x, y, z0)) for (x, y) in pts]
    hi = [bm.verts.new(W(x, y, z1)) for (x, y) in pts]
    n = len(pts)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new([lo[i], lo[j], hi[j], hi[i]])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    scn.collection.objects.link(ob)
    solidify(ob, t)
    bevel_smooth(ob)
    return ob

def fascia(tag, x0, y0, x1, y1, z, h, r=1.4):
    pts = rounded_rect(x0, y0, x1, y1, r)
    w = ribbon("YS_Fascia" + tag, pts, z, z + h)
    b = ribbon("YS_FasciaBlue" + tag, rounded_rect(x0 - 0.05, y0 - 0.05, x1 + 0.05, y1 + 0.05, r + 0.05), z + h * 0.45, z + h * 0.7, 0.2)
    pieces.append((w, WHITE, "SmoothPlastic", False, 0))
    pieces.append((b, BLUE, "SmoothPlastic", False, 0))

fascia("Upper", -2.6, -17.8, 34.6, 17.8, 20.9, 1.7)     # canto de la cubierta superior (z 21..22)
fascia("Sun", -61.6, -15.6, -38.4, 15.6, 20.9, 1.5)      # solárium sobre los camarotes
fascia("Bridge", 17.0, -10.0, 35.4, 10.0, 29.9, 1.5)     # visera del puente de mando

# ------------------------------------------------------------------ exportar
bpy.context.view_layer.update()
P = Matrix(((1, 0, 0), (0, 0, 1), (0, -1, 0)))
meta = []
for (ob, col, mat, collide, transp) in pieces:
    vs = [ob.matrix_world @ v.co for v in ob.data.vertices]
    mn = Vector((min(v.x for v in vs), min(v.y for v in vs), min(v.z for v in vs)))
    mx = Vector((max(v.x for v in vs), max(v.y for v in vs), max(v.z for v in vs)))
    cen, size = (mn + mx) / 2, mx - mn
    ob.data.transform(Matrix.Translation(-cen))
    ob.location = cen
    rc = P @ cen
    tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    meta.append({"name": ob.name, "center": [round(rc.x, 3), round(rc.y, 3), round(rc.z, 3)],
                 "size": [round(size.x, 3), round(size.z, 3), round(size.y, 3)], "color": [round(v, 3) for v in col],
                 "material": mat, "collide": collide, "transparency": transp, "tris": tris})
    print("[GG]", ob.name, "tris", tris)
with open(os.path.join(OUT, "yacht_skin.json"), "w") as f:
    json.dump(meta, f, indent=1)
bpy.ops.object.select_all(action='SELECT')
bpy.ops.export_scene.fbx(filepath=os.path.join(OUT, "YachtSkin.fbx"), use_selection=True, axis_forward='-Z', axis_up='Y',
                         apply_unit_scale=True, bake_space_transform=True, mesh_smooth_type='FACE')
# vista previa
for (ob, col, mat, collide, transp) in pieces:
    m = bpy.data.materials.new(ob.name)
    m.diffuse_color = (col[0], col[1], col[2], 1)
    ob.data.materials.append(m)
cam = bpy.data.cameras.new("c")
co = bpy.data.objects.new("c", cam)
scn.collection.objects.link(co)
scn.camera = co
co.location = (330, -260, 120)
co.rotation_euler = (Vector((10, 0, 8)) - co.location).to_track_quat('-Z', 'Y').to_euler()
cam.lens = 32
scn.render.engine = 'BLENDER_WORKBENCH'
scn.display.shading.light = 'STUDIO'
scn.display.shading.color_type = 'MATERIAL'
scn.display.shading.show_cavity = True
scn.render.resolution_x, scn.render.resolution_y = 1280, 720
scn.render.filepath = os.path.join(OUT, "yacht_skin_preview.png")
bpy.ops.render.render(write_still=True)
print("[GG] piel del yate:", len(meta), "piezas")
