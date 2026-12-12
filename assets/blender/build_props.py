# build_props.py — objetos detallados con textura para los mapas (Blender 5.x, headless).
#   blender -b --factory-startup --python assets/blender/build_props.py -- build/blender/props
# Cada objeto (pino, árbol, vagón cisterna, vagón cerrado, contenedor, coches...) se modela con mallas
# reales, se desenvuelve (UV) y se le hornean texturas procedurales originales con Cycles: color con
# óxido, churretes y suciedad + oclusión ambiental. Sale un único GGProps.glb para el importador 3D de
# Roblox Studio. En el juego, MapService coloca cada plantilla sobre los marcadores de los mapas.
#
# Convención de nombres (la usa MapService):
#   <Tipo>_O / _X / _U   cubitos de referencia en (0,0,0), (1,0,0) y (0,0,1) locales: orientación y escala
#   <Tipo>_Main          malla con textura opaca
#   <Tipo>_Paint         malla de pintura: la textura lleva alfa (óxido/suciedad) y el color de la pintura
#                        lo pone el juego (color del objeto en el mapa) → SurfaceAppearance en modo Overlay
#   <Tipo>_Glass         cristal oscuro semitransparente
#   <Tipo>_Neon          faros
# Unidades: 1 unidad de Blender = 1 stud. X = largo (frente hacia +X), Y = ancho, Z = arriba.
import os, sys, math, random
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
from mathutils import Vector, Matrix
import propkit
from propkit import Mesh, M, material, bake_object, scene, hexc
OUT = propkit.OUT
propkit.set_out(OUT)
RES = propkit.RES
# ------------------------------------------------------------------------------ utilidades de props
PROPS = []

def new_prop(kind):
    c = bpy.data.collections.new(kind)
    scene.collection.children.link(c)
    PROPS.append(kind)
    for suf, p in (("O", (0, 0, 0)), ("X", (1, 0, 0)), ("U", (0, 0, 1))):
        m = Mesh(kind + "_" + suf)
        m.box(p, (0.2, 0.2, 0.2), "white")
        m.finish(c)
    return c

def wheelset(m, x, y, z, r, w, tire="tire", rim="rim", spokes=6):
    """Rueda de coche: neumático con flanco redondeado, llanta con radios y tuerca central."""
    s = 1 if y > 0 else -1
    m.cyl((x, y, z), r, r, w, tire, axis='Y', segs=24)
    m.cyl((x, y + s * (w / 2 + 0.01), z), r * 0.62, r * 0.62, 0.06, rim, axis='Y', segs=20)
    for k in range(spokes):
        a = k * math.tau / spokes
        m.box((x + math.cos(a) * r * 0.3, y + s * (w / 2 + 0.05), z + math.sin(a) * r * 0.3), (r * 0.5, 0.06, 0.12), rim,
              rot=Matrix.Rotation(-a, 4, 'Y'))
    m.cyl((x, y + s * (w / 2 + 0.08), z), r * 0.14, r * 0.14, 0.1, "chrome", axis='Y', segs=10)

# ------------------------------------------------------------------------------ PINO (alto 30)
def build_pine():
    c = new_prop("Pine")
    rnd = random.Random(7)
    m = Mesh("Pine_Main")
    # tronco con base ensanchada
    m.cyl((0, 0, 0.9), 1.5, 0.95, 1.8, "bark", segs=12)
    m.cyl((0, 0, 1.8 + 11.5), 0.95, 0.22, 23, "bark", segs=12)
    tiers = 12
    for i in range(tiers):
        t = i / (tiers - 1)
        zc = 5.5 + t * 22.5
        R = 7.6 * (1 - t) ** 0.95 + 0.9
        drop = R * 0.42
        hgt = 2.6 + (1 - t) * 1.6
        n = 14 if t < 0.6 else 10
        rot0 = rnd.uniform(0, math.tau)
        rim, mid, under = [], [], []
        for k in range(n * 2):
            a = rot0 + k * math.tau / (n * 2)
            spike = k % 2 == 0
            rr = R * (1.0 if spike else 0.72) * rnd.uniform(0.88, 1.08)
            zz = zc - drop * (1.0 if spike else 0.8) + rnd.uniform(-0.3, 0.3)
            rim.append((math.cos(a) * rr, math.sin(a) * rr, zz))
            mid.append((math.cos(a) * rr * 0.55, math.sin(a) * rr * 0.55, zc - drop * 0.25 + hgt * 0.15))
            under.append((math.cos(a) * rr * 0.6, math.sin(a) * rr * 0.6, zz - 0.5))
        # cara superior: punta → anillo medio → borde; cara inferior: borde → anillo bajo → tronco
        m.poly_strip([under, rim, mid], "needles", close_top=(0, 0, zc + hgt * 0.55), close_bottom=(0, 0, zc - drop * 0.55))
    m.cyl((0, 0, 30.0 - 1.2), 0.6, 0.02, 2.6, "needles", segs=8)
    ob = m.finish(c, smooth_angle=50)
    return [ob]

# ------------------------------------------------------------------------------ ÁRBOL DE HOJA (alto 18)
def build_leafy():
    c = new_prop("LeafyTree")
    rnd = random.Random(11)
    m = Mesh("LeafyTree_Main")
    m.cyl((0, 0, 0.6), 1.4, 0.9, 1.2, "bark", segs=12)
    m.cyl((0, 0, 1.2 + 5.5), 0.9, 0.6, 11, "bark", segs=12)
    for k in range(4):
        a = k * math.tau / 4 + 0.4
        L = rnd.uniform(4.5, 6)
        tip = Vector((math.cos(a) * L * 0.8, math.sin(a) * L * 0.8, 9 + L * 0.6))
        base = Vector((0, 0, 8 + k * 0.6))
        mid = (base + tip) / 2
        d = tip - base
        rot = d.to_track_quat('Z', 'Y').to_matrix().to_4x4()
        m.cyl(tuple(mid), 0.45, 0.2, d.length, "bark", segs=8, rot=rot)
    clumps = [((0, 0, 13.2), 5.2), ((3.2, 1.2, 12.0), 3.8), ((-3.0, 1.6, 12.4), 3.9), ((0.8, -3.2, 12.2), 3.7),
              ((-1.6, -2.0, 15.2), 3.4), ((2.0, 2.4, 15.0), 3.2), ((-0.4, 0.4, 16.6), 2.8)]
    for i, (p, r) in enumerate(clumps):
        m.sphere(p, r, "leaves", scale=(1, 1, 0.82), segs=14, rings=9, jitter=0.28, seed=i * 3.1)
    ob = m.finish(c, smooth_angle=60)
    return [ob]

# ------------------------------------------------------------------------------ BOGIE ferroviario
def bogie(m, x):
    for s in (-1, 1):
        # bastidor lateral con forma (vigas + cajas de grasa)
        m.box((x, s * 2.9, 1.55), (6.4, 0.35, 0.7), "frame")
        m.box((x, s * 2.9, 1.0), (3.0, 0.35, 0.5), "frame")
        for wx in (-1.9, 1.9):
            m.box((x + wx, s * 3.1, 1.55), (0.8, 0.5, 0.8), "frame")
        for k in (-0.7, 0, 0.7):
            m.cyl((x + k, s * 2.9, 2.2), 0.22, 0.22, 0.7, "steel", segs=8)
    m.box((x, 0, 2.0), (1.2, 5.8, 0.6), "frame")  # traviesa
    for wx in (-1.9, 1.9):
        m.cyl((x + wx, 0, 1.55), 0.22, 0.22, 5.4, "steel", axis='Y', segs=10)
        for s in (-1, 1):
            m.cyl((x + wx, s * 2.4, 1.55), 1.5, 1.5, 0.45, "wheel", axis='Y', segs=16)
            m.cyl((x + wx, s * 2.2, 1.55), 1.62, 1.62, 0.1, "wheel", axis='Y', segs=16)

def ladder(m, x, y, z0, z1, key="grating", w=1.4):
    for dx in (-w / 2, w / 2):
        m.box((x + dx, y, (z0 + z1) / 2), (0.12, 0.12, z1 - z0), key)
    k = z0 + 0.4
    while k < z1:
        m.box((x, y, k), (w, 0.1, 0.1), key)
        k += 1.2

# ------------------------------------------------------------------------------ VAGÓN CISTERNA (L 36)
def build_tank():
    c = new_prop("TankCar")
    m = Mesh("TankCar_Main")
    L = 36
    for bx in (-L / 2 + 5, L / 2 - 5):
        bogie(m, bx)
    m.box((0, 0, 2.6), (L + 1.0, 1.4, 1.0), "frame")           # viga central
    for e in (-1, 1):
        m.box((e * (L / 2 - 0.4), 0, 3.0), (2.6, 8.0, 0.3), "grating")   # plataformas de los extremos
        m.box((e * (L / 2 + 0.9), 0, 2.5), (0.9, 1.0, 0.6), "frame")      # enganche
        m.cyl((e * (L / 2 + 1.5), 0, 2.5), 0.35, 0.35, 0.6, "steel", axis='X', segs=10)
        for s in (-1, 1):
            m.cyl((e * (L / 2 + 0.7), s * 2.6, 2.6), 0.45, 0.45, 0.9, "steel", axis='X', segs=12)  # topes
            ladder(m, e * (L / 2 - 1.2), s * 4.55, 3.0, 10.5, "yellow", 1.2)
        # barandillas de la plataforma
        for s in (-1, 1):
            m.box((e * (L / 2 - 0.4), s * 3.9, 4.4), (2.4, 0.1, 0.1), "yellow")
            m.box((e * (L / 2 + 0.75), s * 3.9, 3.7), (0.1, 0.1, 1.4), "yellow")
    # volante de freno
    m.cyl((L / 2 + 0.6, 1.6, 5.6), 0.8, 0.8, 0.12, "black", axis='X', segs=16)
    # cuba con fondos abombados
    m.cyl((0, 0, 7.4), 4.4, 4.4, L - 3.0, "tank", axis='X', segs=40)
    for e in (-1, 1):
        m.sphere((e * (L / 2 - 1.5), 0, 7.4), 4.4, "tank", scale=(0.42, 1, 1), segs=40, rings=16)
    for k in (-L / 3, 0, L / 3):
        m.cyl((k, 0, 7.4), 4.52, 4.52, 0.35, "tank_dark", axis='X', segs=40)
    # cuna de apoyo de la cuba
    for e in (-1, 1):
        m.box((e * (L / 2 - 6), 0, 3.6), (1.0, 6.2, 1.4), "frame")
    # domo con tapa y válvulas
    m.cyl((0, 0, 11.9), 1.6, 1.6, 1.2, "tank", segs=24)
    m.cyl((0, 0, 12.6), 1.2, 1.0, 0.3, "steel", segs=20)
    m.cyl((0.6, 0.7, 12.9), 0.18, 0.18, 0.5, "steel", segs=8)
    # pasarela con rejilla y barandilla alrededor del domo
    m.box((0, 0, 11.75), (6.0, 4.0, 0.12), "grating")
    for s in (-1, 1):
        m.box((0, s * 2.0, 12.9), (6.0, 0.1, 0.1), "yellow")
        for k in (-2.9, 0, 2.9):
            m.box((k, s * 2.0, 12.35), (0.1, 0.1, 1.2), "yellow")
        # escalerilla lateral al domo
        ladder(m, 2.2, s * 4.5, 3.2, 11.6, "yellow", 1.0)
        # banda amarilla vertical y placa de peligro (motivos propios, sin marcas reales)
        m.box((-L / 2 + 2.2, s * 4.42, 7.3), (0.45, 0.2, 5.4), "yellow")
        m.box((0, s * 4.43, 7.4), (3.0, 0.15, 2.2), "placard")
    ob = m.finish(c, bevel=0.03, bevel_segs=1)
    return [ob]

# ------------------------------------------------------------------------------ VAGÓN CERRADO (L 34)
def build_box(door_open=False):
    kind = "BoxCar_open" if door_open else "BoxCar"
    c = new_prop(kind)
    m = Mesh(kind + "_Main")
    L = 34
    for bx in (-L / 2 + 5, L / 2 - 5):
        bogie(m, bx)
    m.box((0, 0, 2.6), (L + 0.6, 1.4, 1.0), "frame")
    m.box((0, 0, 7.9), (L, 8.8, 11.4), "boxcar")
    # techo ligeramente abombado con pasarela de tablas
    prof = []
    for k in range(9):
        a = math.pi * k / 8
        prof.append((math.cos(a) * 4.6, 13.6 + math.sin(a) * 0.55))
    m.poly_strip([[(-L / 2 - 0.25, y, z) for (y, z) in prof[::-1]], [(L / 2 + 0.25, y, z) for (y, z) in prof[::-1]]], "boxroof")
    m.box((0, 0, 14.35), (L, 1.8, 0.18), "wood")
    for s in (-1, 1):
        k = -L / 2 + 1.0
        while k < L / 2 - 0.8:
            m.box((k, s * 4.48, 7.9), (0.3, 0.25, 11.4), "boxcar")
            k += 2.6
        off = 3.5 if door_open else 0
        m.box((off, s * 4.7, 7.3), (7.0, 0.3, 9.8), "boxroof")
        for dz in (3.4, 7.3, 11.2):
            m.box((off, s * 4.88, dz), (7.0, 0.1, 0.25), "frame")
        m.box((0, s * 4.8, 12.45), (16.0, 0.15, 0.3), "frame")
        m.box((0, s * 4.8, 2.4), (16.0, 0.15, 0.3), "frame")
        m.box((-L / 2 + 5, s * 4.62, 10.2), (5.0, 0.1, 2.0), "placard")
        for e in (-1, 1):
            ladder(m, e * (L / 2 - 1.0), s * 4.7, 2.6, 13.4, "grating", 1.2)
    for e in (-1, 1):
        m.box((e * (L / 2 + 0.9), 0, 2.5), (0.9, 1.0, 0.6), "frame")
        for s in (-1, 1):
            m.cyl((e * (L / 2 + 0.5), s * 2.6, 2.6), 0.45, 0.45, 0.9, "steel", axis='X', segs=12)
    m.cyl((L / 2 + 0.15, 2.0, 12.0), 0.8, 0.8, 0.12, "black", axis='X', segs=16)
    if door_open:
        m.box((0, 0, 2.3), (6.5, 8.4, 0.2), "wood")  # piso visible
    ob = m.finish(c, bevel=0.03, bevel_segs=1)
    return [ob]

# ------------------------------------------------------------------------------ CONTENEDOR (L 20)
def build_container():
    c = new_prop("Container")
    m = Mesh("Container_Paint")
    L, W, H = 20, 8, 8.6
    # laterales ondulados (perfil trapezoidal)
    for s in (-1, 1):
        prof = []
        x = -L / 2 + 0.5
        while x < L / 2 - 0.5:
            prof += [(x, 0), (x + 0.25, 0.22), (x + 0.75, 0.22), (x + 1.0, 0)]
            x += 1.0
        verts_b = [(px, s * (W / 2 - 0.25 + d), 0.35) for (px, d) in prof]
        verts_t = [(px, s * (W / 2 - 0.25 + d), H - 0.35) for (px, d) in prof]
        rings = [verts_b, verts_t]
        vr = [[m.bm.verts.new(p) for p in r] for r in rings]
        fs = []
        for i in range(len(prof) - 1):
            fs.append(m.bm.faces.new((vr[0][i], vr[0][i + 1], vr[1][i + 1], vr[1][i])))
        m._tag(fs, "cont_paint")
    m.box((0, 0, H / 2), (L - 1.0, W - 0.6, H - 0.7), "cont_paint")  # cuerpo interior (cierra el volumen)
    for (x, y) in ((-1, -1), (-1, 1), (1, -1), (1, 1)):
        m.box((x * (L / 2 - 0.25), y * (W / 2 - 0.25), H / 2), (0.5, 0.5, H), "cont_paint")
        m.box((x * (L / 2 - 0.3), y * (W / 2 - 0.3), 0.25), (0.65, 0.65, 0.5), "steel")
        m.box((x * (L / 2 - 0.3), y * (W / 2 - 0.3), H - 0.25), (0.65, 0.65, 0.5), "steel")
    for y in (-1, 1):
        m.box((0, y * (W / 2 - 0.2), 0.2), (L, 0.4, 0.4), "cont_paint")
        m.box((0, y * (W / 2 - 0.2), H - 0.2), (L, 0.4, 0.4), "cont_paint")
    m.box((0, 0, H - 0.05), (L - 0.4, W - 0.4, 0.15), "cont_paint")
    # puertas con barras de cierre y manillas
    for e in (-1, 1):
        m.box((e * (L / 2 - 0.15), 0, H / 2), (0.15, W - 0.5, H - 0.7), "cont_paint")
        for yy in (-2.6, -1.2, 1.2, 2.6):
            m.cyl((e * (L / 2 + 0.05), yy, H / 2), 0.09, 0.09, H - 0.9, "steel", segs=8)
            m.box((e * (L / 2 + 0.12), yy + 0.25, H * 0.42), (0.1, 0.5, 0.12), "steel")
        m.box((e * (L / 2 + 0.02), 0, H / 2), (0.08, 0.12, H - 0.9), "steel")
    ob = m.finish(c, bevel=0.02, bevel_segs=1)
    return [ob]

# ------------------------------------------------------------------------------ VEHÍCULOS
def arch_profile(L, z0, wheels, r_arch, top):
    """Perfil lateral (x, z) de la carrocería con pasos de rueda, de delante (+X) hacia atrás."""
    pts = [(L / 2, z0)]
    for wx in sorted(wheels, reverse=True):
        pts.append((wx + r_arch, z0))
        for k in range(1, 8):
            a = math.pi * k / 8
            pts.append((wx + math.cos(a) * r_arch, z0 + math.sin(a) * r_arch * 0.95))
        pts.append((wx - r_arch, z0))
    pts.append((-L / 2, z0))
    pts += top
    return pts

def build_car(kind):
    c = new_prop("Car_" + kind)
    paint = Mesh("Car_%s_Paint" % kind)
    main = Mesh("Car_%s_Main" % kind)
    glass = Mesh("Car_%s_Glass" % kind)
    neon = Mesh("Car_%s_Neon" % kind)
    pk = "bus_paint" if kind in ("bus", "truck") else "car_paint"
    if kind == "sedan":
        L, W, wr, wx = 9.6, 4.4, 1.12, 3.0
        body = arch_profile(L, 0.75, (wx, -wx), 1.4, [(-L / 2 - 0.1, 1.5), (-L / 2, 2.55), (-3.9, 2.85), (3.2, 2.85), (L / 2 - 0.05, 2.45), (L / 2 + 0.1, 1.5)])
        paint.prism(body, -W / 2, W / 2, pk)
        gh = [(2.2, 2.8), (0.9, 4.35), (-1.9, 4.42), (-3.55, 2.8)]
        glass.prism(gh, -W / 2 + 0.25, W / 2 - 0.25, "glass")
        paint.prism([(1.0, 4.3), (0.85, 4.6), (-1.95, 4.65), (-1.95, 4.35)], -W / 2 + 0.3, W / 2 - 0.3, pk)  # techo
        for s in (-1, 1):  # pilares
            y = s * (W / 2 - 0.3)
            paint.box((-0.5, y, 3.6), (0.3, 0.14, 1.6), pk)
            for (p0, p1) in (((2.2, 2.8), (0.9, 4.4)), ((-1.9, 4.4), (-3.55, 2.8))):
                d = Vector((p1[0] - p0[0], 0, p1[1] - p0[1]))
                rot = Matrix.Rotation(math.atan2(d.x, d.z), 4, 'Y')
                paint.box(((p0[0] + p1[0]) / 2, y, (p0[1] + p1[1]) / 2), (0.28, 0.14, d.length), pk, rot=rot)
        for s in (-1, 1):
            main.box((0.6, s * 0.9, 2.4), (1.4, 1.2, 1.4), "seat")
            main.box((-1.8, 0, 2.4), (1.4, W - 1.4, 1.4), "seat")
        hz = 1.55
    elif kind == "pickup":
        L, W, wr, wx = 11, 4.8, 1.3, 3.6
        body = arch_profile(L, 0.95, (wx, -wx), 1.6, [(-L / 2 - 0.1, 1.8), (-L / 2, 3.2), (3.4, 3.2), (L / 2 - 0.05, 3.0), (L / 2 + 0.1, 1.8)])
        paint.prism(body, -W / 2, W / 2, pk)
        paint.prism([(3.4, 3.2), (2.4, 5.7), (0.2, 5.8), (0.2, 3.2)], -W / 2 + 0.1, W / 2 - 0.1, pk)  # cabina
        glass.prism([(3.25, 3.4), (2.35, 5.45), (0.4, 5.5), (0.4, 3.4)], -W / 2 + 0.05, W / 2 - 0.05, "glass")
        main.box((-2.85, 0, 3.25), (5.3, W - 0.6, 0.15), "grating")  # caja
        for s in (-1, 1):
            paint.box((-2.85, s * (W / 2 - 0.15), 3.9), (5.5, 0.3, 1.4), pk)
        paint.box((-L / 2 + 0.15, 0, 3.9), (0.3, W, 1.4), pk)
        hz = 2.0
    elif kind == "van":
        L, W, wr, wx = 12, 5.2, 1.25, 4.0
        body = arch_profile(L, 0.95, (wx, -wx), 1.55, [(-L / 2, 1.6), (-L / 2, 8.1), (3.6, 8.2), (L / 2 - 0.3, 5.0), (L / 2 + 0.6, 4.2), (L / 2 + 0.7, 1.6)])
        paint.prism(body, -W / 2, W / 2, pk)
        glass.prism([(3.5, 7.95), (L / 2 - 0.2, 5.05), (L / 2 - 0.25, 4.95), (3.3, 4.95)], -W / 2 - 0.03, W / 2 + 0.03, "glass")
        glass.box((L / 2 + 0.1, 0, 6.3), (0.1, W - 0.8, 2.4), "glass")
        hz = 2.0
    elif kind == "truck":
        L, W, wr = 22, 6.6, 1.5
        main.box((0, 0, 2.3), (L, 2.6, 1.0), "frame")
        cab = [(L / 2, 1.6), (L / 2 + 0.2, 6.0), (L / 2 - 0.3, 10.0), (L / 2 - 5.5, 10.0), (L / 2 - 5.5, 1.6)]
        paint.prism(cab, -W / 2, W / 2, "bus_paint")
        glass.prism([(L / 2 + 0.05, 6.3), (L / 2 - 0.3, 9.5), (L / 2 - 2.2, 9.5), (L / 2 - 2.2, 6.3)], -W / 2 - 0.03, W / 2 + 0.03, "glass")
        main.box((-L / 2 + 8, 0, 8.0), (16.0, W + 0.4, 10.0), "steel")   # caja de carga (aluminio sucio)
        for k in range(8):
            for s in (-1, 1):
                main.box((-L / 2 + 0.6 + k * 2.1, s * (W / 2 + 0.25), 8.0), (0.25, 0.2, 10.0), "steel")
        for s in (-1, 1):
            main.box((L / 2 - 6.5, s * (W / 2 - 0.2), 3.0), (2.6, 0.9, 1.4), "chrome")  # depósito
        hz = 2.4
        wheels_x = (-L / 2 + 2.4, -L / 2 + 5.0, L / 2 - 2.8)
    elif kind == "bus":
        L, W, wr = 32, 7.4, 1.6
        prof = [(L / 2 + 0.1, 1.6), (L / 2 + 0.25, 9.6), (L / 2 - 0.4, 10.6), (-L / 2 + 0.4, 10.6), (-L / 2, 9.8), (-L / 2, 1.6)]
        paint.prism(prof, -W / 2, W / 2, "bus_paint")
        for s in (-1, 1):
            glass.box((-1.0, s * (W / 2 + 0.02), 7.6), (L - 7.5, 0.1, 2.9), "glass")
            for k in range(9):
                paint.box((-L / 2 + 3.8 + k * 3.2, s * (W / 2 + 0.06), 7.6), (0.3, 0.1, 3.0), "bus_paint")
            main.box((0, s * (W / 2 + 0.04), 4.8), (L, 0.08, 0.35), "black")
        glass.box((L / 2 + 0.2, 0, 7.4), (0.12, W - 0.8, 3.6), "glass")
        glass.box((L / 2 - 3.4, -W / 2 - 0.03, 5.6), (2.3, 0.1, 7.6), "glass")
        glass.box((-L / 2 - 0.03, 0, 7.6), (0.1, W - 1.2, 2.8), "glass")
        hz = 2.4
        wheels_x = (-L / 2 + 5, L / 2 - 6)
    # ruedas
    if kind in ("sedan", "pickup", "van"):
        wheels_x = (wx, -wx)
        ww = 1.0
    else:
        ww = 1.3
    for px in wheels_x:
        for s in (-1, 1):
            wheelset(main, px, s * (W / 2 - 0.45), wr, wr, ww)
            if kind in ("truck", "bus") and px < 0:
                wheelset(main, px, s * (W / 2 - 1.5), wr, wr, ww)
    # parachoques, rejilla, faros, pilotos, retrovisores, matrícula en blanco
    for e in (-1, 1):
        main.box((e * (L / 2 + 0.15), 0, hz - 0.3), (0.35, W - 0.3, 0.6), "chrome" if kind in ("sedan", "pickup") else "black")
        for s in (-1, 1):
            if e > 0:
                neon.box((L / 2 + 0.08, s * (W / 2 - 0.85), hz + 0.5), (0.12, 0.9, 0.45), "neon")
            else:
                main.box((-L / 2 - 0.06, s * (W / 2 - 0.7), hz + 0.5), (0.12, 0.6, 0.5), "tail")
        main.box((e * (L / 2 + 0.05), 0, hz + 0.05), (0.1, 1.4, 0.4), "placard")
    main.box((L / 2 + 0.05, 0, hz + 0.6), (0.1, W * 0.4, 0.6), "black")  # rejilla
    for s in (-1, 1):
        my = {"sedan": 1.2, "pickup": 2.6, "van": L / 2 - 1.0, "truck": L / 2 - 0.4, "bus": L / 2 - 0.3}[kind]
        mz = {"sedan": 3.0, "pickup": 3.8, "van": 5.4, "truck": 7.0, "bus": 8.6}[kind]
        main.box((my, s * (W / 2 + 0.35), mz), (0.3, 0.5, 0.4), "black")
    main.box((0, 0, hz - 0.9 if hz > 1.6 else 0.9), (L - 1.0, W - 1.0, 0.3), "black")  # bajos
    obs = [paint.finish(c, bevel=0.12, smooth_angle=40), main.finish(c, bevel=0.02, bevel_segs=1),
           glass.finish(c), neon.finish(c)]
    return obs

# ------------------------------------------------------------------------------ MOBILIARIO URBANO
def build_lamp():
    """Farola de 16 de alto con brazo hacia +X (igual que street_lamp de detail.py)."""
    c = new_prop("StreetLamp")
    m = Mesh("StreetLamp_Main")
    m.cyl((0, 0, 0.6), 0.8, 0.65, 1.2, "iron", segs=16)
    m.cyl((0, 0, 1.4), 0.55, 0.4, 0.4, "iron", segs=16)
    m.cyl((0, 0, 8.6), 0.3, 0.22, 14.4, "iron", segs=12)
    for z in (4.0, 15.2):
        m.cyl((0, 0, z), 0.4, 0.4, 0.3, "iron", segs=12)
    m.box((1.6, 0, 15.9), (3.4, 0.3, 0.3), "iron")
    m.box((0.9, 0, 15.2), (1.4, 0.2, 0.2), "iron", rot=Matrix.Rotation(math.radians(35), 4, 'Y'))
    m.cyl((3.6, 0, 15.7), 0.2, 0.9, 0.8, "iron", segs=14)
    m.cyl((3.6, 0, 16.2), 0.15, 0.15, 0.3, "iron", segs=8)
    neon = Mesh("StreetLamp_Neon")
    neon.cyl((3.6, 0, 15.2), 0.75, 0.6, 0.25, "neon", segs=14)
    return [m.finish(c, bevel=0.03, smooth_angle=40), neon.finish(c)]

def build_bench():
    c = new_prop("Bench")
    m = Mesh("Bench_Main")
    for k in range(3):
        m.box((0, -0.7 + k * 0.6, 1.9), (6.0, 0.5, 0.18), "wood")
    for k in range(2):
        m.box((0, 0.9, 2.5 + k * 0.6), (6.0, 0.16, 0.45), "wood")
    for sx in (-2.6, 2.6):
        m.box((sx, 0, 0.9), (0.18, 1.8, 0.16), "iron")
        m.box((sx, -0.8, 0.9), (0.18, 0.16, 1.8), "iron")
        m.box((sx, 0.85, 1.6), (0.18, 0.16, 3.2), "iron")
        m.box((sx, 0, 1.75), (0.18, 2.0, 0.14), "iron")
        m.box((sx, -0.6, 2.6), (0.18, 0.9, 0.14), "iron")
    return [m.finish(c, bevel=0.04, smooth_angle=40)]

def build_barrel():
    c = new_prop("Barrel")
    p = Mesh("Barrel_Paint")
    p.cyl((0, 0, 1.8), 1.38, 1.38, 3.5, "barrel_paint", segs=24)
    m = Mesh("Barrel_Main")
    for z in (0.08, 0.9, 2.7, 3.55):
        m.cyl((0, 0, z), 1.45, 1.45, 0.16, "steel", segs=24)
    m.cyl((0.6, 0.3, 3.58), 0.22, 0.22, 0.1, "steel", segs=10)
    return [p.finish(c, bevel=0.03, smooth_angle=40), m.finish(c, smooth_angle=40)]

def build_stall():
    """Puesto del mercado: mostrador de tablas, postes, toldo de lona (color del mapa) y cajas de fruta."""
    c = new_prop("MarketStall")
    m = Mesh("MarketStall_Main")
    m.box((0, 0, 1.5), (8.0, 2.8, 3.0), "wood")
    m.box((0, 0, 3.12), (8.4, 3.2, 0.25), "wood")
    for gx in (-3.8, 3.8):
        for gy in (-1.2, 2.6):
            m.box((gx, gy, 4.0), (0.38, 0.38, 8.0), "wood")
        m.box((gx, 0.7, 7.7), (0.3, 4.2, 0.3), "wood")
    for k in range(4):
        m.box((-3 + k * 2, -0.4, 3.5), (1.7, 1.2, 0.55), "wood")
    fruit = ("tail", "yellow", "leaves", "tail")
    for k in range(4):
        for j in range(3):
            m.sphere((-3.5 + k * 2 + j * 0.5, -0.4 + (j % 2) * 0.3, 3.95), 0.32, fruit[k], segs=8, rings=6)
    p = Mesh("MarketStall_Paint")
    # toldo inclinado con faldón delantero ondulado
    p.box((0, 0.7, 8.6), (9.2, 5.2, 0.18), "canvas", rot=Matrix.Rotation(math.radians(-14), 4, 'X'))
    for k in range(9):
        p.box((-4.1 + k * 1.02, -1.85, 7.85), (0.9, 0.08, 0.9), "canvas")
    return [m.finish(c, bevel=0.03, smooth_angle=40), p.finish(c, smooth_angle=40)]

def build_fountain():
    """Fuente de plaza: pilón de piedra de 16 de diámetro, columna, taza y remate de latón."""
    c = new_prop("Fountain")
    m = Mesh("Fountain_Main")
    m.cyl((0, 0, 1.15), 8.0, 8.0, 2.3, "stone", segs=40)
    m.cyl((0, 0, 2.45), 8.3, 8.3, 0.3, "stone", segs=40)
    m.cyl((0, 0, 0.15), 8.4, 8.4, 0.3, "stone", segs=40)
    m.cyl((0, 0, 2.5), 7.2, 7.2, 0.12, "water", segs=40)
    m.cyl((0, 0, 3.4), 1.6, 1.1, 1.8, "stone", segs=20)
    m.cyl((0, 0, 5.6), 1.1, 1.1, 2.6, "stone", segs=20)
    m.cyl((0, 0, 7.3), 1.1, 3.0, 0.8, "stone", segs=24)
    m.cyl((0, 0, 7.8), 3.0, 3.0, 0.2, "water", segs=24)
    m.sphere((0, 0, 8.6), 0.8, "brass", segs=14, rings=10)
    for k in range(8):
        a = k * math.tau / 8
        m.cyl((math.cos(a) * 2.8, math.sin(a) * 2.8, 7.2), 0.12, 0.12, 0.6, "brass", segs=8)
    return [m.finish(c, bevel=0.04, smooth_angle=45)]

# ------------------------------------------------------------------------------ construir y hornear todo
builders = [build_pine, build_leafy, build_tank, lambda: build_box(False), lambda: build_box(True), build_container]
builders += [(lambda k: (lambda: build_car(k)))(k) for k in ("sedan", "pickup", "van", "truck", "bus")]
builders += [build_lamp, build_bench, build_barrel, build_stall, build_fountain]
only = os.environ.get("GG_PROP_ONLY")
report = []
for b in builders:
    obs = b()
    for ob in obs:
        if ob.name.endswith(("_Glass", "_Neon")):
            continue
        tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
        assert tris < 19000, f"{ob.name}: {tris} triángulos (límite de Roblox 20 000 por malla)"
        size = RES if max(ob.dimensions) > 12 else RES // 2
        if only and only not in ob.name:
            continue
        path = bake_object(ob, size)
        report.append((ob.name, tris, size))
        print(f"[GGPROPS] {ob.name}: {tris} triángulos, textura {size}px")

bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "props.blend"))
for o in bpy.context.view_layer.objects:
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "GGProps.glb"), export_format='GLB', use_selection=True,
                          export_apply=True, export_image_format='AUTO')
with open(os.path.join(OUT, "props_report.txt"), "w", encoding="utf-8") as f:
    for r in report:
        f.write("%s\t%d\t%d\n" % r)
print("[GGPROPS] OK", len(report), "mallas horneadas")
