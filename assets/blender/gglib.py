# gglib.py — utilidades de modelado para GUN GAME (Blender 5.x, modo headless)
# Cada pieza se crea como objeto de Blender (editable en el .blend) con propiedades de Roblox
# (material, color, transparencia, carpeta, colisión). export_json() convierte la escena a
# coordenadas de Roblox (Y arriba, -Z adelante; 1 unidad de Blender = 1 stud).
import bpy, bmesh, json, math
from mathutils import Matrix, Vector

_meshes = {}
_mats = {}
_xf = [Matrix.Identity(4)]

def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _meshes.clear(); _mats.clear()
    _xf[:] = [Matrix.Identity(4)]

def _mesh(kind):
    if kind in _meshes:
        return _meshes[kind]
    me = bpy.data.meshes.new("GG_" + kind)
    bm = bmesh.new()
    if kind == "Block":
        bmesh.ops.create_cube(bm, size=1.0)
    elif kind == "Wedge":
        # forma de WedgePart de Roblox: cara alta atrás (+Z Roblox = -Y Blender)
        vs = [bm.verts.new(v) for v in [(-.5,-.5,-.5),(.5,-.5,-.5),(.5,.5,-.5),(-.5,.5,-.5),(-.5,-.5,.5),(.5,-.5,.5)]]
        for f in [(0,1,2,3),(0,4,5,1),(3,2,5,4),(0,3,4),(1,5,2)]:
            bm.faces.new([vs[i] for i in f])
    elif kind == "Cylinder":
        # eje a lo largo de X local (igual que Roblox)
        bmesh.ops.create_cone(bm, cap_ends=True, segments=16, radius1=0.5, radius2=0.5, depth=1.0,
                              matrix=Matrix.Rotation(math.radians(90), 4, 'Y'))
    elif kind == "Ball":
        bmesh.ops.create_uvsphere(bm, u_segments=16, v_segments=10, radius=0.5)
    bm.to_mesh(me); bm.free()
    _meshes[kind] = me
    return me

def _mat(color, material):
    key = (tuple(round(c, 3) for c in color), material)
    if key in _mats:
        return _mats[key]
    m = bpy.data.materials.new(f"{material}_{len(_mats)}")
    m.diffuse_color = (color[0], color[1], color[2], 1.0)
    _mats[key] = m
    return m

def rgb(h):
    h = h.lstrip("#")
    if len(h) == 3:
        h = "".join(ch * 2 for ch in h)
    return tuple(int(h[i:i+2], 16) / 255 for i in (0, 2, 4))

PROP_MAX = 7.0  # piezas con huella horizontal <= esto se tratan como mobiliario (no se agrandan)

def set_scale(s):
    """Escala horizontal del mapa: la estructura se agranda s veces en X/Y; la altura no cambia."""
    _xf[0] = Matrix.Diagonal((s, s, 1.0, 1.0))

def push(x=0, y=0, z=0, yaw=0, prop=False):
    """Transformación local (para construir casas/edificios rotados).
    prop=True: el contenido mantiene su tamaño real aunque el mapa esté escalado (coches, palmeras...)."""
    m = _xf[-1] @ Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.radians(yaw), 4, 'Z')
    if prop:
        sx = m.to_3x3().col[0].length
        sy = m.to_3x3().col[1].length
        m = m @ Matrix.Diagonal((1 / sx if sx else 1, 1 / sy if sy else 1, 1.0, 1.0))
    _xf.append(m)

def pop():
    _xf.pop()

# --- objetos con malla detallada (piel de props) ---------------------------------------------
# begin_prop/end_prop marcan las piezas de un objeto (vagón, árbol, coche...). En Roblox, si existe la
# plantilla de malla texturizada del tipo, se coloca en el marcador y estas piezas quedan invisibles
# (conservan su colisión). Sin plantilla, el mapa se ve igual que siempre.
_prop = []
_prop_n = [0]

def begin_prop(kind, x, y, z, yaw=0.0, scale=(1.0, 1.0, 1.0), color="#ffffff"):
    _prop_n[0] += 1
    k = _prop_n[0]
    # marcador: Size = escala de la plantilla en ejes locales de Roblox (X largo, Y alto, Z ancho)
    part("PropMarker", "Block", (x, y, z), (scale[0], scale[2], scale[1]), color, "SmoothPlastic",
         rot=(0, 0, yaw), transp=1.0, collide=False, scale="none", propmark=kind, prop=k)
    _prop.append(k)
    return k

def end_prop():
    _prop.pop()

def _coll(name):
    c = bpy.data.collections.get(name)
    if not c:
        c = bpy.data.collections.new(name)
        bpy.context.scene.collection.children.link(c)
    return c

def part(name, kind, pos, size, color="#808080", mat="SmoothPlastic", rot=(0, 0, 0), folder="Geometry",
         transp=0.0, collide=True, refl=0.0, scale="auto", **extra):
    """pos/size en coordenadas de Blender (Z arriba). rot = grados XYZ locales.
    scale: "force" = la pieza se agranda con el mapa; "none" = mantiene su tamaño;
           "auto" = se agranda solo si su huella horizontal supera PROP_MAX (estructura)."""
    ob = bpy.data.objects.new(name, _mesh(kind))
    R = (Matrix.Rotation(math.radians(rot[2]), 3, 'Z') @ Matrix.Rotation(math.radians(rot[1]), 3, 'Y')
         @ Matrix.Rotation(math.radians(rot[0]), 3, 'X'))
    M = _xf[-1]
    p = M @ Vector(pos)
    M3 = M.to_3x3()
    cols = [M3 @ R.col[i] for i in range(3)]
    grow = scale == "force" or (scale == "auto" and max(size[0], size[1]) > PROP_MAX)
    factors = [c.length if grow else 1.0 for c in cols]
    # base ortonormal (Gram-Schmidt) para evitar cizalla con escala no uniforme
    d0 = cols[0].normalized()
    d1 = (cols[1] - d0 * d0.dot(cols[1])).normalized()
    d2 = d0.cross(d1)
    rotm = Matrix((d0, d1, d2)).transposed()
    ob.matrix_world = Matrix.Translation(p) @ rotm.to_4x4() @ Matrix.Diagonal(
        (size[0] * factors[0], size[1] * factors[1], size[2] * factors[2], 1.0))
    col = rgb(color) if isinstance(color, str) else color
    ob.data.materials.clear() if False else None
    ob.active_material = None
    ob["gg_kind"] = kind; ob["gg_mat"] = mat; ob["gg_color"] = list(col)
    ob["gg_folder"] = folder; ob["gg_transp"] = transp; ob["gg_collide"] = collide; ob["gg_refl"] = refl
    for k, v in extra.items():
        ob["gg_" + k] = v
    if _prop and "gg_prop" not in ob:
        ob["gg_prop"] = _prop[-1]
    ob.color = (col[0], col[1], col[2], 1 - transp)
    _coll(folder).objects.link(ob)
    return ob

# --- atajos -------------------------------------------------------------------------------
def box(x0, y0, z0, x1, y1, z1, color="#808080", mat="SmoothPlastic", name="Box", **kw):
    """Caja alineada a ejes por esquinas (coordenadas locales de la transformación actual)."""
    return part(name, "Block", ((x0+x1)/2, (y0+y1)/2, (z0+z1)/2), (abs(x1-x0), abs(y1-y0), abs(z1-z0)), color, mat, **kw)

def ramp(x0, y0, z0, x1, y1, z1, width, color="#8a8a8a", mat="Concrete", name="Ramp", **kw):
    """Rampa: parte baja en (x0,y0,z0) y alta en (x1,y1,z1)."""
    dx, dy = x1 - x0, y1 - y0
    L = math.hypot(dx, dy)
    yaw = math.degrees(math.atan2(dx, -dy))
    kw.setdefault("scale", "force")
    return part(name, "Wedge", ((x0+x1)/2, (y0+y1)/2, z0 + (z1-z0)/2), (width, L, z1 - z0), color, mat, rot=(0, 0, yaw), **kw)

def stairs(x0, y0, z0, x1, y1, z1, width, color="#7a7a7a", mat="Concrete", steps=None):
    """Escalera visual (peldaños) con rampa invisible encima para un movimiento suave."""
    dx, dy, dz = x1 - x0, y1 - y0, z1 - z0
    n = steps or max(3, int(dz / 1.0))
    L = math.hypot(dx, dy)
    ux, uy = dx / L, dy / L
    yaw = math.degrees(math.atan2(dy, dx))
    for i in range(n):
        t0, t1 = i / n, (i + 1) / n
        cx, cy = x0 + ux * L * (t0 + t1) / 2, y0 + uy * L * (t0 + t1) / 2
        h = dz * t1
        part("Step", "Block", (cx, cy, z0 + h / 2), (L / n + 0.05, width, h), color, mat, rot=(0, 0, yaw), collide=False, scale="force")
    ramp(x0, y0, z0, x1, y1, z1, width, color, mat, name="StairRamp", transp=1.0)

def cyl(x, y, z, length, diameter, color="#808080", mat="Metal", axis="Z", name="Cyl", **kw):
    rot = {"X": (0, 0, 0), "Y": (0, 0, 90), "Z": (0, 90, 0)}[axis]
    return part(name, "Cylinder", (x, y, z), (length, diameter, diameter), color, mat, rot=rot, **kw)

def ball(x, y, z, d, color="#ffffff", mat="SmoothPlastic", name="Ball", **kw):
    return part(name, "Ball", (x, y, z), (d, d, d), color, mat, **kw)

def wall(x0, y0, x1, y1, z0, h, t=1.0, openings=(), color="#cfc6b8", mat="Plaster", name="Wall", **kw):
    """Muro entre dos puntos con huecos [(desde, ancho, abajo, arriba)] medidos a lo largo del muro."""
    dx, dy = x1 - x0, y1 - y0
    L = math.hypot(dx, dy)
    ux, uy = dx / L, dy / L
    yaw = math.degrees(math.atan2(dy, dx))
    def seg(a, b, za, zb):
        if b - a < 0.05 or zb - za < 0.05:
            return
        c = (a + b) / 2
        kw.setdefault("scale", "force")
        part(name, "Block", (x0 + ux * c, y0 + uy * c, z0 + (za + zb) / 2), (b - a, t, zb - za), color, mat, rot=(0, 0, yaw), **kw)
    cuts = sorted(openings)
    pos = 0.0
    for (o, w, ob, ot) in cuts:
        seg(pos, o, 0, h)
        seg(o, o + w, 0, ob)         # antepecho / dintel
        seg(o, o + w, ot, h)
        pos = o + w
    seg(pos, L, 0, h)

def floor_holes(x0, y0, x1, y1, z, t=1.0, holes=(), color="#9a9a9a", mat="Concrete", name="Floor", **kw):
    """Suelo rectangular con huecos rectangulares [(hx0,hy0,hx1,hy1)]."""
    xs = sorted({x0, x1, *[h[0] for h in holes], *[h[2] for h in holes]})
    ys = sorted({y0, y1, *[h[1] for h in holes], *[h[3] for h in holes]})
    for i in range(len(xs) - 1):
        for j in range(len(ys) - 1):
            cx, cy = (xs[i] + xs[i+1]) / 2, (ys[j] + ys[j+1]) / 2
            if any(h[0] <= cx <= h[2] and h[1] <= cy <= h[3] for h in holes):
                continue
            box(xs[i], ys[j], z - t, xs[i+1], ys[j+1], z, color, mat, name=name, scale="force", **kw)

def railing(x0, y0, x1, y1, z, h=3.2, color="#d8d8d8", mat="Metal"):
    dx, dy = x1 - x0, y1 - y0
    L = math.hypot(dx, dy)
    yaw = math.degrees(math.atan2(dy, dx))
    part("Rail", "Block", ((x0+x1)/2, (y0+y1)/2, z + h), (L, 0.3, 0.3), color, mat, rot=(0, 0, yaw), scale="force")
    part("RailGlass", "Block", ((x0+x1)/2, (y0+y1)/2, z + h/2), (L, 0.15, h), "#a8d8ff", "Glass", rot=(0, 0, yaw), transp=0.6, scale="force")

def lamp(x, y, z, color="#ffd9a0", rng=18, bright=1.2, size=0.8, folder="Lights"):
    return part("Lamp", "Ball", (x, y, z), (size, size, size), color, "Neon", folder=folder, collide=False,
                light=True, lrange=rng, lbright=bright, scale="none")

def spawn(x, y, z):
    return part("Spawn", "Block", (x, y, z + 0.5), (4, 4, 1), "#00ff66", "Neon", folder="Spawns", collide=False, transp=0.5, scale="none")

def bounds(x0, y0, z0, x1, y1, z1):
    return box(x0, y0, z0, x1, y1, z1, "#ff0000", "ForceField", name="Bounds", folder="Bounds", transp=1.0, collide=False, scale="force")

def sign(x, y, z, w, h, text, color="#1b1b1b", textcolor="#ffffff", yaw=0, mat="SmoothPlastic", glow=False):
    """Letrero con texto (SurfaceGui en Roblox, cara frontal = -Y local de Blender)."""
    return part("Sign", "Block", (x, y, z), (w, 0.3, h), color, mat, rot=(0, 0, yaw), sign=text, signcolor=textcolor, signglow=glow, scale="none")

def crate(x, y, z, s=4, color="#8a6a3c", mat="WoodPlanks", yaw=0):
    return part("Crate", "Block", (x, y, z + s / 2), (s, s, s), color, mat, rot=(0, 0, yaw), scale="none")

def car(x, y, z, yaw=0, color="#c0392b", style="sedan"):
    push(x, y, z, yaw, prop=True)
    if style == "retro":
        box(-4.5, -2.2, 1.0, 4.5, 2.2, 2.8, color, "SmoothPlastic", name="CarBody")
        box(-2.2, -2.0, 2.8, 2.0, 2.0, 4.4, "#d9f2ff", "Glass", name="CarCabin", transp=0.3)
        for sx in (-1, 1):
            box(-4.8, sx * 2.1 - 0.15, 2.6, -3.0, sx * 2.1 + 0.15, 3.8, color, "SmoothPlastic", name="Fin")
        box(4.4, -1.8, 1.4, 4.7, 1.8, 2.0, "#e8e8e8", "Metal", name="Bumper")
    elif style == "truck":
        box(-6, -2.6, 1.2, 6, 2.6, 3.0, color, "Metal", name="TruckBase")
        box(2.5, -2.4, 3.0, 6, 2.4, 6.6, color, "Metal", name="TruckCab")
        box(-6, -2.6, 3.0, 2.2, 2.6, 4.6, "#555555", "CorrodedMetal", name="TruckBed")
    else:
        box(-4.2, -2.1, 1.0, 4.2, 2.1, 2.8, color, "SmoothPlastic", name="CarBody")
        box(-2.4, -1.9, 2.8, 1.6, 1.9, 4.2, "#2b3a44", "Glass", name="CarCabin", transp=0.2)
    for wx in (-2.8, 2.8):
        for wy in (-2.0, 2.0):
            cyl(wx, wy, 0.9, 0.8, 1.8, "#1b1b1b", "Rubber", axis="Y", name="Wheel", collide=False)
    pop()

def palm(x, y, z, h=14):
    push(x, y, z, 0, prop=True)
    cyl(0, 0, h / 2, h, 1.0, "#7a5a3a", "Wood", axis="Z", name="Trunk")
    for a in range(0, 360, 60):
        part("Leaf", "Block", (math.cos(math.radians(a)) * 2.5, math.sin(math.radians(a)) * 2.5, h),
             (5, 1.4, 0.3), "#3f8a3a", "LeafyGrass", rot=(0, -20, a), collide=False)
    pop()

# --- exportación ---------------------------------------------------------------------------
_P = Matrix(((1, 0, 0), (0, 0, 1), (0, -1, 0)))  # Blender → Roblox

def export_json(path, groups, attrs=None):
    """groups: {"NombreModelo": [colecciones]} ; escribe JSON con piezas en coordenadas de Roblox."""
    bpy.context.view_layer.update()
    out = {}
    for model, colls in groups.items():
        parts = []
        for cname in colls:
            c = bpy.data.collections.get(cname)
            if not c:
                continue
            for ob in c.all_objects:
                if ob.type == 'EMPTY':
                    m = ob.matrix_world
                    p = _P @ m.to_translation()
                    parts.append({"n": ob.name.split(".")[0], "s": "Empty", "f": cname, "p": list(p)})
                    continue
                if "gg_kind" not in ob:
                    continue
                m = ob.matrix_world
                loc, rot, sca = m.decompose()
                R = _P @ rot.to_matrix() @ _P.transposed()
                p = _P @ loc
                size = (abs(sca.x), abs(sca.z), abs(sca.y))
                e = {
                    "n": ob.name.split(".")[0], "s": ob["gg_kind"], "f": ob["gg_folder"],
                    "p": [round(v, 3) for v in p], "z": [round(v, 3) for v in size],
                    "r": [round(R[i][j], 5) for i in range(3) for j in range(3)],
                    "c": [round(v, 4) for v in ob["gg_color"]], "m": ob["gg_mat"],
                    "t": ob["gg_transp"], "cc": bool(ob["gg_collide"]), "rf": ob.get("gg_refl", 0.0),
                }
                for k in ("light", "lrange", "lbright", "sign", "signcolor", "signglow", "prop", "propmark"):
                    if ("gg_" + k) in ob:
                        e[k] = ob["gg_" + k]
                parts.append(e)
        out[model] = {"attrs": (attrs or {}).get(model, {}), "parts": parts}
    with open(path, "w", encoding="utf-8") as f:
        json.dump(out, f)
    return sum(len(v["parts"]) for v in out.values())

def render_preview(path, target, dist, height, res=640):
    """Render rápido con Workbench para documentación / miniaturas."""
    scn = bpy.context.scene
    scn.render.engine = 'BLENDER_WORKBENCH'
    scn.display.shading.color_type = 'OBJECT'
    scn.display.shading.light = 'STUDIO'
    scn.display.shading.show_shadows = True
    scn.render.resolution_x = res
    scn.render.resolution_y = int(res * 9 / 16)
    cam = bpy.data.objects.get("PreviewCam")
    if not cam:
        cam = bpy.data.objects.new("PreviewCam", bpy.data.cameras.new("PreviewCam"))
        scn.collection.objects.link(cam)
    t = Vector(target)
    cam.location = t + Vector((dist * 0.7, -dist * 0.7, height))
    d = t - cam.location
    cam.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()
    cam.data.lens = 28
    cam.data.clip_end = 5000
    scn.camera = cam
    scn.render.filepath = path
    bpy.ops.render.render(write_still=True)


def cover_from_json(map_id, style="crates"):
    """Cobertura propuesta por tools/place_cover.luau (assets/blender/cover/<Id>.json): piezas de 9,2 × 4,6 × 9
    studs en coordenadas de Roblox (x, z; y = suelo). Se construye sin la escala del mapa."""
    import json, os, random
    p = os.path.join(os.path.dirname(os.path.abspath(__file__)), "cover", map_id + ".json")
    if not os.path.isfile(p):
        return 0
    with open(p, encoding="utf-8") as f:
        pts = json.load(f)
    saved = _xf[0]
    _xf[0] = Matrix.Identity(4)
    for c in pts:
        rnd = random.Random(int(c["x"] * 31 + c["z"] * 17))
        push(c["x"], -c["z"], c["g"], c["yaw"])
        if style == "crates":
            s = 4.5
            for i in range(4):
                ox = -(s + 0.2) / 2 + (i % 2) * (s + 0.2)
                oz = (i // 2) * s
                col = rnd.choice(("#8a6a3c", "#7a5a34", "#94733f"))
                part("CoverCrate", "Block", (ox, 0, oz + s / 2), (s, s, s), col, "WoodPlanks", scale="none")
                for e in (-1, 1):  # flejes oscuros en las dos caras largas (mismo detalle que crate_stack)
                    part("CoverBand", "Block", (ox, e * (s / 2 + 0.06), oz + s * 0.5), (s + 0.02, 0.12, 0.45), "#4a3420", "Wood", collide=False, scale="none")
            part("CoverStrap", "Block", (0, 0, s * 2 + 0.05), (s * 2 + 0.3, 0.3, 0.1), "#3a3a36", "Fabric", collide=False, scale="none")
        else:  # "locker": taquilla de cubierta del yate
            part("CoverLocker", "Block", (0, 0, 4.0), (9.2, 4.6, 8.0), "#ece8df", "SmoothPlastic", scale="none")
            part("CoverLockerTop", "Block", (0, 0, 8.15), (9.6, 5.0, 0.3), "#8a6a4a", "Wood", scale="none")
            part("CoverLockerStripe", "Block", (0, 0, 2.0), (9.3, 4.7, 0.4), "#2f5a8a", "SmoothPlastic", collide=False, scale="none")
        pop()
    _xf[0] = saved
    print(f"[GG] {map_id}: {len(pts)} coberturas añadidas")
    return len(pts)
