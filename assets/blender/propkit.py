# propkit.py — utilidades comunes de los objetos detallados (build_props.py, build_hands.py):
# materiales procedurales originales (óxido, churretes, suciedad, tela...), construcción de mallas con
# bmesh y horneado de color + desgaste + oclusión ambiental a una textura PNG por malla.
import bpy, bmesh, math, random, os, sys
import numpy as np
from mathutils import Vector, Matrix, noise

OUT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "build/blender/props"  # cámbialo con set_out()
RES = int(os.environ.get("GG_PROP_RES", "1024"))
FAST = os.environ.get("GG_PROP_FAST") == "1"

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.engine = 'CYCLES'
scene.cycles.device = 'CPU'
scene.cycles.samples = 8
scene.render.bake.margin = 6

def hexc(h, a=1.0):
    h = h.lstrip("#")
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    # sRGB → lineal (los nodos trabajan en lineal)
    return tuple(((v + 0.055) / 1.055) ** 2.4 if v > 0.04045 else v / 12.92 for v in c) + (a,)

# ------------------------------------------------------------------------------ materiales procedurales
# Cada material define dos salidas: color (lo que se hornea como albedo) y máscara (alfa final):
#   opaco  → máscara 1 en toda la superficie
#   pintura→ máscara = óxido + suciedad (donde vale 0 se verá el color de la pintura del juego)
MATS = {}

def _n(nt, kind, **props):
    n = nt.nodes.new(kind)
    for k, v in props.items():
        setattr(n, k, v)
    return n

def _mix(nt, fac, a, b, blend='MIX'):
    m = _n(nt, "ShaderNodeMix", data_type='RGBA', blend_type=blend)
    if isinstance(fac, (int, float)):
        m.inputs[0].default_value = fac
    else:
        nt.links.new(fac, m.inputs[0])
    for idx, v in ((6, a), (7, b)):
        if isinstance(v, tuple):
            m.inputs[idx].default_value = v
        else:
            nt.links.new(v, m.inputs[idx])
    return m.outputs[2]

def _noise(nt, vec, scale, detail=6.0, rough=0.55, dist=0.0):
    t = _n(nt, "ShaderNodeTexNoise")
    t.inputs["Scale"].default_value = scale
    t.inputs["Detail"].default_value = detail
    t.inputs["Roughness"].default_value = rough
    if "Distortion" in t.inputs:
        t.inputs["Distortion"].default_value = dist
    nt.links.new(vec, t.inputs["Vector"])
    return t.outputs["Fac"]

def _ramp(nt, fac, stops):
    r = _n(nt, "ShaderNodeValToRGB")
    els = r.color_ramp.elements
    while len(els) > 2:
        els.remove(els[-1])
    for i, (pos, col) in enumerate(stops):
        e = els[i] if i < 2 else els.new(pos)
        e.position = pos
        e.color = col if len(col) == 4 else col + (1,)
    nt.links.new(fac, r.inputs[0])
    return r.outputs[0]

def _vec(nt, sx=1, sy=1, sz=1):
    tc = _n(nt, "ShaderNodeTexCoord")
    mp = _n(nt, "ShaderNodeMapping")
    mp.inputs["Scale"].default_value = (sx, sy, sz)
    nt.links.new(tc.outputs["Object"], mp.inputs["Vector"])
    return mp.outputs["Vector"]

def _z(nt):
    tc = _n(nt, "ShaderNodeTexCoord")
    sp = _n(nt, "ShaderNodeSeparateXYZ")
    nt.links.new(tc.outputs["Object"], sp.inputs[0])
    return sp.outputs["Z"]

def _maprange(nt, v, a, b, c=0.0, d=1.0):
    m = _n(nt, "ShaderNodeMapRange")
    m.clamp = True
    nt.links.new(v, m.inputs["Value"])
    m.inputs["From Min"].default_value = a
    m.inputs["From Max"].default_value = b
    m.inputs["To Min"].default_value = c
    m.inputs["To Max"].default_value = d
    return m.outputs["Result"]

def _math(nt, op, a, b=None, clamp=True):
    m = _n(nt, "ShaderNodeMath", operation=op, use_clamp=clamp)
    for i, v in enumerate((a, b)):
        if v is None:
            continue
        if isinstance(v, (int, float)):
            m.inputs[i].default_value = v
        else:
            nt.links.new(v, m.inputs[i])
    return m.outputs[0]

def material(name, kind, base="#808080", rust=0.0, dirt=0.0, streak=0.0, ztop=10.0, var=0.15, accent=None):
    """kind: 'opaque' (color propio) o 'paint' (alfa = desgaste, color de pintura en el juego)."""
    if name in MATS:
        return MATS[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = _n(nt, "ShaderNodeOutputMaterial")
    v = _vec(nt)
    z = _z(nt)
    # variación de tono de la base (manchas grandes + grano fino)
    big = _noise(nt, _vec(nt, 0.35, 0.35, 0.35), 2.0, 4, 0.5)
    fine = _noise(nt, v, 9.0, 8, 0.7)
    basec = hexc(base)
    dark = tuple(c * (1 - var) for c in basec[:3]) + (1,)
    lite = tuple(min(1, c * (1 + var * 0.8)) for c in basec[:3]) + (1,)
    col = _mix(nt, _math(nt, 'MULTIPLY', big, 1.0), dark, lite)
    col = _mix(nt, _math(nt, 'MULTIPLY', _maprange(nt, fine, 0.35, 0.75), 0.35), col, dark)
    mask = None
    # óxido en placas
    if rust > 0:
        rn = _noise(nt, _vec(nt, 0.6, 0.6, 0.6), 3.0, 10, 0.62, 0.3)
        rmask = _maprange(nt, rn, 0.70 - rust * 0.22, 0.74 - rust * 0.18)
        rcol = _mix(nt, _maprange(nt, fine, 0.3, 0.7), hexc("#5a2f17"), hexc("#9a5a2a"))
        col = _mix(nt, rmask, col, rcol)
        mask = rmask
    # churretes verticales (óxido y mugre que escurren)
    if streak > 0:
        sn = _noise(nt, _vec(nt, 7.0, 7.0, 0.22), 2.2, 6, 0.6)
        smask = _math(nt, 'MULTIPLY', _maprange(nt, sn, 0.56, 0.78), streak)
        scol = hexc("#4a3424")
        col = _mix(nt, smask, col, scol)
        mask = smask if mask is None else _math(nt, 'MAXIMUM', mask, smask)
    # suciedad desde abajo
    if dirt > 0:
        dz = _maprange(nt, z, ztop * 0.05, ztop * 0.45, 1.0, 0.0)
        dn = _noise(nt, _vec(nt, 1.5, 1.5, 3.0), 4.0, 6, 0.6)
        dmask = _math(nt, 'MULTIPLY', _math(nt, 'MULTIPLY', dz, _maprange(nt, dn, 0.25, 0.7, 0.4, 1.0)), dirt)
        col = _mix(nt, dmask, col, hexc("#4b4233"))
        mask = dmask if mask is None else _math(nt, 'MAXIMUM', mask, dmask)
    if accent:
        col = accent(nt, col, v, z)
    bsdf = _n(nt, "ShaderNodeBsdfPrincipled")
    nt.links.new(col, bsdf.inputs["Base Color"])
    nt.links.new(bsdf.outputs[0], out.inputs["Surface"])
    m["gg_kind"] = kind
    MATS[name] = (m, col, mask)
    return MATS[name]

# patrones especiales -----------------------------------------------------------------------
def acc_bark(nt, col, v, z):
    w = _n(nt, "ShaderNodeTexWave", wave_type='BANDS', bands_direction='Z')
    w.inputs["Scale"].default_value = 0.0
    n2 = _noise(nt, _vec(nt, 6, 6, 0.6), 3.0, 8, 0.7, 1.5)
    return _mix(nt, _math(nt, 'MULTIPLY', _maprange(nt, n2, 0.45, 0.62), 0.8), col, hexc("#1e1610"))

def acc_needles(nt, col, v, z):
    n1 = _noise(nt, _vec(nt, 3, 3, 3), 18.0, 4, 0.8)
    n2 = _noise(nt, _vec(nt, 1, 1, 1), 2.5, 3, 0.5)
    col = _mix(nt, _maprange(nt, n1, 0.42, 0.6), hexc("#16281a"), col)
    return _mix(nt, _math(nt, 'MULTIPLY', _maprange(nt, n2, 0.5, 0.7), 0.5), col, hexc("#4c6a3c"))

def acc_leaves(nt, col, v, z):
    n1 = _noise(nt, _vec(nt, 2, 2, 2), 14.0, 5, 0.75)
    col = _mix(nt, _maprange(nt, n1, 0.4, 0.62), hexc("#22361a"), col)
    n2 = _noise(nt, v, 3.0, 3, 0.5)
    return _mix(nt, _math(nt, 'MULTIPLY', _maprange(nt, n2, 0.55, 0.72), 0.6), col, hexc("#8a9a4a"))

def acc_planks(nt, col, v, z):
    w = _n(nt, "ShaderNodeTexWave", wave_type='BANDS', bands_direction='Y')
    w.inputs["Scale"].default_value = 0.9
    w.inputs["Distortion"].default_value = 2.0
    w.inputs["Detail"].default_value = 3.0
    nt.links.new(v, w.inputs["Vector"])
    return _mix(nt, _math(nt, 'MULTIPLY', _maprange(nt, w.outputs["Fac"], 0.75, 1.0), 0.7), col, hexc("#241a12"))

def acc_tread(nt, col, v, z):
    n = _noise(nt, _vec(nt, 1, 1, 1), 30.0, 2, 0.5)
    return _mix(nt, _math(nt, 'MULTIPLY', _maprange(nt, n, 0.45, 0.65), 0.5), col, hexc("#3a3a38"))

# biblioteca de materiales (colores originales del proyecto)
M = {
    "bark": lambda: material("bark", "opaque", "#4a3a2c", dirt=0.3, ztop=6, var=0.3, accent=acc_bark),
    "needles": lambda: material("needles", "opaque", "#2f4a30", var=0.25, accent=acc_needles),
    "leaves": lambda: material("leaves", "opaque", "#4d6a32", var=0.25, accent=acc_leaves),
    "tank": lambda: material("tank", "opaque", "#2a2c2d", rust=0.55, dirt=0.8, streak=0.9, ztop=14, var=0.12),
    "tank_dark": lambda: material("tank_dark", "opaque", "#18191a", rust=0.4, dirt=0.9, streak=0.5, ztop=14, var=0.1),
    "frame": lambda: material("frame", "opaque", "#242322", rust=0.8, dirt=1.0, streak=0.4, ztop=4, var=0.15),
    "wheel": lambda: material("wheel", "opaque", "#3a3532", rust=0.9, dirt=0.6, ztop=4, var=0.2),
    "yellow": lambda: material("yellow", "opaque", "#c8a83a", rust=0.35, dirt=0.4, streak=0.6, ztop=14, var=0.15),
    "placard": lambda: material("placard", "opaque", "#e6e0c8", dirt=0.3, streak=0.4, ztop=14, var=0.1),
    "grating": lambda: material("grating", "opaque", "#3a3a3a", rust=0.7, dirt=0.4, ztop=14, var=0.2),
    "boxcar": lambda: material("boxcar", "opaque", "#6a4232", rust=0.75, dirt=0.8, streak=1.0, ztop=14, var=0.18),
    "boxroof": lambda: material("boxroof", "opaque", "#4a3a32", rust=0.9, dirt=0.3, streak=0.4, ztop=14, var=0.2),
    "wood": lambda: material("wood", "opaque", "#5a4632", dirt=0.4, ztop=14, var=0.3, accent=acc_planks),
    "cont_paint": lambda: material("cont_paint", "paint", "#4b3a2a", rust=0.5, dirt=0.7, streak=0.9, ztop=8.6),
    "car_paint": lambda: material("car_paint", "paint", "#3a3326", rust=0.05, dirt=0.55, streak=0.15, ztop=4.5),
    "bus_paint": lambda: material("bus_paint", "paint", "#3a3326", rust=0.1, dirt=0.6, streak=0.25, ztop=10),
    "tire": lambda: material("tire", "opaque", "#1a1a1a", dirt=0.5, ztop=3, var=0.1, accent=acc_tread),
    "rim": lambda: material("rim", "opaque", "#9a9a98", dirt=0.6, ztop=3, var=0.1),
    "chrome": lambda: material("chrome", "opaque", "#b8b8b6", dirt=0.3, ztop=4, var=0.08),
    "black": lambda: material("black", "opaque", "#151515", dirt=0.3, ztop=4, var=0.1),
    "seat": lambda: material("seat", "opaque", "#2a2622", var=0.2),
    "tail": lambda: material("tail", "opaque", "#8a1a1a", var=0.1),
    "steel": lambda: material("steel", "opaque", "#6a6a66", rust=0.6, dirt=0.5, streak=0.4, ztop=8, var=0.15),
    "stone": lambda: material("stone", "opaque", "#9c9282", dirt=0.6, streak=0.3, ztop=6, var=0.3),
    "iron": lambda: material("iron", "opaque", "#2c2c2c", rust=0.35, dirt=0.4, ztop=12, var=0.1),
    "brass": lambda: material("brass", "opaque", "#b59a5a", dirt=0.4, ztop=10, var=0.15),
    "water": lambda: material("water", "opaque", "#3f6f82", var=0.1),
    "canvas": lambda: material("canvas", "paint", "#3a3326", dirt=0.6, streak=0.5, ztop=10, var=0.25),
    "barrel_paint": lambda: material("barrel_paint", "paint", "#3a3326", rust=0.5, dirt=0.6, streak=0.5, ztop=4, var=0.2),
}

# ------------------------------------------------------------------------------ construcción con bmesh
class Mesh:
    """Acumula geometría con índice de material para formar un objeto."""
    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.mats = []

    def mi(self, key):
        if key not in self.mats:
            self.mats.append(key)
        return self.mats.index(key)

    def _tag(self, geom, key):
        idx = self.mi(key) if key else 0
        for f in geom:
            if isinstance(f, bmesh.types.BMFace):
                f.material_index = idx

    def box(self, c, s, key, rot=None):
        M = Matrix.Translation(Vector(c))
        if rot:
            M = M @ rot
        M = M @ Matrix.Diagonal((s[0], s[1], s[2], 1))
        r = bmesh.ops.create_cube(self.bm, size=1.0, matrix=M)
        self._tag(set(f for v in r["verts"] for f in v.link_faces), key)

    def cyl(self, c, r1, r2, depth, key, axis='Z', segs=16, rot=None):
        R = Matrix.Identity(4)
        if axis == 'X':
            R = Matrix.Rotation(math.radians(90), 4, 'Y')
        elif axis == 'Y':
            R = Matrix.Rotation(math.radians(90), 4, 'X')
        M = Matrix.Translation(Vector(c)) @ (rot or Matrix.Identity(4)) @ R
        r = bmesh.ops.create_cone(self.bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r1, radius2=r2, depth=depth, matrix=M)
        self._tag(set(f for v in r["verts"] for f in v.link_faces), key)

    def sphere(self, c, r, key, scale=(1, 1, 1), segs=16, rings=10, jitter=0.0, seed=0):
        M = Matrix.Translation(Vector(c)) @ Matrix.Diagonal((scale[0], scale[1], scale[2], 1))
        res = bmesh.ops.create_uvsphere(self.bm, u_segments=segs, v_segments=rings, radius=r, matrix=M)
        if jitter:
            cc = Vector(c)
            for v in res["verts"]:
                d = v.co - cc
                n = noise.noise(v.co * 0.35 + Vector((seed, seed * 1.7, 0)))
                v.co = cc + d * (1 + jitter * n)
        self._tag(set(f for v in res["verts"] for f in v.link_faces), key)

    def prism(self, prof, y0, y1, key, axis='Y'):
        """Prisma: polígono en el plano XZ extruido entre y0 e y1."""
        vs0 = [self.bm.verts.new((x, y0, z)) for (x, z) in prof]
        vs1 = [self.bm.verts.new((x, y1, z)) for (x, z) in prof]
        faces = [self.bm.faces.new(list(reversed(vs0))), self.bm.faces.new(vs1)]
        n = len(prof)
        for i in range(n):
            j = (i + 1) % n
            faces.append(self.bm.faces.new((vs0[i], vs0[j], vs1[j], vs1[i])))
        self._tag(faces, key)

    def poly_strip(self, rings, key, close_top=None, close_bottom=None):
        """Superficie a partir de anillos de vértices (listas de coordenadas del mismo tamaño)."""
        vr = [[self.bm.verts.new(p) for p in ring] for ring in rings]
        faces = []
        n = len(rings[0])
        for a, b in zip(vr, vr[1:]):
            for i in range(n):
                j = (i + 1) % n
                faces.append(self.bm.faces.new((a[i], a[j], b[j], b[i])))
        if close_top is not None:
            c = self.bm.verts.new(close_top)
            for i in range(n):
                faces.append(self.bm.faces.new((vr[-1][i], vr[-1][(i + 1) % n], c)))
        if close_bottom is not None:
            c = self.bm.verts.new(close_bottom)
            for i in range(n):
                faces.append(self.bm.faces.new((vr[0][(i + 1) % n], vr[0][i], c)))
        self._tag(faces, key)

    def finish(self, coll, bevel=0.0, smooth_angle=35, bevel_segs=2):
        me = bpy.data.meshes.new(self.name)
        bmesh.ops.remove_doubles(self.bm, verts=self.bm.verts, dist=1e-4)
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        self.bm.to_mesh(me)
        self.bm.free()
        ob = bpy.data.objects.new(self.name, me)
        coll.objects.link(ob)
        for key in self.mats:
            me.materials.append(M[key]()[0] if key in M else _flat(key))
        bpy.context.view_layer.objects.active = ob
        for o in bpy.context.view_layer.objects:
            o.select_set(False)
        ob.select_set(True)
        if bevel > 0:
            md = ob.modifiers.new("bevel", 'BEVEL')
            md.width = bevel
            md.segments = bevel_segs
            md.limit_method = 'ANGLE'
            md.angle_limit = math.radians(40)
            bpy.ops.object.modifier_apply(modifier=md.name)
        # suavizado por ángulo (API de Blender 4.1+): aristas más agudas que smooth_angle quedan marcadas
        me.shade_smooth()
        me.set_sharp_from_angle(angle=math.radians(smooth_angle))
        return ob

_FLAT = {}
def _flat(key):
    """Materiales sin textura (cristal, faros, pintura lisa): solo color base."""
    if key in _FLAT:
        return _FLAT[key]
    cols = {"glass": "#1e2a30", "neon": "#fff4d8", "white": "#ffffff"}
    m = bpy.data.materials.new("flat_" + key)
    m.use_nodes = True
    m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = hexc(cols.get(key, "#808080"))
    _FLAT[key] = m
    return m

# ------------------------------------------------------------------------------ horneado
def bake_object(ob, size):
    """Hornea color + máscara + oclusión en una imagen y deja un material exportable con ella."""
    bpy.context.view_layer.objects.active = ob
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    ob.select_set(True)
    # UV automáticas
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.006, scale_to_bounds=False)
    bpy.ops.object.mode_set(mode='OBJECT')
    imgs = {}
    for tag in ("col", "mask", "ao"):
        img = bpy.data.images.new(f"{ob.name}_{tag}", size, size, alpha=False, float_buffer=False)
        img.colorspace_settings.name = 'sRGB' if tag == "col" else 'Non-Color'
        imgs[tag] = img
    # nodo de imagen activo en cada material
    tex_nodes = []
    for slot in ob.material_slots:
        nt = slot.material.node_tree
        tn = nt.nodes.new("ShaderNodeTexImage")
        tex_nodes.append((nt, tn))
        nt.nodes.active = tn
    def set_img(tag):
        for nt, tn in tex_nodes:
            tn.image = imgs[tag]
            nt.nodes.active = tn
    # 1) color
    set_img("col")
    scene.cycles.samples = 1
    bpy.ops.object.bake(type='DIFFUSE', pass_filter={'COLOR'}, use_clear=True, margin=6)
    # 2) máscara (emisión: 1 en opacos, desgaste en pintura)
    saved = []
    for slot in ob.material_slots:
        mat = slot.material
        nt = mat.node_tree
        out = next(n for n in nt.nodes if n.type == 'OUTPUT_MATERIAL')
        saved.append((nt, out, out.inputs["Surface"].links[0].from_socket if out.inputs["Surface"].links else None))
        em = nt.nodes.new("ShaderNodeEmission")
        rec = MATS.get(mat.name)
        if rec and rec[2] is not None and mat.get("gg_kind") == "paint":
            nt.links.new(rec[2], em.inputs["Color"])
        else:
            em.inputs["Color"].default_value = (1, 1, 1, 1)
        nt.links.new(em.outputs[0], out.inputs["Surface"])
    set_img("mask")
    bpy.ops.object.bake(type='EMIT', use_clear=True, margin=6)
    for nt, out, src in saved:
        if src is not None:
            nt.links.new(src, out.inputs["Surface"])
    # 3) oclusión ambiental
    set_img("ao")
    scene.cycles.samples = 6 if FAST else 24
    bpy.ops.object.bake(type='AO', use_clear=True, margin=6)
    # combinar: alfa = desgaste + sombra de oclusión en la pintura
    def arr(img):
        a = np.empty(size * size * 4, dtype=np.float32)
        img.pixels.foreach_get(a)
        return a.reshape(size, size, 4)
    col, mk, ao = arr(imgs["col"]), arr(imgs["mask"])[..., 0], arr(imgs["ao"])[..., 0]
    ao = np.clip(0.35 + 0.65 * ao, 0, 1)
    shade = np.clip((1 - ao) * 0.9, 0, 1)
    alpha = np.clip(mk + (1 - mk) * shade, 0, 1)
    rgb = col[..., :3] * ao[..., None]
    rgb = np.where(alpha[..., None] > 1e-3, rgb * (mk / np.maximum(alpha, 1e-3))[..., None], 0)
    final = bpy.data.images.new(ob.name + "_tex", size, size, alpha=True)
    out = np.concatenate([np.clip(rgb, 0, 1), alpha[..., None]], axis=2).astype(np.float32)
    final.pixels.foreach_set(out.ravel())
    os.makedirs(os.path.join(OUT, "tex"), exist_ok=True)
    path = os.path.join(OUT, "tex", ob.name + ".png")
    final.filepath_raw = path
    final.file_format = 'PNG'
    final.save()
    for img in imgs.values():
        bpy.data.images.remove(img)
    # material final de exportación: una sola textura con alfa
    fm = bpy.data.materials.new(ob.name + "_mat")
    fm.use_nodes = True
    nt = fm.node_tree
    pb = nt.nodes["Principled BSDF"]
    tn = nt.nodes.new("ShaderNodeTexImage")
    tn.image = final
    nt.links.new(tn.outputs["Color"], pb.inputs["Base Color"])
    nt.links.new(tn.outputs["Alpha"], pb.inputs["Alpha"])
    pb.inputs["Roughness"].default_value = 0.8
    ob.data.materials.clear()
    ob.data.materials.append(fm)
    for p in ob.data.polygons:
        p.material_index = 0
    return path


def set_out(path):
    """Carpeta de salida de las texturas horneadas (tex/) para los scripts que usan este módulo."""
    global OUT
    OUT = path
    os.makedirs(os.path.join(OUT, "tex"), exist_ok=True)

