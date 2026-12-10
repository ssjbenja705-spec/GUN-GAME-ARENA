# build_hands.py — manos con guante articuladas para la vista en primera persona (Blender 5.x, headless).
#   blender -b --factory-startup --python assets/blender/build_hands.py -- build/blender/hands
# Salidas:
#   GGHands.glb              mallas HandR_* y HandL_* (palma, dorso, puño, 15 falanges por mano) + Hand_O/X/U
#   src/shared/HandRig.luau  cadenas de articulaciones (base, longitudes, mallas) y poses calculadas
# Espacio de la mano (el de WeaponController): -Z delante, +Y arriba, +X fuera (mano derecha); en studs.
# En Blender se modela a escala x10 (10 unidades = 1 stud) con: Blender X = X, Blender Z = Y, Blender -Y = Z.
# Las poses de agarre NO se ponen a ojo: cada articulación se cierra grado a grado hasta justo antes de
# tocar la empuñadura (cilindro elíptico vertical) con una holgura, así los dedos la rodean sin atravesarla.
import os, sys, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy, bmesh
from mathutils import Vector, Matrix
import propkit
from propkit import Mesh, M, material, bake_object, scene

OUT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "build/blender/hands"
propkit.set_out(OUT)
RIG_OUT = os.path.join("src", "shared", "HandRig.luau")
S = 10.0  # unidades de Blender por stud

# ------------------------------------------------------------------ materiales del guante (originales)
def acc_fabric(nt, col, v, z):
    n1 = propkit._noise(nt, propkit._vec(nt, 1, 1, 1), 60.0, 3, 0.7)
    col = propkit._mix(nt, propkit._math(nt, 'MULTIPLY', propkit._maprange(nt, n1, 0.4, 0.62), 0.35), col, propkit.hexc("#4a3d2a"))
    w = propkit._n(nt, "ShaderNodeTexWave", wave_type='BANDS', bands_direction='X')
    w.inputs["Scale"].default_value = 9.0
    nt.links.new(v, w.inputs["Vector"])
    return propkit._mix(nt, propkit._math(nt, 'MULTIPLY', propkit._maprange(nt, w.outputs["Fac"], 0.85, 1.0), 0.18), col, propkit.hexc("#3a2f20"))

def acc_rubber(nt, col, v, z):
    n1 = propkit._noise(nt, propkit._vec(nt, 1, 1, 1), 35.0, 4, 0.6)
    return propkit._mix(nt, propkit._math(nt, 'MULTIPLY', propkit._maprange(nt, n1, 0.45, 0.65), 0.4), col, propkit.hexc("#55524a"))

M["glove"] = lambda: material("glove", "opaque", "#8c7652", dirt=0.12, ztop=3, var=0.08, accent=acc_fabric)
M["glove_dark"] = lambda: material("glove_dark", "opaque", "#4c4636", dirt=0.1, ztop=3, var=0.08, accent=acc_fabric)
M["pad"] = lambda: material("pad", "opaque", "#2c2b29", dirt=0.3, ztop=3, var=0.12, accent=acc_rubber)
M["strap"] = lambda: material("strap", "opaque", "#1f1f1e", var=0.1, accent=acc_rubber)

def acc_ripstop(nt, col, v, z):
    # tela ripstop: cuadrícula fina de refuerzo + variación de tinte y desgaste
    for d in ('X', 'Y'):
        w = propkit._n(nt, "ShaderNodeTexWave", wave_type='BANDS', bands_direction=d)
        w.inputs["Scale"].default_value = 70.0
        nt.links.new(v, w.inputs["Vector"])
        col = propkit._mix(nt, propkit._math(nt, 'MULTIPLY', propkit._maprange(nt, w.outputs["Fac"], 0.9, 1.0), 0.22), col, propkit.hexc("#2c3024"))
    n1 = propkit._noise(nt, propkit._vec(nt, 1, 1, 1), 8.0, 4, 0.6)
    return propkit._mix(nt, propkit._math(nt, 'MULTIPLY', propkit._maprange(nt, n1, 0.42, 0.62), 0.3), col, propkit.hexc("#7a7c62"))

def acc_rib(nt, col, v, z):
    w = propkit._n(nt, "ShaderNodeTexWave", wave_type='BANDS', bands_direction='Z')
    w.inputs["Scale"].default_value = 30.0
    nt.links.new(v, w.inputs["Vector"])
    return propkit._mix(nt, propkit._math(nt, 'MULTIPLY', propkit._maprange(nt, w.outputs["Fac"], 0.7, 1.0), 0.35), col, propkit.hexc("#1d1f19"))

M["sleeve"] = lambda: material("sleeve", "opaque", "#565c45", dirt=0.18, ztop=3, var=0.1, accent=acc_ripstop)
M["sleeve_cuff"] = lambda: material("sleeve_cuff", "opaque", "#383b2f", dirt=0.1, ztop=3, var=0.06, accent=acc_rib)
M["watch_case"] = lambda: material("watch_case", "opaque", "#3a3c3e", dirt=0.05, var=0.05)
M["watch_face"] = lambda: material("watch_face", "opaque", "#0d0f10", var=0.02)
M["watch_lume"] = lambda: material("watch_lume", "opaque", "#b9c7a6", var=0.02)

# ------------------------------------------------------------------ geometría base (espacio de la mano, studs)
GRIP_C = (0.02, 0.0)       # centro de la empuñadura en (X, Z)
GRIP_AB = (0.055, 0.08)    # semiejes (X, Z)
CLEAR = 0.006              # holgura entre guante y empuñadura

def to_b(p):
    """Espacio de la mano (studs) → Blender (x10)."""
    return Vector((p[0] * S, -p[2] * S, p[1] * S))

def T(x, y, z):
    return Matrix.Translation((x, y, z))

def Ry(a):
    return Matrix.Rotation(a, 4, 'Y')

def frame(pos, fwd, right_hint):
    """Marco de cadena: -Z local = fwd; X local lo más parecido a right_hint."""
    back = -Vector(fwd).normalized()
    right = Vector(right_hint) - back * Vector(right_hint).dot(back)
    right.normalize()
    up = back.cross(right)
    m = Matrix.Identity(4)
    m.col[0][:3] = right
    m.col[1][:3] = up
    m.col[2][:3] = back
    m.col[3][:3] = pos
    return m

# dedos: (nombre, nudillo, longitudes de falanges, radios)
FINGERS = [
    ("I", (0.118, 0.13, -0.088), (0.105, 0.064, 0.054), (0.041, 0.038, 0.035)),
    ("M", (0.122, 0.045, -0.09), (0.115, 0.072, 0.058), (0.043, 0.040, 0.037)),
    ("R", (0.12, -0.045, -0.088), (0.108, 0.068, 0.055), (0.041, 0.038, 0.035)),
    ("P", (0.112, -0.128, -0.082), (0.085, 0.054, 0.047), (0.036, 0.034, 0.031)),
]
THUMB = ("T", (0.0, 0.14, 0.12), (0.085, 0.068, 0.056), (0.05, 0.043, 0.039))

CHAINS = []
for name, k, lens, rads in FINGERS:
    # el dedo estirado apunta hacia delante (-Z) y se cierra hacia -X (rodea la empuñadura)
    CHAINS.append({"name": name, "base": frame(Vector(k), (0, 0, -1), (1, 0, 0)), "len": lens, "rad": rads})
tname, tk, tl, tr = THUMB
# el pulgar sale de la membrana sobre el lomo de la empuñadura, hacia delante, abajo y a la izquierda,
# y se cierra hacia la empuñadura (+X)
CHAINS.append({"name": tname, "base": frame(Vector(tk), (-0.5, -0.1, -0.86), (-1, 0.1, 0)), "len": tl, "rad": tr})

def joint_frames(ch, angles):
    """Marcos de cada articulación con la pose dada (rotación alrededor de Y local)."""
    out = []
    m = ch["base"]
    for i, L in enumerate(ch["len"]):
        m = m @ Ry(angles[i])
        out.append(m)
        m = m @ T(0, 0, -L)
    return out, m

def rest_frames(ch):
    return joint_frames(ch, (0, 0, 0))[0]

# ------------------------------------------------------------------ choque con la empuñadura
_ELL = [(GRIP_C[0] + GRIP_AB[0] * math.cos(t), GRIP_C[1] + GRIP_AB[1] * math.sin(t)) for t in [i * math.tau / 720 for i in range(720)]]

def grip_gap(p):
    """Distancia (en el plano XZ) del punto a la superficie de la empuñadura; negativa si está dentro."""
    dx, dz = (p[0] - GRIP_C[0]) / GRIP_AB[0], (p[2] - GRIP_C[1]) / GRIP_AB[1]
    inside = dx * dx + dz * dz < 1
    d = min(math.hypot(p[0] - ex, p[2] - ez) for ex, ez in _ELL)
    return -d if inside else d

def segment_ok(m, L, r, n=7):
    for k in range(n + 1):
        p = m @ Vector((0, 0, -L * k / n))
        if grip_gap(p) < r + CLEAR:
            return False
    return True

MAXA = {"I": (88, 100, 75), "M": (88, 100, 75), "R": (88, 100, 75), "P": (88, 100, 75), "T": (40, 55, 60)}

def wrap(ch):
    """Cierra cada articulación lo máximo posible sin tocar la empuñadura."""
    ang = [0.0, 0.0, 0.0]
    for i in range(3):
        best = 0.0
        for deg in range(0, MAXA[ch["name"]][i] + 1):
            ang[i] = math.radians(deg)
            fr, _ = joint_frames(ch, ang)
            if not segment_ok(fr[i], ch["len"][i], ch["rad"][i]):
                break
            best = ang[i]
        ang[i] = best
    return ang

POSES = {"Grip": {}, "Trigger": {}, "Relax": {}}
report = []
for ch in CHAINS:
    if ch["name"] == "T":
        # el pulgar va por encima de la empuñadura, junto al cajón del arma: pose fija y suave
        POSES["Grip"]["T"] = [math.radians(a) for a in (12, 18, 12)]
        continue
    g = wrap(ch)
    POSES["Grip"][ch["name"]] = g
    fr, tip = joint_frames(ch, g)
    gaps = [min(grip_gap(fr[i] @ Vector((0, 0, -ch["len"][i] * k / 6))) - ch["rad"][i] for k in range(7)) for i in range(3)]
    report.append((ch["name"], [round(math.degrees(a), 1) for a in g], round(min(gaps), 4)))
# índice de la mano derecha: sobre el gatillo (por encima de la empuñadura), algo flexionado
POSES["Trigger"]["I"] = [math.radians(a) for a in (62, 38, 18)]
for ch in CHAINS:
    POSES["Relax"][ch["name"]] = [a * 0.55 for a in POSES["Grip"][ch["name"]]]

# ------------------------------------------------------------------ mallas
def phalanx(mesh, J, L, r0, r1, key, pad=False, nail=False):
    """Falange en reposo: cápsula achatada desde la articulación J (marco) hacia -Z local, con los
    extremos redondeados (semiesferas) para que las articulaciones encajen sin huecos ni picos."""
    seg = 18
    prof = []  # (z a lo largo de -Z local, radio)
    for k in range(1, 5):  # casquete de la base (dentro de la falange anterior), de atrás hacia la articulación
        a = math.pi / 2 * k / 4
        prof.append((-math.cos(a) * r0 * 0.75 + 0.0, math.sin(a) * r0 * 0.98 + 0.02 * r0))
    for t in (0.0, 0.25, 0.5, 0.75, 1.0):
        prof.append((L * t, r0 + (r1 - r0) * t))
    for k in range(1, 6):  # yema / extremo redondeado
        a = math.pi / 2 * k / 6
        prof.append((L + math.sin(a) * r1 * 0.9, math.cos(a) * r1))
    rings = []
    for z, r in prof:
        ring = []
        for k in range(seg):
            a = k * math.tau / seg
            ring.append(tuple(to_b(J @ Vector((math.cos(a) * r * 1.02, math.sin(a) * r * 0.9, -z)))))
        rings.append(ring)
    mesh.poly_strip(rings, key,
                    close_top=tuple(to_b(J @ Vector((0, 0, -(L + r1 * 0.9))))),
                    close_bottom=tuple(to_b(J @ Vector((0, 0, r0 * 0.75)))))
    if pad:
        # protección de goma en el dorso (lado +X local)
        c = J @ Vector((r0 * 0.95, 0, -L * 0.5))
        mesh.box(tuple(to_b(c)), (r0 * 0.5 * S, L * 0.62 * S, r0 * 1.5 * S), "pad",
                 rot=(Matrix.Translation((0, 0, 0)) @ _rot_b(J)))

def _rot_b(J):
    """Rotación de un marco de la mano expresada en ejes de Blender (para las cajas de bmesh)."""
    P = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))
    R = P @ J.to_3x3() @ P.inverted()
    # la caja de bmesh tiene sus tamaños en ejes de Blender: x=X, y=-Z(mano), z=Y(mano)
    return R.to_4x4() @ Matrix(((1, 0, 0), (0, 1, 0), (0, 0, 1))).to_4x4()

def palm_shell(mesh):
    """Palma + dorso: casquete que envuelve la empuñadura desde los nudillos, por la derecha, hasta atrás."""
    cx, cz = GRIP_C
    a, b = GRIP_AB
    t0, t1 = math.radians(-48), math.radians(118)
    nu, nv = 18, 8
    y0, y1 = -0.17, 0.15
    inner, outer = [], []
    for j in range(nv + 1):
        y = y0 + (y1 - y0) * j / nv
        ri, ro = [], []
        for i in range(nu + 1):
            t = t0 + (t1 - t0) * i / nu
            ex, ez = math.cos(t), math.sin(t)
            # normal aproximada de la elipse
            nx, nz = ex / a, ez / b
            nl = math.hypot(nx, nz)
            nx, nz = nx / nl, nz / nl
            px, pz = cx + a * ex, cz + b * ez
            edge = min(1.0, 4 * min(j / nv, 1 - j / nv) + 0.25) * min(1.0, 4 * min(i / nu, 1 - i / nu) + 0.35)
            th = 0.085 * edge + 0.012
            # el talón de la mano (atrás) es más grueso; la membrana del pulgar sube por detrás
            th += 0.03 * max(0.0, math.sin(t)) * edge
            ri.append(tuple(to_b((px + nx * CLEAR, y, pz + nz * CLEAR))))
            ro.append(tuple(to_b((px + nx * (CLEAR + th), y, pz + nz * (CLEAR + th)))))
        inner.append(ri)
        outer.append(ro)
    bm = mesh.bm
    vi = [[bm.verts.new(p) for p in r] for r in inner]
    vo = [[bm.verts.new(p) for p in r] for r in outer]
    faces = []
    for j in range(nv):
        for i in range(nu):
            faces.append(bm.faces.new((vo[j][i], vo[j][i + 1], vo[j + 1][i + 1], vo[j + 1][i])))
            faces.append(bm.faces.new((vi[j][i], vi[j + 1][i], vi[j + 1][i + 1], vi[j][i + 1])))
    for j in range(nv):  # bordes laterales
        for i in (0, nu):
            faces.append(bm.faces.new((vi[j][i], vo[j][i], vo[j + 1][i], vi[j + 1][i])))
    for i in range(nu):  # bordes arriba y abajo
        for j in (0, nv):
            faces.append(bm.faces.new((vi[j][i], vi[j][i + 1], vo[j][i + 1], vo[j][i])))
    mesh._tag(faces, "glove")

SLEEVE_LEN = 1.75

def sleeve_mesh(mesh):
    """Manga de tela del antebrazo con pliegues, costura inferior y puño elástico acanalado."""
    seg = 44
    rings_c, rings_b = [], []
    zs = [-0.07 + 0.017 * k for k in range(11)]                    # puño acanalado
    zs += [0.11 + (SLEEVE_LEN - 0.11) * (k / 34) ** 1.15 for k in range(35)]
    for z in zs:
        cuff = z <= 0.105
        ring = []
        for k in range(seg):
            a = k * math.tau / seg
            if cuff:
                r = 0.188 + 0.004 * math.cos(a * 18)
                if z < -0.05 or z > 0.09:
                    r -= 0.006
            else:
                t = (z - 0.11) / (SLEEVE_LEN - 0.11)
                r = 0.192 + 0.055 * t
                # la tela se amontona sobre el puño y forma pliegues en espiral
                bunch = math.exp(-((z - 0.2) / 0.16) ** 2)
                r += bunch * (0.022 + 0.014 * math.sin(4 * a + 9 * z))
                r += 0.011 * math.sin(3 * a + 5.5 * z) + 0.006 * math.sin(7 * a - 3 * z + 1.3)
                # costura por debajo
                da = math.atan2(math.sin(a + math.pi / 2), math.cos(a + math.pi / 2))
                r += 0.006 * math.exp(-(da / 0.05) ** 2)
            ring.append(tuple(to_b((math.cos(a) * r, math.sin(a) * r * 0.9, z))))
        (rings_c if cuff else rings_b).append(ring)
    mesh.poly_strip(rings_c, "sleeve_cuff", close_bottom=tuple(to_b((0, 0, -0.07))))
    mesh.poly_strip([rings_c[-1]] + rings_b, "sleeve")
    # bolsillo con solapa y cierre de velcro en la parte de arriba del antebrazo
    mesh.box(tuple(to_b((0.0, 0.232, 0.78))), (0.2 * S, 0.3 * S, 0.03 * S), "sleeve")
    mesh.box(tuple(to_b((0.0, 0.246, 0.67))), (0.21 * S, 0.08 * S, 0.02 * S), "sleeve_cuff")

def watch_mesh(mesh):
    """Reloj táctico en la muñeca izquierda (encima del puño de la manga)."""
    z = 0.03
    mesh.cyl(tuple(to_b((0, 0, z))), 0.2 * S, 0.2 * S, 0.075 * S, "strap", axis='Y', segs=44)
    mesh.cyl(tuple(to_b((0, 0.215, z))), 0.07 * S, 0.066 * S, 0.04 * S, "watch_case", axis='Z', segs=32)
    mesh.cyl(tuple(to_b((0, 0.236, z))), 0.056 * S, 0.056 * S, 0.006 * S, "watch_face", axis='Z', segs=32)
    for k in range(12):
        a = k * math.tau / 12
        mesh.box(tuple(to_b((math.cos(a) * 0.045, 0.24, z + math.sin(a) * 0.045))), (0.008 * S, 0.008 * S, 0.004 * S), "watch_lume")
    for dx in (-0.075, 0.075):
        mesh.box(tuple(to_b((dx, 0.215, z))), (0.014 * S, 0.03 * S, 0.02 * S), "watch_case")

def build_hand(side):
    s = 1 if side == "R" else -1
    meshes = []
    pm = Mesh(f"Hand{side}_Palm")
    palm_shell(pm)
    # placa protectora del dorso (sobre el lado derecho de la empuñadura)
    for name, k, _, _ in FINGERS:
        pm.sphere(tuple(to_b((k[0] + 0.045, k[1], k[2] + 0.035))), 0.038 * S, "pad", scale=(0.7, 1.05, 1.0), segs=14, rings=8)
    pm.box(tuple(to_b((GRIP_C[0] + GRIP_AB[0] + 0.095, -0.01, 0.04))), (0.03 * S, 0.17 * S, 0.14 * S), "pad")
    pm.box(tuple(to_b((GRIP_C[0] + GRIP_AB[0] + 0.108, -0.01, 0.04))), (0.01 * S, 0.12 * S, 0.1 * S), "glove_dark")
    meshes.append(pm)
    wm = Mesh(f"Hand{side}_Wrist")
    # puño del guante con tira de velcro
    wm.cyl(tuple(to_b((0.08, -0.03, 0.25))), 0.145 * S, 0.155 * S, 0.22 * S, "glove_dark", axis='Y', segs=40)
    wm.cyl(tuple(to_b((0.08, -0.03, 0.22))), 0.16 * S, 0.16 * S, 0.07 * S, "strap", axis='Y', segs=40)
    wm.box(tuple(to_b((0.24, -0.03, 0.22))), (0.03 * S, 0.07 * S, 0.12 * S), "strap")
    meshes.append(wm)
    sm = Mesh(f"Hand{side}_Sleeve")
    sleeve_mesh(sm)
    meshes.append(sm)
    if side == "L":
        wt = Mesh("HandL_Watch")
        watch_mesh(wt)
        meshes.append(wt)
    for ch in CHAINS:
        rf = rest_frames(ch)
        for i in range(3):
            fm = Mesh(f"Hand{side}_{ch['name']}{i + 1}")
            r0 = ch["rad"][i]
            r1 = ch["rad"][i + 1] if i < 2 else ch["rad"][i] * 0.9
            phalanx(fm, rf[i], ch["len"][i], r0, r1, "glove" if i < 2 or ch["name"] == "T" else "glove_dark", pad=(i == 0 and ch["name"] != "T"))
            meshes.append(fm)
    coll = bpy.data.collections.new("Hand" + side)
    scene.collection.children.link(coll)
    obs = [mm.finish(coll, smooth_angle=60) for mm in meshes]
    if side == "L":
        # mano izquierda = reflejo exacto de la derecha (X → -X), con las normales corregidas
        for ob in obs:
            ob.data.transform(Matrix.Diagonal((-1, 1, 1, 1)))
            bm = bmesh.new()
            bm.from_mesh(ob.data)
            bmesh.ops.reverse_faces(bm, faces=bm.faces)
            bm.to_mesh(ob.data)
            bm.free()
            ob.data.update()
    return obs

refs = bpy.data.collections.new("HandRefs")
scene.collection.children.link(refs)
for suf, p in (("O", (0, 0, 0)), ("X", (S, 0, 0)), ("U", (0, 0, S))):
    mm = Mesh("Hand_" + suf)
    mm.box(p, (0.2, 0.2, 0.2), "white")
    mm.finish(refs)

all_obs = build_hand("R") + build_hand("L")
tri_total = 0
for ob in all_obs:
    tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    tri_total += tris
    bake_object(ob, 1024 if ("Palm" in ob.name or "Sleeve" in ob.name) else (512 if ("Wrist" in ob.name or "Watch" in ob.name) else 256))

bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(os.path.join(OUT, "hands.blend")))
for o in bpy.context.view_layer.objects:
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "GGHands.glb"), export_format='GLB', use_selection=True, export_apply=True)

# ------------------------------------------------------------------ módulo Luau con el esqueleto y las poses
def fmt(v):
    return ("%.5f" % v).rstrip("0").rstrip(".") if abs(v) > 1e-9 else "0"

lines = ["--!strict", "-- HandRig: GENERADO por assets/blender/build_hands.py (no editar a mano).",
         "-- Cadenas de articulaciones de la mano DERECHA en espacio de la mano (studs; -Z delante, +Y arriba,",
         "-- +X fuera). La izquierda es su reflejo en X. Cada cadena: Base = {pos, X, Y, Z} del marco de la",
         "-- primera articulación; Len = longitud de cada falange; Mesh = sufijo de la malla HandR_/HandL_.",
         "-- Poses en radianes (giro sobre el eje Y local de cada articulación; positivo = cerrar).",
         "-- Grip se calculó cerrando cada articulación hasta %.3f studs de la empuñadura (elipse %.3f x %.3f)." % (CLEAR, GRIP_AB[0] * 2, GRIP_AB[1] * 2),
         "return {", "\tGrip = { Center = { %s, %s }, Axes = { %s, %s } }," % tuple(fmt(v) for v in (*GRIP_C, *GRIP_AB)), "\tChains = {"]
for ch in CHAINS:
    b = ch["base"]
    vals = [b.col[3][k] for k in range(3)] + [b.col[c][k] for c in range(3) for k in range(3)]
    lines.append('\t\t{ Name = "%s", Base = { %s }, Len = { %s }, Mesh = { "%s1", "%s2", "%s3" } },' % (
        ch["name"], ", ".join(fmt(v) for v in vals), ", ".join(fmt(v) for v in ch["len"]), ch["name"], ch["name"], ch["name"]))
lines.append("\t},")
lines.append("\tPoses = {")
for pose, d in POSES.items():
    lines.append("\t\t%s = { %s }," % (pose, ", ".join("%s = { %s }" % (k, ", ".join(fmt(a) for a in v)) for k, v in d.items())))
lines.append("\t},")
lines.append("}")
with open(RIG_OUT, "w", encoding="utf-8", newline="\n") as f:
    f.write("\n".join(lines) + "\n")
for name, ang, gap in report:
    print(f"[GGHANDS] dedo {name}: agarre {ang} grados, holgura mínima con la empuñadura {gap} studs")
print(f"[GGHANDS] OK {len(all_obs)} mallas, {tri_total} triángulos; {RIG_OUT}")
