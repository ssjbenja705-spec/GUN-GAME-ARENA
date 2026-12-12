# build_real_hands.py — manos REALISTAS a partir de un humano MPFB2 (MakeHuman, recursos CC0).
#
# Uso (Blender 5.2, con la extensión MPFB instalada y el paquete makehuman_system_assets):
#   blender -b --factory-startup --python build_real_hands.py -- <salida> <GGHands.glb viejo> <carpeta de pieles>
#
# Qué hace:
#   1. Crea un humano masculino con esqueleto "default" de MPFB.
#   2. Coloca cada mano sobre la empuñadura (espacio de la mano del juego: studs, -Z delante, +Y arriba,
#      +X fuera; la izquierda es su reflejo) y cierra cada falange con el esqueleto hasta tocar la
#      empuñadura sin atravesarla.
#   3. Corta antebrazo + mano, les pone la piel real (textura de color y normales de MakeHuman) y
#      exporta GGHands.glb con HandR_Real, HandL_Fore (guardamanos), HandL_Pistol, las mangas y el reloj
#      del GLB anterior (ajustados al grosor real) y los cubos de referencia Hand_O/X/U.
#   4. Escribe src/shared/RealHands.luau con la posición de la muñeca de cada variante.
import bpy, os, sys, math, glob
from mathutils import Vector, Matrix

argv = sys.argv[sys.argv.index("--") + 1:]
OUT, OLD_GLB, SKINS = argv[0], argv[1], argv[2]
LUAU = argv[3] if len(argv) > 3 else None
os.makedirs(OUT, exist_ok=True)
S = 10.0  # unidades de Blender por stud (igual que build_hands.py)
OUT_SCALE = 5.8 / 3.6  # las armas del juego miden ~5.8 studs por metro (Beretta: 1.25 studs de largo)
STUDS_PER_M = 3.6  # escala de las armas del juego (empuñaduras algo más grandes que las reales)

def to_b(p):
    return Vector((p[0] * S, -p[2] * S, p[1] * S))

B = Matrix(((S, 0, 0, 0), (0, 0, -S, 0), (0, S, 0, 0), (0, 0, 0, 1)))  # espacio mano → Blender

bpy.ops.preferences.addon_enable(module="bl_ext.user_default.mpfb")
from bl_ext.user_default.mpfb.services.humanservice import HumanService
from bl_ext.user_default.mpfb.services.targetservice import TargetService

for o in list(bpy.data.objects):
    bpy.data.objects.remove(o)

macro = TargetService.get_default_macro_info_dict()
macro.update({"gender": 1.0, "age": 0.5, "muscle": 0.65, "weight": 0.5})
body = HumanService.create_human(scale=0.1, macro_detail_dict=macro)
rig = HumanService.add_builtin_rig(body, "default")
bpy.context.view_layer.update()
print("[REAL] humano", body.name, "altura", round(body.dimensions.z, 3), "esqueleto", rig.name)

dg = bpy.context.evaluated_depsgraph_get()

def eval_mesh():
    """Malla deformada actual en espacio del esqueleto, con grupos de vértices."""
    dg.update()
    ev = body.evaluated_get(dg)
    me = bpy.data.meshes.new_from_object(ev, preserve_all_data_layers=True, depsgraph=dg)
    me.transform(rig.matrix_world.inverted() @ body.matrix_world)
    return me

def dominant(me, names):
    """Para cada vértice, el hueso con más peso (o None) entre todos los grupos."""
    gi = {g.index: g.name for g in body.vertex_groups if g.name in rig.data.bones}
    out = []
    for v in me.vertices:
        best, bw = None, 0.0
        for g in v.groups:
            if g.group in gi and g.weight > bw:
                best, bw = gi.get(g.group), g.weight
        out.append(best if best in names else None)
    return out

PB = rig.pose.bones
def head(n): return rig.data.bones[n].head_local.copy()
def tail(n): return rig.data.bones[n].tail_local.copy()

def clear_pose():
    for pb in PB:
        pb.rotation_mode = 'XYZ'
        pb.rotation_euler = (0, 0, 0)
        pb.location = (0, 0, 0)
    bpy.context.view_layer.update()

clear_pose()
REST = eval_mesh()

CHAINS = {"T": 1, "I": 2, "M": 3, "R": 4, "P": 5}

def side_bones(sd):
    hand = ["wrist." + sd] + ["metacarpal%d.%s" % (i, sd) for i in range(1, 5)]
    fing = ["finger%d-%d.%s" % (c, j, sd) for c in range(1, 6) for j in range(1, 4)]
    return hand, fing, ["lowerarm02." + sd, "lowerarm01." + sd]

def build_variant(name, sd, mirror, ell_c, ell_ab, phi_deg, y0, index_scale, clear=0.006, beta_deg=0, fore_t=None):
    """Coloca la mano `sd` (R/L de MPFB) sobre una elipse (eje Y) y cierra los dedos."""
    clear_pose()
    hand_b, fing_b, arm_b = side_bones(sd)
    W = head("wrist." + sd)
    K = [head("finger%d-1.%s" % (c, sd)) for c in (2, 3, 4, 5)]
    Km = sum(K, Vector()) / 4
    fwd = (Km - W).normalized()
    across = (K[0] - K[3])
    across = (across - fwd * across.dot(fwd)).normalized()
    palm = fwd.cross(across).normalized()
    v = tail("finger3-3." + sd) - head("finger3-1." + sd)
    if v.dot(palm) < 0:  # los dedos en reposo se curvan hacia la palma
        palm = -palm
    # marco objetivo (mano derecha del juego; la izquierda se refleja en X)
    phi = math.radians(phi_deg)
    mx = -1 if mirror else 1
    n_t = Vector((-math.cos(phi) * mx, 0, -math.sin(phi)))
    a_t = Vector((0, 1, 0))
    f_t = Vector((math.sin(phi) * mx, 0, -math.cos(phi)))
    Rb = Matrix.Rotation(math.radians(beta_deg) * mx, 3, n_t)
    f_t, a_t = Rb @ f_t, Rb @ a_t
    Mm = Matrix((fwd, across, palm)).transposed()
    Mt = Matrix((f_t, a_t, n_t)).transposed()
    R = Mt @ Mm.inverted()
    s = STUDS_PER_M
    s = STUDS_PER_M
    a, b = ell_ab
    cx, cz = ell_c
    H0 = R.to_4x4() @ Matrix.Scale(s, 4)
    H = H0

    def inside(p):
        if p.y < -0.42 or p.y > 0.34:
            return False
        return ((p.x - cx) / (a + clear)) ** 2 + ((p.z - cz) / (b + clear)) ** 2 < 1.0

    # vértices de mano y dedos (rígidos por hueso dominante)
    domf = dominant(REST, set(fing_b) | set(hand_b))
    byb = {}
    for i, bn in enumerate(domf):
        if bn:
            byb.setdefault(bn, []).append(REST.vertices[i].co.copy())

    def posed_pts(bones, HH):
        bpy.context.view_layer.update()
        pts = []
        for bn in bones:
            m = PB[bn].matrix @ rig.data.bones[bn].matrix_local.inverted()
            for co in byb.get(bn, ()):
                pts.append(HH @ (m @ co))
        return pts

    # eje de flexión de cada cadena: el que lleva la yema hacia la palma
    chains = {}
    for key, c in CHAINS.items():
        names = ["finger%d-%d.%s" % (c, j, sd) for j in (1, 2, 3)]
        bpy.context.view_layer.update()
        t0 = PB[names[2]].tail.copy()
        best_ax, bd = (0, 1), -1e9
        for ax in (0, 2):
            for sg in (1, -1):
                e = [0, 0, 0]
                e[ax] = math.radians(30) * sg
                for bn in names:
                    PB[bn].rotation_euler = e
                bpy.context.view_layer.update()
                d = (PB[names[2]].tail - t0).dot(palm)
                if d > bd:
                    best_ax, bd = (ax, sg), d
                for bn in names:
                    PB[bn].rotation_euler = (0, 0, 0)
        chains[key] = (names, best_ax)

    def setc(key, th, wts):
        names, (ax, sg) = chains[key]
        for j, bn in enumerate(names):
            e = [0, 0, 0]
            e[ax] = math.radians(th * wts[j]) * sg
            PB[bn].rotation_euler = e

    FW = (1.0, 1.25, 0.8)
    # centro de la palma (cerca de la base de los dedos) en espacio de la mano, sin traslación
    PC = H0 @ (W * 0.25 + Km * 0.75)
    fing4 = [n for k in ("I", "M", "R", "P") for n in chains[k][0]]
    A2, B2 = a + clear, b + clear

    def fit(k):
        for key in ("I", "M", "R", "P"):
            setc(key, k, FW)
        pts = [(p.x, p.z) for p in posed_pts(fing4 + hand_b, H0) if -0.4 < (p.y - (H0 @ Km).y) < 0.3]
        # envolvente convexa (2D)
        P = sorted(set((round(x, 4), round(z, 4)) for x, z in pts))
        def cr(o, a_, b_):
            return (a_[0] - o[0]) * (b_[1] - o[1]) - (a_[1] - o[1]) * (b_[0] - o[0])
        lo, up = [], []
        for q in P:
            while len(lo) >= 2 and cr(lo[-2], lo[-1], q) <= 0:
                lo.pop()
            lo.append(q)
        for q in reversed(P):
            while len(up) >= 2 and cr(up[-2], up[-1], q) <= 0:
                up.pop()
            up.append(q)
        hull = lo[:-1] + up[:-1]
        def in_hull(x, z):
            for i in range(len(hull)):
                if cr(hull[i], hull[(i + 1) % len(hull)], (x, z)) < 0:
                    return False
            return True
        xs = [q[0] for q in hull]
        zs = [q[1] for q in hull]
        bestc, bestm, anym = None, 1.0, 0.0
        stp = 0.006
        x = min(xs)
        while x <= max(xs):
            z = min(zs)
            while z <= max(zs):
                d_palm = (x - PC.x) * n_t.x + (z - PC.z) * n_t.z  # delante de la palma
                d_lat = abs((x - PC.x) * f_t.x + (z - PC.z) * f_t.z)
                if 0.02 < d_palm < 0.3 and d_lat < 0.12 and in_hull(x, z):
                    m = min(((px - x) / A2) ** 2 + ((pz - z) / B2) ** 2 for px, pz in pts)
                    anym = max(anym, m)
                    if m >= bestm:
                        bestc, bestm = (x, z), m
                z += stp
            x += stp
        pass
        if k % 12 == 2:
            print("[REAL]   k", k, "holgura", round(anym, 3))
        return bestc

    # empuñadura apoyada en la piel de la palma (cerca de la base de los dedos)
    for key in ("I", "M", "R", "P", "T"):
        setc(key, 0, FW)
    bpy.context.view_layer.update()
    palm_pts = posed_pts(hand_b, H0)
    pcs = H0 @ (W * (1 - SEAT) + Km * SEAT)
    best, bd = None, -1e9
    for p in palm_pts:
        d = p - pcs
        along = d.x * n_t.x + d.z * n_t.z
        if abs(d.y) < 0.06 and abs(d.x * f_t.x + d.z * f_t.z) < 0.05 and along > bd:
            best, bd = p, along
    nx, nz = -n_t.x, -n_t.z
    tt = math.atan2(nz * b, nx * a)
    Pc = Vector((cx + a * math.cos(tt), 0, cz + b * math.sin(tt)))
    t = Pc + Vector((nx, 0, nz)) * 0.004 - best
    t.y = y0 - (H0 @ Km).y
    H = Matrix.Translation(t) @ H0
    kbest = {}
    for key in ("I", "M", "R", "P"):
        names = chains[key][0]
        def hit():
            return any(inside(p) for p in posed_pts(names, H))
        th = 0
        setc(key, 0, FW)
        if hit():
            while th > -40:
                th -= 3
                setc(key, th, FW)
                if not hit():
                    break
        else:
            while th < 110:
                setc(key, th + 2, FW)
                if hit():
                    break
                th += 2
        setc(key, th, FW)
        kbest[key] = th
    report = {"k": kbest}
    if TRIGGER and name == "HandR_Real":
        # índice en el gatillo: casi recto desde el nudillo, flexión en las falanges medias
        setc("I", TRIGGER[0], TRIGGER[1])
    elif index_scale[0] != 1:
        setc("I", kbest["I"] * index_scale[0], FW)
    # pulgar: búsqueda del giro de su base que deja la yema en el costado opuesto de la empuñadura,
    # apuntando hacia delante, sin atravesarla
    tnames = chains["T"][0]
    _, (tax, tsg) = chains["T"]
    ytop = (H0 @ K[0]).y + t.y + 0.035  # fin de la empuñadura: encima empieza el armazón/cajón
    hw = a * 0.85
    def inside_t(p):
        if p.y > ytop:
            return abs(p.x - cx) < hw + clear and -0.45 < p.z < cz + b and p.y < ytop + 0.25
        return inside(p)
    tgt = Vector((cx - (hw + 0.04) * mx, ytop + 0.035, cz - b - 0.06))
    def thumb_set(u, v_, w_=0):
        PB[tnames[0]].rotation_euler = (math.radians(u), math.radians(w_), math.radians(v_))
        for j, bn in enumerate(tnames[1:]):
            e = [0, 0, 0]
            e[tax] = math.radians((22, 16)[j]) * tsg
            PB[bn].rotation_euler = e
    # IK en dos tramos: la base del pulgar pasa por detrás de la empuñadura (punto de paso) y la
    # falange distal avanza por el costado opuesto, por debajo del armazón
    from mathutils import Quaternion
    Hi = H.inverted()
    def aim(bn, tip_fn, goal):
        pb = PB[bn]
        pb.rotation_mode = 'QUATERNION'
        bpy.context.view_layer.update()
        Qc = pb.matrix.to_quaternion()
        cur = tip_fn() - pb.head
        des = (Hi @ goal) - pb.head
        qw = cur.rotation_difference(des)
        pb.rotation_quaternion = pb.rotation_quaternion @ (Qc.inverted() @ qw @ Qc)
        bpy.context.view_layer.update()
    best_t, bd = None, 1e9
    for back in (0.03, 0.05, 0.08):
        for side in (0.3, 0.6, 0.9):
            for yy in (-0.05, -0.02, 0.01):
                for fw in (0.0, -0.04, -0.08):
                    for bn in tnames:
                        PB[bn].rotation_mode = 'QUATERNION'
                        PB[bn].rotation_quaternion = Quaternion()
                    wp = Vector((cx - a * side * mx, ytop + yy, cz + b + back))
                    t2 = Vector((cx - (a + 0.035) * mx, ytop + yy - 0.01, cz + fw))
                    aim(tnames[0], lambda: PB[tnames[1]].head, wp)
                    aim(tnames[1], lambda: PB[tnames[2]].tail, t2)
                    pp = posed_pts(tnames[1:], H)
                    nbad = sum(1 for p in pp if inside_t(p))
                    d = (H @ PB[tnames[2]].tail - t2).length + nbad * 0.01
                    if d < bd:
                        best_t, bd = (back, side, yy, fw, nbad, [PB[bn].rotation_quaternion.copy() for bn in tnames]), d
    for bn, q in zip(tnames, best_t[5]):
        PB[bn].rotation_quaternion = q
    best_t = best_t[:5]
    th = (best_t, round(bd, 3))
    report["T"] = th
    print("[REAL]", name, "det", round(R.determinant(), 3), report)

    # malla final deformada, recortada a antebrazo distal + mano
    me = eval_mesh()
    keep = set(hand_b) | set(fing_b) | set(arm_b)
    dm = dominant(me, keep)
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[bm.verts[i] for i, d in enumerate(dm) if d is None], context='VERTS')
    bm.to_mesh(me)
    bm.free()
    me.transform(H)
    wrist_h = H @ W
    fdir = (H @ head("lowerarm01." + sd) - wrist_h).normalized()  # muñeca → codo
    if fore_t:
        # flexión de muñeca: el antebrazo gira suavemente hacia fore_t (0 en la muñeca, completo a 0.14 studs)
        from mathutils import Quaternion
        ft = Vector(fore_t).normalized()
        qfull = fdir.rotation_difference(ft)
        for v in me.vertices:
            d = (v.co - wrist_h).dot(fdir)
            w = min(1.0, max(0.0, (d + 0.01) / 0.15))
            w = w * w * (3 - 2 * w)
            if w > 0:
                q = Quaternion().slerp(qfull, w)
                v.co = wrist_h + q @ (v.co - wrist_h)
        fdir = ft
    me.transform(Matrix.Scale(OUT_SCALE, 4))
    wrist_h = wrist_h * OUT_SCALE
    me.transform(B)
    if mirror ^ (H.determinant() < 0):
        pass
    if B.determinant() * H.determinant() < 0:
        me.flip_normals()
    me.name = name
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob, (wrist_h, fdir)

# --------------------------------------------------------------------- variantes
SEAT = 0.62
TRIGGER = (float(os.environ.get("GG_TRIG", "32")), (0.3, 1.0, 0.55))
GRIP_C, GRIP_AB = (0.0, 0.0), (0.059, 0.09)  # empuñadura del juego (HandRig.Grip)
vars_ = []
vars_.append(build_variant("HandR_Real", "R", False, GRIP_C, GRIP_AB, 25, 0.0, (0.72, 0.45, 0.4), fore_t=(0.25, -0.45, 0.86)))
# izquierda en guardamanos: cilindro más grueso, mano más abierta
vars_.append(build_variant("HandL_Fore", "L", True, (-0.0, 0.0), (0.085, 0.085), 12, 0.0, (1, 1, 1), fore_t=(0.6, 0.6, 0.5)))
# izquierda en pistola: envuelve los dedos de la derecha
vars_.append(build_variant("HandL_Pistol", "L", True, (-0.02, 0.0), (0.075, 0.1), 20, 0.0, (1, 1, 1), fore_t=(-0.3, -0.45, 0.84)))

# --------------------------------------------------------------------- piel
mhmats = sorted(glob.glob(os.path.join(SKINS, "**", "*.mhmat"), recursive=True))
pick = None
for pref in ("middleage_caucasian_male", "young_caucasian_male", "male"):
    for f in mhmats:
        if pref in os.path.basename(f).lower():
            pick = f
            break
    if pick:
        break
print("[REAL] piel", pick)
tex = {}
if pick:
    for line in open(pick, encoding="utf-8", errors="ignore"):
        parts = line.split()
        if len(parts) >= 2 and parts[0] in ("diffuseTexture", "normalmapTexture", "specularmapTexture", "roughnessmapTexture"):
            p = os.path.join(os.path.dirname(pick), os.path.basename(parts[1]))
            if os.path.exists(p):
                tex[parts[0]] = p
print("[REAL] texturas", tex)
mat = bpy.data.materials.new("skin")
mat.use_nodes = True
nt = mat.node_tree
bsdf = nt.nodes["Principled BSDF"]
bsdf.inputs["Roughness"].default_value = 0.58
if "diffuseTexture" in tex:
    im = nt.nodes.new("ShaderNodeTexImage")
    im.image = bpy.data.images.load(tex["diffuseTexture"])
    nt.links.new(im.outputs["Color"], bsdf.inputs["Base Color"])
if "normalmapTexture" in tex:
    im = nt.nodes.new("ShaderNodeTexImage")
    im.image = bpy.data.images.load(tex["normalmapTexture"])
    im.image.colorspace_settings.name = "Non-Color"
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(im.outputs["Color"], nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
# cada mano: UV propio y textura de piel horneada a 1024 (el atlas del cuerpo da muy pocos píxeles a la mano)
sc = bpy.context.scene
sc.render.engine = 'CYCLES'
sc.cycles.device = 'CPU'
sc.cycles.samples = 4
sc.render.bake.use_pass_direct = False
sc.render.bake.use_pass_indirect = False
sc.render.bake.margin = 8
for ob, _ in vars_:
    me = ob.data
    me.uv_layers[0].name = "orig"
    for poly in me.polygons:
        poly.use_smooth = True
    m2 = mat.copy()
    me.materials.clear()
    me.materials.append(m2)
    n2 = m2.node_tree
    uvn = n2.nodes.new("ShaderNodeUVMap")
    uvn.uv_map = "orig"
    for nd in n2.nodes:
        if nd.type == 'TEX_IMAGE':
            n2.links.new(uvn.outputs["UV"], nd.inputs["Vector"])
    nu = me.uv_layers.new(name="bake")
    me.uv_layers.active = nu
    bpy.ops.object.select_all(action='DESELECT')
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=math.radians(70), island_margin=0.01)
    bpy.ops.object.mode_set(mode='OBJECT')
    img = bpy.data.images.new(ob.name + "_skin", 1024, 1024)
    tn = n2.nodes.new("ShaderNodeTexImage")
    tn.image = img
    for nd in n2.nodes:
        nd.select = False
    tn.select = True
    n2.nodes.active = tn
    if tex:
        bpy.ops.object.bake(type='DIFFUSE', pass_filter={'COLOR'}, use_clear=True)
    img.filepath_raw = os.path.join(OUT, ob.name + "_skin.png")
    img.file_format = 'PNG'
    img.save()
    # material final: solo la textura horneada sobre el UV propio
    m3 = bpy.data.materials.new(ob.name + "_skin")
    m3.use_nodes = True
    b3 = m3.node_tree.nodes["Principled BSDF"]
    b3.inputs["Roughness"].default_value = 0.6
    t3 = m3.node_tree.nodes.new("ShaderNodeTexImage")
    t3.image = img
    m3.node_tree.links.new(t3.outputs["Color"], b3.inputs["Base Color"])
    me.materials.clear()
    me.materials.append(m3)
    me.uv_layers.remove(me.uv_layers["orig"])
    print("[REAL] piel horneada", ob.name)

# --------------------------------------------------------------------- mangas, reloj y referencias del GLB anterior
for o in [o for o in bpy.data.objects if o.name in (body.name, rig.name)]:
    bpy.data.objects.remove(o)
before = set(bpy.data.objects)
bpy.ops.import_scene.gltf(filepath=OLD_GLB)
keep_old = {"HandR_Sleeve": 1.15, "HandL_Sleeve": 1.15, "HandL_Watch": 1.02, "Hand_O": None, "Hand_X": None, "Hand_U": None}
for o in list(set(bpy.data.objects) - before):
    nm = o.name.split(".")[0]
    if o.type == 'MESH' and nm in keep_old:
        o.parent = None
        o.data = o.data.copy()
        o.data.transform(o.matrix_world)
        o.matrix_world = Matrix.Identity(4)
        k = keep_old[nm]
        if k:
            # grosor radial (X y Z de Blender) ajustado al antebrazo real; el eje de la manga es Y
            o.data.transform(Matrix.Diagonal((k, 1, k, 1)))
        o.name = nm
    else:
        bpy.data.objects.remove(o)

exp = [o for o in bpy.data.objects if o.type == 'MESH']
bpy.ops.object.select_all(action='DESELECT')
for o in exp:
    o.select_set(True)
bpy.context.view_layer.objects.active = exp[0]
path = os.path.join(OUT, "GGHands.glb")
bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True, export_apply=True)
tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in exp)
print("[REAL] OK", [o.name for o in exp], "triángulos", tris, path)

if LUAU:
    w = {ob.name: wh for ob, wh in vars_}
    def f(v): return "{ Wrist = { %.4f, %.4f, %.4f }, Fore = { %.4f, %.4f, %.4f } }" % (v[0].x, v[0].y, v[0].z, v[1].x, v[1].y, v[1].z)
    with open(LUAU, "w", encoding="utf-8", newline="\n") as fh:
        fh.write("--!strict\n-- RealHands: GENERADO por assets/blender/build_real_hands.py (no editar a mano).\n")
        fh.write("-- Por variante de mano realista, en espacio de la mano (studs): Wrist = muñeca, Fore = dirección\n-- muñeca → codo del antebrazo modelado (la manga se coloca sobre ese eje).\nreturn {\n")
        for k, v in w.items():
            fh.write("\t%s = %s,\n" % (k, f(v)))
        fh.write("}\n")
    print("[REAL] escrito", LUAU)
