# build_maps.py — genera en Blender los 3 mapas originales de GUN GAME y el escenario del menú.
# Uso: blender -b --factory-startup --python build_maps.py -- <carpeta_salida>
# Salida: maps.json (para tools/build_assets.luau), GunGameMaps.blend y vistas previas PNG.
import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
from gglib import *
import maps_v2  # mapas detallados (versión 2): Frontera y Prueba 59

MAP_SCALE = 2.0  # tamaño de los mapas (x2 en horizontal; la altura de pisos y puertas no cambia)
OUT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else os.path.dirname(os.path.abspath(__file__))
os.makedirs(OUT, exist_ok=True)

# ------------------------------------------------------------------ edificio genérico
def building(x0, y0, x1, y1, floors=2, color="#c9b79c", mat="Plaster", trim="#6b4f3a", H=10, balcony=True,
             back_door=True, name="Building", roofcol="#6e6258", interior=True):
    """Edificio con interiores, puertas, ventanas, escalera interior, balcón y azotea.
    El frente (calle) es el muro en y0 (mira hacia -Y)."""
    W, D = x1 - x0, y1 - y0
    floor_holes(x0, y0, x1, y1, 0.3, t=0.3, color="#8b7d6b", mat="WoodPlanks", name=name + "Floor")
    stair_len = 1.7 * H
    for f in range(floors):
        z = f * H
        # muros con huecos (puerta solo en planta baja; ventanas en todos)
        def openings(L, door=False, extra_door=None):
            ops = []
            if door:
                ops.append((L / 2 - 2.5, 5, 0, 7.2))
            if extra_door is not None:
                ops.append((extra_door, 5, 0, 7.2))
            for q in (0.18, 0.82):
                c = L * q - 2
                if all(abs(c + 2 - (o[0] + o[1] / 2)) > 6 for o in ops) and c > 1 and c + 4 < L - 1:
                    ops.append((c, 4, 3.2, 7.2))
            return ops
        front_door = f == 0
        bal_door = (f > 0 and balcony)
        wall(x0, y0, x1, y0, z, H, openings=openings(W, front_door or bal_door), color=color, mat=mat, name=name + "Wall")
        wall(x0, y1, x1, y1, z, H, openings=openings(W, f == 0 and back_door), color=color, mat=mat, name=name + "Wall")
        wall(x0, y0, x0, y1, z, H, openings=openings(D, f == 0 and D > 14), color=color, mat=mat, name=name + "Wall")
        wall(x1, y0, x1, y1, z, H, openings=openings(D), color=color, mat=mat, name=name + "Wall")
        # molduras
        box(x0 - 0.4, y0 - 0.6, z + H - 0.6, x1 + 0.4, y0 - 0.1, z + H, trim, "Wood", name=name + "Trim")
        if f > 0 or floors == 1:
            pass
        # forjado superior (con hueco de escalera) o azotea
        top = z + H
        if f < floors - 1:
            hole = (x0 + 1.2, y1 - 6.2, x0 + 2 + stair_len, y1 - 0.8)
            floor_holes(x0 + 0.5, y0 + 0.5, x1 - 0.5, y1 - 0.5, top, t=1.0, holes=[hole], color="#8b7d6b", mat="WoodPlanks", name=name + "Slab")
            if interior:
                stairs(x0 + 2 + stair_len, y1 - 3.5, z + 0.3, x0 + 2, y1 - 3.5, top, 4.2, "#7a5f45", "WoodPlanks")
                # barandilla del hueco
                box(x0 + 2 + stair_len, y1 - 6.4, top, x0 + 2.6 + stair_len, y1 - 0.8, top + 3.2, trim, "Wood", name="StairRail")
        else:
            box(x0 - 0.5, y0 - 0.5, top - 1, x1 + 0.5, y1 + 0.5, top, roofcol, "Concrete", name=name + "Roof")
            for (a, b, c, d) in ((x0 - 0.5, y0 - 0.5, x1 + 0.5, y0 + 0.3), (x0 - 0.5, y1 - 0.3, x1 + 0.5, y1 + 0.5),
                                 (x0 - 0.5, y0 - 0.5, x0 + 0.3, y1 + 0.5), (x1 - 0.3, y0 - 0.5, x1 + 0.5, y1 + 0.5)):
                box(a, b, top, c, d, top + 1.6, color, mat, name=name + "Parapet")
        # cobertura interior
        if interior:
            box(x0 + W * 0.55, y0 + D * 0.35, z + 0.3, x0 + W * 0.55 + 5, y0 + D * 0.35 + 2.5, z + 3.4, "#7b5a3c", "Wood", name="Counter")
            crate(x1 - 3.5, y0 + 3.5, z + 0.3, 3)
        if f > 0 and balcony:
            box(x0 + W / 2 - 7, y0 - 4, z - 0.6, x0 + W / 2 + 7, y0, z + 0.4, "#8b7d6b", "WoodPlanks", name="Balcony")
            box(x0 + W / 2 - 7, y0 - 4, z + 0.4, x0 + W / 2 + 7, y0 - 3.6, z + 3.4, trim, "Wood", name="BalconyRail")
            box(x0 + W / 2 - 7, y0 - 4, z + 0.4, x0 + W / 2 - 6.6, y0, z + 3.4, trim, "Wood", name="BalconyRail")
            box(x0 + W / 2 + 6.6, y0 - 4, z + 0.4, x0 + W / 2 + 7, y0, z + 3.4, trim, "Wood", name="BalconyRail")
            lamp(x0 + W / 2, y0 - 0.8, z + 8, "#ffcf8a", 16, 0.8, 0.5)
        lamp(x0 + W / 2, y0 + D / 2, z + H - 1.6, "#ffe2b0", 22, 0.9, 0.6)

# ==================================================================== MAPA 1: MAREA NEGRA
# Mega yate de lujo (diseño propio inspirado en las fotos de referencia: piscina de popa con
# escalera ancha iluminada, salón interior de madera con techo artesonado, pasillos laterales bajo
# voladizo con puertas estancas, salón superior, puente de mando con parabrisas y mástil de radar).
# Coordenadas "de plano": X e Y se multiplican por MAP_SCALE; Z (alturas) no.
#   z = 1  cubierta inferior (máquinas, pasillos)   z = 11 cubierta principal
#   z = 22 cubierta superior (salón alto)           z = 31 cubierta del puente
WH, NAVY, TEAK, BLUE = "#f2f0ea", "#1d2a44", "#b9733f", "#2f5fb3"
WIN = "#3f5468"          # cristal oscuro de las ventanas
CREAM = "#ece4d6"        # techos interiores y voladizos
WOOD_IN = "#6b4429"      # madera noble del interior
MARBLE = "#e7e2da"

def F(x0, y0, z0, x1, y1, z1, color, mat="SmoothPlastic", name="Struct", **kw):
    """Caja estructural: siempre crece con la escala del mapa."""
    kw.setdefault("scale", "force")
    return box(x0, y0, z0, x1, y1, z1, color, mat, name=name, **kw)

def prop(cx, cy, z0, sx, sy, h, color, mat="SmoothPlastic", name="Prop", yaw=0, **kw):
    """Mobiliario de tamaño real (studs): centro en coordenadas de plano, medidas reales."""
    kw.setdefault("scale", "none")
    return part(name, "Block", (cx, cy, z0 + h / 2), (sx, sy, h), color, mat, rot=(0, 0, yaw), **kw)

def disc(cx, cy, z, d, thick, color, mat="SmoothPlastic", name="Disc", scale="none", **kw):
    """Cilindro vertical (eje Z) centrado en z."""
    return part(name, "Cylinder", (cx, cy, z), (thick, d, d), color, mat, rot=(0, 90, 0), scale=scale, **kw)

def tilt(deg):
    """Ángulo de plano equivalente a una inclinación real (la escala horizontal x2 la aplana)."""
    return math.degrees(math.atan(MAP_SCALE * math.tan(math.radians(deg))))

def glazed(x0, y0, x1, y1, z0, h, doors=(), wins=(), color=WH, mat="SmoothPlastic", t=0.6, name="SuperWall",
           dh=7.5, mull=4.0, frame="#2a2d33"):
    """Muro con puertas [(desde, ancho)] y ventanas acristaladas [(desde, ancho, abajo, arriba)]."""
    ops = [(o, w, 0, dh) for (o, w) in doors] + [tuple(wv) for wv in wins]
    wall(x0, y0, x1, y1, z0, h, t=t, openings=ops, color=color, mat=mat, name=name)
    dx, dy = x1 - x0, y1 - y0
    L = math.hypot(dx, dy)
    ux, uy = dx / L, dy / L
    yaw = math.degrees(math.atan2(dy, dx))
    for (o, w, b, tp) in wins:
        c = o + w / 2
        part("Window", "Block", (x0 + ux * c, y0 + uy * c, z0 + (b + tp) / 2), (w, 0.12, tp - b), WIN, "Glass",
             rot=(0, 0, yaw), transp=0.45, refl=0.3, scale="force")
        n = max(1, round(w / mull))
        for i in range(1, n):
            ci = o + w * i / n
            part("Mullion", "Block", (x0 + ux * ci, y0 + uy * ci, z0 + (b + tp) / 2), (0.18, t * 0.8, tp - b), frame, "Metal",
                 rot=(0, 0, yaw), scale="force")
        part("Sill", "Block", (x0 + ux * c, y0 + uy * c, z0 + b - 0.1), (w, t * 1.2, 0.2), frame, "Metal", rot=(0, 0, yaw), scale="force")
    for (o, w) in doors:
        for side in (o - 0.1, o + w + 0.1):
            part("DoorFrame", "Block", (x0 + ux * side, y0 + uy * side, z0 + dh / 2), (0.2, t * 1.3, dh), frame, "Metal",
                 rot=(0, 0, yaw), scale="force")
        c = o + w / 2
        part("DoorFrame", "Block", (x0 + ux * c, y0 + uy * c, z0 + dh + 0.1), (w + 0.4, t * 1.3, 0.25), frame, "Metal",
             rot=(0, 0, yaw), scale="force")

def seg(p, q, z0, z1, t, color, mat="SmoothPlastic", name="Seg", **kw):
    """Caja entre dos puntos del plano (para bordes curvos)."""
    dx, dy = q[0] - p[0], q[1] - p[1]
    kw.setdefault("scale", "force")
    return part(name, "Block", ((p[0] + q[0]) / 2, (p[1] + q[1]) / 2, (z0 + z1) / 2), (math.hypot(dx, dy) + 0.08, t, z1 - z0),
                color, mat, rot=(0, 0, math.degrees(math.atan2(dy, dx))), **kw)

def half_ellipse(cx, a, b, n=18):
    """Puntos de media elipse hacia -X (popa redondeada) de semiejes a (X) y b (Y)."""
    return [(cx - a * math.cos(math.radians(-90 + 180 * i / n)), b * math.sin(math.radians(-90 + 180 * i / n))) for i in range(n + 1)]

def round_cap(cx, a, b, z, t, color, mat, name):
    """Relleno del voladizo redondeado (franjas) bajo el borde curvo."""
    N = 16
    for i in range(N):
        xa, xb = cx - a * i / N, cx - a * (i + 1) / N
        k = (i + 0.7) / N
        hw = b * math.sqrt(max(0.0, 1 - k * k))
        F(xb, -hw, z - t, xa, hw, z, color, mat, name=name)

def fascia_line(pts, ztop, h=1.6, closed=False):
    """Canto blanco de la cubierta con franja azul (como en las fotos)."""
    for i in range(len(pts) - 1):
        seg(pts[i], pts[i + 1], ztop - h, ztop, 0.5, WH, name="Fascia")
        seg(pts[i], pts[i + 1], ztop - h * 0.55, ztop - h * 0.3, 0.56, BLUE, name="FasciaStripe", collide=False)

def slope_rail(x0, y0, z0, x1, y1, z1, h=3.0):
    """Barandilla de cristal inclinada que sigue una escalera."""
    dx, dy, dz = x1 - x0, y1 - y0, z1 - z0
    Lh = math.hypot(dx, dy)
    yaw = math.degrees(math.atan2(dy, dx))
    pitch = -math.degrees(math.atan2(dz, Lh))
    L = math.hypot(Lh, dz)
    cx, cy, cz = (x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2
    part("Rail", "Block", (cx, cy, cz + h), (L, 0.25, 0.25), "#d8d8d8", "Metal", rot=(0, pitch, yaw), scale="force")
    part("RailGlass", "Block", (cx, cy, cz + h / 2), (L, 0.12, h), "#a8d8ff", "Glass", rot=(0, pitch, yaw), transp=0.6, scale="force")

def step_lights(x0, y0, z0, x1, y1, z1, n=4):
    """Luces LED cálidas en los peldaños (escalera de la piscina, fotos)."""
    for i in range(n):
        t = (i + 0.5) / n
        lamp(x0 + (x1 - x0) * t, y0 + (y1 - y0) * t, z0 + (z1 - z0) * t + 0.5, "#ffc98a", 9, 0.7, 0.4)

def lounger(cx, cy, z, yaw=0):
    prop(cx, cy, z, 2.8, 7, 0.9, "#e9e4da", "SmoothPlastic", name="Lounger", yaw=yaw)
    prop(cx, cy, z + 0.9, 2.6, 6.6, 0.4, "#5d5a55", "Fabric", name="Cushion", yaw=yaw, collide=False)
    r = math.radians(yaw)
    bx_, by_ = -math.sin(r) * 1.25 / MAP_SCALE, math.cos(r) * 1.25 / MAP_SCALE
    part("Backrest", "Block", (cx + bx_, cy + by_, z + 1.9), (2.6, 2.6, 0.5), "#5d5a55", "Fabric", rot=(tilt(40), 0, yaw), scale="none")

def umbrella(cx, cy, z, d=10, color="#d6c8ac"):
    disc(cx, cy, z + 3.6, 0.35, 7.2, "#8a8a8a", "Metal", name="UmbrellaPole")
    disc(cx, cy, z + 7.25, d, 0.3, color, "Fabric", name="Umbrella", collide=False)
    disc(cx, cy, z + 7.55, d * 0.55, 0.3, color, "Fabric", name="Umbrella", collide=False)
    disc(cx, cy, z + 0.2, 2.2, 0.4, "#3b3b3b", "Metal", name="UmbrellaBase")

def planter(cx, cy, z, d=2.6, h=3, color=MARBLE):
    disc(cx, cy, z + h / 2, d, h, color, "Marble", name="Planter")
    ball(cx, cy, z + h + 1.0, 2.8, "#3f6b2a", "LeafyGrass", name="Plant", collide=False)
    for k in range(3):
        a = math.radians(k * 120 + 20)
        part("Leaf", "Block", (cx + math.cos(a) * 0.5 / MAP_SCALE, cy + math.sin(a) * 0.5 / MAP_SCALE, z + h + 1.8),
             (0.3, 0.9, 3.2), "#4f8a33", "LeafyGrass", rot=(tilt(25), 0, k * 120 + 20), scale="none", collide=False)

def sofa(cx, cy, z, length, yaw=0, color="#d9d1c3"):
    prop(cx, cy, z, length, 3, 1.4, color, "Fabric", name="Sofa", yaw=yaw)
    r = math.radians(yaw)
    ox, oy = -math.sin(r) * 1.2 / MAP_SCALE, math.cos(r) * 1.2 / MAP_SCALE
    prop(cx + ox, cy + oy, z + 1.4, length, 0.7, 1.4, color, "Fabric", name="SofaBack", yaw=yaw)
    for s in (-1, 1):
        ax, ay = math.cos(r) * s * (length / 2 - 0.35) / MAP_SCALE, math.sin(r) * s * (length / 2 - 0.35) / MAP_SCALE
        prop(cx + ax, cy + ay, z + 1.4, 0.7, 3, 0.7, color, "Fabric", name="SofaArm", yaw=yaw)

def lifering(x, y, z, face):
    """Salvavidas en la pared; face = +1/-1 hacia donde mira (eje Y)."""
    part("LifeRing", "Cylinder", (x, y, z), (0.3, 2.6, 2.6), "#ff6a1a", "SmoothPlastic", rot=(0, 0, 90), scale="none", collide=False)
    for k in range(4):
        a = math.radians(45 + 90 * k)
        prop(x + math.cos(a) * 0.95 / MAP_SCALE, y + face * 0.04, z + math.sin(a) * 0.95 - 0.3, 0.6, 0.36, 0.6, "#f4f4f4", "SmoothPlastic",
             name="LifeRingBand", collide=False)
    part("LifeRingHole", "Cylinder", (x, y + face * 0.1, z), (0.34, 1.3, 1.3), "#d9d6cf", "SmoothPlastic", rot=(0, 0, 90), scale="none", collide=False)

def vent(x, y, z, face):
    prop(x, y, z, 2.6, 0.3, 1.8, "#c9c9c4", "Metal", name="Vent", collide=False)
    for k in range(5):
        prop(x, y + face * 0.1, z + 0.25 + k * 0.32, 2.3, 0.3, 0.1, "#55585c", "Metal", name="VentSlat", collide=False)

def wall_light(x, y, z, face):
    prop(x, y + face * 0.05, z, 0.8, 0.4, 0.5, "#fff2d6", "Neon", name="WallLight", collide=False)
    lamp(x, y + face * 0.4, z, "#ffd9a0", 14, 0.7, 0.3)

def watertight_door(x, y, z, face):
    """Puerta estanca cerrada decorativa (marco + hoja con volante y cierres)."""
    if True:
        prop(x, y + face * 0.05, z, 4.6, 0.5, 7.6, "#d8d4cb", "Metal", name="WTFrame", collide=False)
        if True:
            prop(x, y + face * 0.25, z + 0.3, 3.8, 0.4, 6.9, "#e4e0d7", "Metal", name="WTDoor", collide=False)
            part("WTWheel", "Cylinder", (x, y + face * 0.55 / MAP_SCALE, z + 3.6), (0.25, 1.6, 1.6), "#9a9da1", "Metal", rot=(0, 0, 90), scale="none", collide=False)
            prop(x - 1.4 / MAP_SCALE, y + face * 0.4 / MAP_SCALE, z + 5.4, 0.3, 0.3, 0.9, "#9a9da1", "Metal", name="WTDog", collide=False)
            prop(x - 1.4 / MAP_SCALE, y + face * 0.4 / MAP_SCALE, z + 1.4, 0.3, 0.3, 0.9, "#9a9da1", "Metal", name="WTDog", collide=False)

# ------------------------------------------------------------------------------------------
def map_marea():
    reset()
    set_scale(MAP_SCALE)
    # mar azul profundo con reflejo moderado; ocho losas alrededor llevan el horizonte hasta ~3000 studs
    box(-500, -500, -40, 500, 500, 0, "#164e6e", "SmoothPlastic", name="Sea", folder="Water", collide=False, transp=0, refl=0.25)
    for ox in (-1000, 0, 1000):
        for oy in (-1000, 0, 1000):
            if ox or oy:
                box(ox - 500, oy - 500, -40, ox + 500, oy + 500, 0, "#164e6e", "SmoothPlastic", name="SeaFar", folder="Water", collide=False, transp=0, refl=0.25)

    # ============================================================ CASCO (colisión; la piel de mallas lo viste)
    for sy in (-1, 1):
        y = sy * 18
        box(-80, y - 0.8, -6, 60, y + 0.8, 4, NAVY, "SmoothPlastic", name="Hull")
        box(-80, y - 0.8, 4, 60, y + 0.8, 12, WH, "SmoothPlastic", name="Hull")
        part("Bow", "Block", (76, sy * 9, 3), (36.5, 1.6, 18), WH, "SmoothPlastic", rot=(0, 0, -sy * 29.5))
        part("BowLow", "Block", (76, sy * 9, -3.5), (36.5, 1.7, 5), NAVY, "SmoothPlastic", rot=(0, 0, -sy * 29.5))
        box(-80, y - 0.85, 8.6, 60, y + 0.85, 9.4, BLUE, "SmoothPlastic", name="HullStripe", collide=False)
    box(-81.6, -18.8, -6, -80, 18.8, 12, WH, "SmoothPlastic", name="Stern")
    box(-82, -18, -6, -80.5, 18, 2, NAVY, "SmoothPlastic", name="Stern")

    # ============================================================ CUBIERTA INFERIOR (z = 1)
    STEEL, GREY = "#8c939c", "#5d5f63"
    box(-80, -17.2, 0, 60, 17.2, 1, GREY, "DiamondPlate", name="LowerDeck")
    for (x0, x1, w) in ((60, 70, 15), (70, 80, 10), (80, 88, 5)):
        box(x0, -w, 0, x1, w, 1, GREY, "DiamondPlate", name="LowerDeck")
    for sy in (-1, 1):
        wall(-78, sy * 4, 58, sy * 4, 1, 9, t=0.8, openings=[(8, 5, 0, 7), (30, 5, 0, 7), (60, 5, 0, 7), (95, 5, 0, 7), (120, 5, 0, 7)],
             color=STEEL, mat="Metal", name="LowerWall")
    wall(-38, 4, -38, 17.2, 1, 9, t=0.8, openings=[(5, 5, 0, 7)], color=STEEL, mat="Metal", name="LowerWall")
    wall(-4, 4, -4, 17.2, 1, 9, t=0.8, openings=[(5, 5, 0, 7)], color=STEEL, mat="Metal", name="LowerWall")
    wall(22, -4, 22, -17.2, 1, 9, t=0.8, openings=[(5, 5, 0, 7)], color=STEEL, mat="Metal", name="LowerWall")
    # sala de máquinas (estribor, entre x -38 y -4)
    for i, x in enumerate((-34, -24, -14)):
        box(x, 7, 1, x + 6, 14, 6, "#b33a2b" if i == 1 else "#6f7880", "Metal", name="Engine")
        cyl(x + 3, 10.5, 7.5, 3, 2, "#c7c7c7", "Metal", axis="X", name="Pipe")
        disc(x + 1.5, 6.6, 4.2, 1.4, 0.25, "#c0392b", "Metal", name="Valve", collide=False)
    F(-36, 6, 9.2, -6, 7, 9.8, "#a9a9a9", "Metal", name="Pipe")
    # tuberías del techo de los pasillos y bandejas de cables
    for sy in (-1, 1):
        cyl(-10, sy * 3.2, 9.4, 136, 0.5, "#b8bcc0", "Metal", axis="X", name="CeilingPipe", scale="force", collide=False)
        cyl(-10, sy * 2.6, 9.6, 136, 0.3, "#c46a2b", "Metal", axis="X", name="CeilingPipe", scale="force", collide=False)
    for x in range(-74, 56, 12):
        lamp(x, 0, 9.3, "#cfe3ff", 18, 0.8, 0.5)
    for x in (-60, -30, 0, 30):
        lamp(x, -11, 9.3, "#cfe3ff", 16, 0.6, 0.4)
        lamp(x + 10, 11, 9.3, "#cfe3ff", 16, 0.6, 0.4)
    for (x, y) in ((-60, -10), (-52, -12), (-46, -8), (-60, 10), (-66, 12), (30, -12), (40, -8)):
        crate(x, y, 1, 3.5)
    box(28, -15, 1, 44, -11, 4, "#7b5a3c", "Wood", name="MessTable")
    for (x, y) in ((-77, -3), (21.4, -6), (-37.4, 16)):
        disc(x, y, 2.4, 0.9, 2.6, "#c0392b", "Metal", name="Extinguisher")
    # franjas de seguridad al pie de las escaleras
    for (x0, y0, x1, y1) in ((-26, -10.5, -24.5, -5.5), (22, 5, 23.5, 10), (58, 10, 59.5, 15.5)):
        F(x0, y0, 1, x1, y1, 1.05, "#f2c200", "SmoothPlastic", name="HazardStripe", collide=False)

    # techo técnico metálico de la cubierta inferior (tapa la madera de la cubierta) y depósito de la piscina
    holes = [(-72, -7, -54, 7), (-40.5, -10.5, -25.5, -5.5), (9.5, 5, 23.5, 10), (40, 10, 58, 15.5)]
    floor_holes(-80, -17.2, 60, 17.2, 10, t=0.12, holes=holes, color="#7d8288", mat="Metal", name="LowerCeiling", collide=False)
    F(-72.8, -7.8, 7.5, -53.2, 7.8, 8.0, "#6f757c", "Metal", name="PoolTank")
    for (a, b, c, d) in ((-72.8, -7.8, -53.2, -7.4), (-72.8, 7.4, -53.2, 7.8), (-72.8, -7.8, -72.4, 7.8), (-53.6, -7.8, -53.2, 7.8)):
        F(a, b, 7.5, c, d, 9.9, "#6f757c", "Metal", name="PoolTank")

    # ============================================================ CUBIERTA PRINCIPAL (z = 11)
    floor_holes(-80, -17.2, 60, 17.2, 11, t=1, holes=holes, color=TEAK, mat="WoodPlanks", name="MainDeck")
    for (x0, x1, w) in ((60, 70, 15), (70, 80, 10), (80, 88, 5)):
        box(x0, -w, 10, x1, w, 11, TEAK, "WoodPlanks", name="MainDeck")
    stairs(-26, -8, 1, -40, -8, 11, 4.5, "#8c939c", "Metal")       # salón -> inferior
    stairs(22, 7.5, 1, 10, 7.5, 11, 4.5, "#8c939c", "Metal")        # vestíbulo -> inferior
    stairs(58, 12.75, 1, 40, 12.75, 11, 5.0, "#8c939c", "Metal")    # escotilla de proa -> inferior
    for sy in (-1, 1):
        railing(-80, sy * 17.4, 60, sy * 17.4, 11)
    railing(-79.8, -17.2, -79.8, 17.2, 11)

    # ---------------- piscina de popa (borde redondeado de piedra, agua iluminada, escalones)
    F(-72, -7, 8, -54, 7, 8.5, "#2c9cc4", "CeramicTiles", name="PoolFloor")
    for (a, b, c, d) in ((-72.4, -7.4, -54, -7), (-72.4, 7, -54, 7.4), (-72.4, -7.4, -72, 7.4), (-54, -7.4, -53.6, 7.4)):
        F(a, b, 8, c, d, 11, "#cfe8f0", "CeramicTiles", name="PoolWall")
    F(-72, -7, 8.5, -54, 7, 10.5, "#3fc0e8", "Glass", name="PoolWater", collide=False, transp=0.5, refl=0.25)
    for (a, b, c, d) in ((-73.4, -8.4, -52.6, -7), (-73.4, 7, -52.6, 8.4), (-73.4, -8.4, -72, 8.4), (-54, -8.4, -52.6, 8.4)):
        F(a, b, 11, c, d, 11.3, MARBLE, "Marble", name="PoolCoping")
    for k in range(3):   # escalones dentro de la piscina (lado de proa)
        F(-55.2 - 1.2 * k, -4, 8.5, -54, 4, 10.4 - k * 0.65, "#d9eef5", "CeramicTiles", name="PoolStep")
    for (x, y) in ((-68, -6.6), (-58, -6.6), (-68, 6.6), (-58, 6.6)):
        lamp(x, y, 9.4, "#6fe0ff", 16, 1.2, 0.5)
    # tumbonas, sombrillas, macetas (lado de babor)
    for x in (-77, -70, -63, -56):
        lounger(x, -11.6, 11, yaw=0)
    umbrella(-73.5, -14.6, 11)
    umbrella(-59.5, -14.6, 11)
    for (x, y) in ((-78.4, -15.8), (-78.4, 8.6), (-46.6, -15.8), (-46.6, 9.6)):
        planter(x, y, 11)
    sofa(-77.6, 0, 11, 9, yaw=90, color="#e6e0d4")
    prop(-75.4, 0, 11, 4, 4, 1.4, "#3b2a1e", "Wood", name="CoffeeTable")
    # escalera ancha iluminada a la cubierta superior (estribor)
    stairs(-76, 15.25, 11, -56, 15.25, 22, 3.5, "#c9a27a", "WoodPlanks")
    F(-56, 13.3, 21, -50, 17.2, 22, TEAK, "WoodPlanks", name="UpperDeck")     # rellano superior
    slope_rail(-76, 13.4, 11, -56, 13.4, 22)
    slope_rail(-76, 17.1, 11, -56, 17.1, 22)
    step_lights(-76, 13.6, 11, -56, 13.6, 22, 5)
    step_lights(-76, 16.9, 11, -56, 16.9, 22, 5)

    # ---------------- superestructura de la cubierta principal x[-44, 36], y[-11, 11]
    # babor (y = -11): ventanales del salón, puerta, puerta estanca del vestíbulo, comedor
    glazed(-44, -11, 36, -11, 11, 10, doors=[(20, 5), (58, 4)],
           wins=[(2, 6, 2.5, 8.5), (10, 6, 2.5, 8.5), (28, 6, 2.5, 8.5), (44, 6, 2.5, 8.5), (70, 6, 2.5, 8.5)])
    glazed(-44, 11, 36, 11, 11, 10, doors=[(20, 5), (70, 4)],
           wins=[(2, 6, 2.5, 8.5), (10, 6, 2.5, 8.5), (28, 6, 2.5, 8.5), (36, 6, 2.5, 8.5), (44, 6, 2.5, 8.5), (56, 8, 2.5, 8.5)])
    glazed(-44, -11, -44, 11, 11, 10, doors=[(2, 6), (14, 6)], wins=[(8.6, 4.8, 0.4, 9.2)], dh=8)       # popa, cristal
    glazed(36, -11, 36, 11, 11, 10, doors=[(8, 6)], wins=[(1.5, 5, 2.5, 8.5), (15.5, 5, 2.5, 8.5)])     # frente
    wall(8, -11, 8, 11, 11, 10, t=0.6, openings=[(7, 8, 0, 8)], color="#d8c6a5", mat="Wood", name="InnerWall")
    wall(24, -11, 24, 11, 11, 10, t=0.6, openings=[(7, 8, 0, 8)], color="#d8c6a5", mat="Wood", name="InnerWall")
    # puerta estanca abierta del vestíbulo (babor) y una cerrada decorativa
    prop(12.0, -11.45, 11.2, 7.6, 0.4, 6.9, "#e4e0d7", "Metal", name="WTDoorOpen", collide=False)
    part("WTWheel", "Cylinder", (12.0, -11.6, 14.8), (0.25, 1.6, 1.6), "#9a9da1", "Metal", rot=(0, 0, 90), scale="none", collide=False)
    watertight_door(-5, -11.35, 11, -1)
    # equipamiento de los pasillos laterales (fotos: salvavidas, rejillas, apliques, armarios)
    for sy in (-1, 1):
        face = sy
        yw = sy * 11.35
        for x in (-38, -12, 4, 30):
            wall_light(x, yw, 20.0, face)
        lifering(-26, yw, 16, face)
        lifering(23, yw, 16, face)
        vent(-17.5, yw, 16.6, face)
        vent(19.5 if sy < 0 else 33, yw, 16.6, face)
        prop(-40, sy * 16.2, 11, 6, 2.2, 2.6, "#e8e6e0", "SmoothPlastic", name="DeckLocker")
        prop(12, sy * 16.2, 11, 6, 2.2, 2.6, "#e8e6e0", "SmoothPlastic", name="DeckLocker")
        prop(-2, sy * 11.9, 11, 1.8, 0.8, 3.2, "#b3261e", "Metal", name="FireCabinet")
        planter(32, sy * 15.8, 11)
        planter(-26 if sy > 0 else -48, sy * 15.8, 11)
    # columnas del voladizo de popa
    for sy in (-1, 1):
        disc(-49, sy * 16.4, 16, 1.4, 10, WH, "SmoothPlastic", name="Column")
        disc(-49, sy * 6, 16, 1.4, 10, WH, "SmoothPlastic", name="Column")

    # ---------------- salón interior x[-44, 8]: suelo de madera, techo artesonado, sofás, TV, bar
    F(-43.7, -10.7, 11, 7.7, 10.7, 11.05, "#6e4325", "WoodPlanks", name="SalonFloor", collide=False)
    F(-38, 0.5, 11.05, -26, 9.5, 11.1, "#6d6e70", "Fabric", name="Rug", collide=False)
    floor_holes(-43.7, -10.7, 7.7, 10.7, 21, t=0.5, holes=[(-41, -6.5, -35, -1.5), (-27, -6.5, -21, -1.5), (-13, -6.5, -7, -1.5),
                                                          (-41, 1.5, -35, 6.5), (-27, 1.5, -21, 6.5), (-13, 1.5, -7, 6.5)],
                color=CREAM, mat="SmoothPlastic", name="Ceiling", collide=False)
    for (x0, y0, x1, y1) in ((-41, -6.5, -35, -1.5), (-27, -6.5, -21, -1.5), (-13, -6.5, -7, -1.5),
                             (-41, 1.5, -35, 6.5), (-27, 1.5, -21, 6.5), (-13, 1.5, -7, 6.5)):
        F(x0, y0, 20.9, x1, y1, 21, "#d9cbb0", "SmoothPlastic", name="Coffer", collide=False)
        disc((x0 + x1) / 2, (y0 + y1) / 2, 20.85, 6, 0.15, "#5a3d26", "Wood", name="CofferRing", collide=False)
        disc((x0 + x1) / 2, (y0 + y1) / 2, 20.8, 4.2, 0.15, "#fff1d6", "Neon", name="CofferLight", collide=False)
        lamp((x0 + x1) / 2, (y0 + y1) / 2, 20.2, "#ffe2b8", 22, 0.85, 0.3)
    for sy in (-1, 1):   # banda LED perimetral y zócalo de madera
        F(-43.4, sy * 10.3 - 0.1, 20.2, 7.4, sy * 10.3 + 0.1, 20.4, "#ffd9a0", "Neon", name="Cove", collide=False)
        for (x0, x1) in ((-43.7, -24.2), (-18.8, 7.7)):
            F(x0, sy * 10.55 - 0.15, 11, x1, sy * 10.55 + 0.15, 13.4, WOOD_IN, "Wood", name="Wainscot", collide=False)
    # zona de estar (estribor, popa)
    sofa(-32, 9.2, 11, 12, yaw=0)
    sofa(-24.4, 5, 11, 8, yaw=-90)
    prop(-32, 5, 11, 6, 3.2, 1.3, "#2b1d14", "Wood", name="CoffeeTable")
    prop(-32, 5, 12.3, 5.6, 2.8, 0.1, "#9fb8c8", "Glass", name="TableGlass", transp=0.4, collide=False)
    prop(-32, -3.2, 11, 9, 1.6, 2.2, "#2b1d14", "Wood", name="TVUnit")
    prop(-32, -3.5, 13.6, 8, 0.3, 4.4, "#0e1822", "Glass", name="TV", refl=0.3)
    prop(-32, -3.32, 13.9, 7.4, 0.1, 3.8, "#2c6f9e", "Neon", name="TVScreen", collide=False, transp=0.35)
    # comedor central y columnas de mármol
    prop(-12, 0, 11, 13, 4.4, 2.9, WOOD_IN, "Wood", name="DiningTable")
    for k in range(4):
        for sy in (-1, 1):
            prop(-15.6 + k * 2.4, sy * 2.2, 11, 1.6, 1.6, 1.6, "#d9d1c3", "Fabric", name="Chair")
            prop(-15.6 + k * 2.4, sy * 2.75, 12.6, 1.6, 0.4, 2, "#d9d1c3", "Fabric", name="ChairBack", collide=False)
    for sy in (-1, 1):
        disc(-20, sy * 7, 16, 1.8, 10, MARBLE, "Marble", name="Column")
    # bar y piano (proa del salón)
    prop(1, 7.5, 11, 10, 2.4, 3.6, "#2b1d14", "Wood", name="Bar")
    prop(1, 7.5, 14.6, 10.4, 2.8, 0.25, MARBLE, "Marble", name="BarTop")
    prop(1, 10.4, 14, 11, 0.8, 5, "#3b2a1e", "Wood", name="BarShelf", collide=False)
    for k in range(8):
        disc(-3.5 + k * 1.3, 10.25, 16.9, 0.45, 1.2, ("#2f7d4f", "#8c2d2d", "#c9a227", "#2a5d8c")[k % 4], "Glass", name="Bottle", collide=False)
    for k in range(4):
        disc(-2.5 + k * 1.8, 5.2, 12.4, 1.2, 2.8, "#3a3a3a", "Metal", name="Stool")
    prop(-1, -6.5, 11, 5.5, 3.6, 3.1, "#0c0c0c", "SmoothPlastic", name="Piano", refl=0.15)
    for (x, y) in ((-42.4, -9.4), (-42.4, 9.4), (6.6, -9.6)):
        planter(x, y, 11)
    # barandilla de cristal del hueco de escalera del salón
    railing(-40.5, -5.5, -25.5, -5.5, 11)
    railing(-25.5, -10.5, -25.5, -5.5, 11)

    # ---------------- vestíbulo x[8, 24]: escalera al salón superior (babor) y a la inferior (estribor)
    F(8.3, -10.7, 11, 23.7, 10.7, 11.05, MARBLE, "Marble", name="FoyerFloor", collide=False)
    stairs(10, -7.5, 11, 23, -7.5, 22, 4.5, "#5a3d26", "WoodPlanks")
    railing(11, 5, 23.5, 5, 11)
    railing(23.5, 5, 23.5, 10, 11)
    floor_holes(8.3, -10.7, 23.7, 10.7, 21, t=0.4, holes=[(9.5, -10.7, 23.7, -5)], color=CREAM, name="Ceiling", collide=False)
    lamp(16, 0, 20.2, "#ffe2b8", 22, 0.9, 0.5)
    lamp(16, 7.5, 18, "#ffe2b8", 14, 0.6, 0.3)
    # comedor de proa x[24, 36]
    F(24.3, -10.7, 11, 35.7, 10.7, 11.05, "#6e4325", "WoodPlanks", name="SalonFloor", collide=False)
    F(24.3, -10.7, 20.6, 35.7, 10.7, 21, CREAM, "SmoothPlastic", name="Ceiling", collide=False)
    prop(30, -9.4, 11, 14, 2.4, 3.4, "#e9e6df", "SmoothPlastic", name="Galley")
    prop(30, -9.4, 14.4, 14.2, 2.6, 0.2, "#2b2b2b", "Granite", name="GalleyTop")
    prop(25.6, -9.6, 11, 3, 2.4, 7, "#b9bcc0", "Metal", name="Fridge")
    prop(30, 4, 11, 9, 4, 2.9, WOOD_IN, "Wood", name="DiningTable")
    for k in range(3):
        for sy in (-1, 1):
            prop(28.4 + k * 1.6, 4 + sy * 1.9, 11, 1.5, 1.5, 1.6, "#cbbfa8", "Fabric", name="Chair")
    lamp(30, 0, 20.2, "#ffe2b8", 22, 0.9, 0.5)

    # ---------------- proa (cubierta principal) x[36, 94]
    stairs(54, -15.25, 11, 37, -15.25, 22, 3.5, "#c9a27a", "WoodPlanks")   # a la terraza superior
    slope_rail(54, -13.4, 11, 37, -13.4, 22)
    slope_rail(54, -17.1, 11, 37, -17.1, 22)
    step_lights(54, -13.6, 11, 37, -13.6, 22, 4)
    railing(40, 10, 58, 10, 11)
    railing(58, 10, 58, 15.5, 11)
    # lancha auxiliar sobre calzos (cobertura central)
    prop(48, 0, 11, 2, 7, 1.4, "#3b3b3b", "Metal", name="Chock")
    prop(48, 0, 12.4, 22, 8, 2.6, "#f4f4f0", "SmoothPlastic", name="Tender")
    prop(48, 0, 11.9, 21, 7.6, 0.6, "#1d2a44", "SmoothPlastic", name="TenderKeel")
    prop(48.5, 0, 15, 5, 6, 0.3, "#9fb8c8", "Glass", name="TenderScreen", collide=False, transp=0.4, yaw=0)
    prop(46, 0, 15, 7, 6.4, 1.2, "#5d5a55", "Fabric", name="TenderSeat")
    # solárium de proa, jacuzzi, chigres, bolardos y taquillas
    for sy in (-1, 1):
        prop(64, sy * 5.2, 11, 9, 7, 1.0, "#e9e4da", "SmoothPlastic", name="SunPad")
        prop(64, sy * 5.2, 12, 8.6, 6.6, 0.6, "#5d5a55", "Fabric", name="SunPadCushion")
        cyl(80, sy * 3, 12.5, 3, 3, "#555", "Metal", axis="Y", name="Winch")
        prop(84, sy * 1.8, 11, 10, 0.5, 0.3, "#6d6d6d", "Metal", name="AnchorChain", yaw=sy * 12, collide=False)
        prop(58, sy * 9.5, 11, 5, 2.6, 3, "#e8e6e0", "SmoothPlastic", name="DeckLocker")
    disc(74, 0, 12.2, 11, 2.4, WH, "SmoothPlastic", name="JacuzziRim")
    disc(74, 0, 13.2, 9.4, 0.4, "#46c6e8", "Glass", name="JacuzziWater", collide=False, transp=0.35)
    lamp(74, 0, 12.8, "#6fe0ff", 14, 1, 0.4)
    disc(91, 0, 15, 0.35, 8, "#d8d8d8", "Metal", name="Flagpole")
    for x in (-74, -40, 0, 30, 56):
        for sy in (-1, 1):
            cyl(x, sy * 16.4, 11.6, 1.2, 1.1, "#d9dde2", "Metal", axis="Z", name="Bollard")
    for x in range(-76, 60, 16):
        for sy in (-1, 1):
            if not (-50 < x < 38):
                lamp(x, sy * 16.8, 12.2, "#fff0c8", 14, 0.6, 0.4)

    # ============================================================ CUBIERTA SUPERIOR (z = 22)
    floor_holes(-50, -17.2, 38, 17.2, 22, t=1, holes=[(9.5, -10, 23.5, -5)], color=TEAK, mat="WoodPlanks", name="UpperDeck")
    round_cap(-50, 8, 17.2, 22, 1, TEAK, "WoodPlanks", "UpperDeck")
    cap = half_ellipse(-50, 8, 17.2)
    fascia_line(cap, 22)
    fascia_line([(-50, 17.45), (38, 17.45)], 22)
    fascia_line([(-50, -17.45), (38, -17.45)], 22)
    fascia_line([(38.2, -17.45), (38.2, 17.45)], 22)
    # voladizo: techo claro con focos sobre los pasillos y la popa
    for sy in (-1, 1):
        F(-50, sy * 11.3, 20.6, 38, sy * 17.2, 20.95, CREAM, name="Soffit", collide=False)
        for x in (-46, -34, -22, -10, 2, 14, 26, 36):
            disc(x, sy * 14.2, 20.55, 1.2, 0.1, "#fff4dc", "Neon", name="Downlight", collide=False)
        for x in (-40, -16, 8, 32):
            lamp(x, sy * 14.2, 20.2, "#ffd9a0", 16, 0.8, 0.3)
    F(-50, -11.3, 20.6, -44.3, 11.3, 20.95, CREAM, name="Soffit", collide=False)
    lamp(-47, 0, 20.2, "#ffd9a0", 18, 0.8, 0.3)
    # barandillas (hueco en la llegada de las escaleras)
    for i in range(len(cap) - 1):
        my = (cap[i][1] + cap[i + 1][1]) / 2
        if my < 12.8:
            railing(cap[i][0], cap[i][1], cap[i + 1][0], cap[i + 1][1], 22)
    railing(-56, 17.2, 38, 17.2, 22)
    railing(-50, -17.2, 38, -17.2, 22)
    railing(38, -13.1, 38, 17.2, 22)
    railing(9.5, -5, 23.5, -5, 22)
    railing(9.5, -10, 9.5, -5, 22)
    # salón superior x[-30, 6] y vestíbulo alto x[6, 30]
    glazed(-30, -10, 30, -10, 22, 8, doors=[(22, 5)], wins=[(2, 8, 2, 7), (12, 8, 2, 7), (29, 7, 2, 7), (40, 8, 2, 7), (50, 8, 2, 7)], dh=6.8)
    glazed(-30, 10, 30, 10, 22, 8, doors=[(22, 5)], wins=[(2, 8, 2, 7), (12, 8, 2, 7), (29, 7, 2, 7), (40, 8, 2, 7), (50, 8, 2, 7)], dh=6.8)
    glazed(-30, -10, -30, 10, 22, 8, doors=[(2, 5), (13, 5)], wins=[(7.4, 5.2, 0.4, 7.4)], dh=6.8)
    glazed(30, -10, 30, 10, 22, 8, doors=[(7.5, 5)], wins=[(1, 5.5, 2, 7), (13.5, 5.5, 2, 7)], dh=6.8)
    wall(6, -10, 6, 10, 22, 8, t=0.6, openings=[(6, 8, 0, 6.8)], color="#d8c6a5", mat="Wood", name="InnerWall")
    F(-29.7, -9.7, 22, 29.7, 9.7, 22.05, "#5f3b22", "WoodPlanks", name="SalonFloor", collide=False)
    F(-29.7, -9.7, 29.6, 29.7, 9.7, 30, CREAM, name="Ceiling", collide=False)
    for x in (-22, -10, 16):
        disc(x, 0, 29.55, 5, 0.12, "#fff1d6", "Neon", name="CofferLight", collide=False)
        lamp(x, 0, 29, "#ffe2b8", 22, 0.85, 0.3)
    sofa(-22, -7.6, 22, 11, yaw=180, color="#cfc6b6")
    sofa(-22, 3.6, 22, 11, yaw=0, color="#cfc6b6")
    prop(-22, -2, 22, 6, 3, 1.3, "#2b1d14", "Wood", name="CoffeeTable")
    prop(-29.2, -2, 23.8, 0.3, 8, 4.4, "#0e1822", "Glass", name="TV")
    prop(-29.05, -2, 24.1, 0.1, 7.4, 3.8, "#2c6f9e", "Neon", name="TVScreen", collide=False, transp=0.35)
    prop(-6, 4, 22, 5, 5, 2.9, "#1f4d2c", "Fabric", name="CardTable")
    for (dx, dy) in ((-3.4, 0), (3.4, 0), (0, -3.4), (0, 3.4)):
        prop(-6 + dx / MAP_SCALE, 4 + dy / MAP_SCALE, 22, 1.6, 1.6, 1.6, "#3b2a1e", "Leather", name="Chair")
    prop(-2, -8.4, 22, 8, 2.2, 3.6, "#2b1d14", "Wood", name="Bar")
    prop(-2, -8.4, 25.6, 8.4, 2.6, 0.25, MARBLE, "Marble", name="BarTop")
    for (x, y) in ((4.6, 8.6), (-28.6, 8.6), (28.4, 8.4), (28.4, -8.4)):
        planter(x, y, 22)
    # cubierta de popa superior: mesa redonda, butacas, sombrilla
    disc(-40, -5, 23.45, 5, 0.3, "#f0ede6", "Marble", name="RoundTable")
    disc(-40, -5, 22.7, 0.8, 1.4, "#8a8a8a", "Metal", name="TableLeg")
    for k in range(5):
        a = math.radians(k * 72)
        prop(-40 + math.cos(a) * 3.6 / MAP_SCALE, -5 + math.sin(a) * 3.6 / MAP_SCALE, 22, 1.8, 1.8, 1.7, "#d6cdbd", "Fabric", name="Chair")
    umbrella(-40, -5, 22, d=11)
    sofa(-53, 0, 22, 12, yaw=90, color="#e6e0d4")
    lounger(-38, 7, 22, yaw=0)
    lounger(-34, 7, 22, yaw=0)
    for sy in (-1, 1):   # pasillos altos
        wall_light(-12, sy * 10.35, 27, sy)
        wall_light(18, sy * 10.35, 27, sy)
        lifering(-26, sy * 10.35, 25.5, sy)
        prop(26, sy * 16.4, 22, 5, 1.6, 2.4, "#e8e6e0", "SmoothPlastic", name="DeckLocker")
    # escaleras exteriores al puente (ambos lados)
    for sy in (-1, 1):
        stairs(-44, sy * 13.5, 22, -22, sy * 13.5, 31, 3.5, "#c9a27a", "WoodPlanks")
        slope_rail(-44, sy * 11.7, 22, -22, sy * 11.7, 31)
        step_lights(-44, sy * 11.9, 22, -22, sy * 11.9, 31, 4)

    # ============================================================ CUBIERTA DEL PUENTE (z = 31)
    F(-30, -10.6, 30, 32, 10.6, 31, TEAK, "WoodPlanks", name="BridgeDeck")
    for sy in (-1, 1):
        F(-22, sy * 10.6, 30, 32, sy * 15.5, 31, TEAK, "WoodPlanks", name="BridgeDeck")
        F(-21.6, sy * 10.6, 29.6, 32, sy * 15.5, 29.95, CREAM, name="Soffit", collide=False)
        lamp(0, sy * 13, 29.4, "#ffd9a0", 14, 0.7, 0.3)
        lamp(22, sy * 13, 29.4, "#ffd9a0", 14, 0.7, 0.3)
        fascia_line([(-22, sy * 15.7), (32.2, sy * 15.7)], 31, h=1.4)
        fascia_line([(-30.2, sy * 10.8), (-22, sy * 10.8)], 31, h=1.4)
        railing(-21.5, sy * 15.5, 32, sy * 15.5, 31)
        railing(-30, sy * 10.6, -22.5, sy * 10.6, 31)
        railing(32, sy * 9.2, 32, sy * 15.5, 31)
    fascia_line([(-30.2, -10.8), (-30.2, 10.8)], 31, h=1.4)
    railing(-30, -10.6, -30, 10.6, 31)
    # puente de mando x[16, 32]
    glazed(16, -9, 16, 9, 31, 7, doors=[(6.5, 5)], wins=[(1, 4, 2.5, 5.6), (13, 4, 2.5, 5.6)], dh=6.4)
    glazed(16, -9, 32, -9, 31, 7, doors=[(3, 4.5)], wins=[(9, 6, 2.5, 5.6)], dh=6.4)
    glazed(16, 9, 32, 9, 31, 7, doors=[(3, 4.5)], wins=[(9, 6, 2.5, 5.6)], dh=6.4)
    wall(32, -9, 32, 9, 31, 7, t=0.6, openings=[(0.8, 16.4, 2.4, 6.4)], color=WH, name="SuperWall")
    part("Windscreen", "Block", (32.15, 0, 35.4), (0.15, 16.4, 4.1), WIN, "Glass", rot=(0, tilt(-14), 0), transp=0.45, refl=0.35, scale="force")
    for yy in (-4.1, 0, 4.1):
        part("Mullion", "Block", (32.2, yy, 35.4), (0.2, 0.3, 4.1), "#2a2d33", "Metal", rot=(0, tilt(-14), 0), scale="force")
    F(15, -10, 38, 34, 10, 39, WH, name="BridgeRoof")
    fascia_line([(15, -10.1), (34.1, -10.1), (34.1, 10.1), (15, 10.1), (15, -10.1)], 39.1, h=1.3)
    F(16.3, -8.7, 31, 31.7, 8.7, 31.05, "#3a3d42", "Fabric", name="BridgeFloor", collide=False)
    prop(30.6, 0, 31, 2.4, 15, 3.0, "#23272d", "Metal", name="Console")
    for k in range(5):
        prop(30.1, -5.6 + k * 2.8, 34, 0.2, 2.2, 1.4, ("#2c9e6f", "#2c6f9e", "#c98a2c", "#2c6f9e", "#2c9e6f")[k], "Neon",
             name="ConsoleScreen", collide=False, transp=0.2)
    disc(28.4, 0, 32.4, 1.8, 2.8, "#1b1b1b", "Leather", name="HelmChair")
    prop(20, -6, 31, 4, 3, 3.2, "#3b2a1e", "Wood", name="ChartTable")
    lamp(24, 0, 37.2, "#d8f0ff", 18, 0.8, 0.4)
    # solárium del puente: jacuzzi elevado, colchonetas, bar
    disc(-14, 0, 32.2, 12, 2.4, WH, "SmoothPlastic", name="JacuzziRim")
    disc(-14, 0, 33.2, 10.4, 0.4, "#46c6e8", "Glass", name="JacuzziWater", collide=False, transp=0.35)
    lamp(-14, 0, 32.8, "#6fe0ff", 14, 1, 0.4)
    for sy in (-1, 1):
        prop(-25, sy * 5.5, 31, 7, 6, 1.0, "#e9e4da", name="SunPad")
        prop(-25, sy * 5.5, 32, 6.6, 5.6, 0.6, "#5d5a55", "Fabric", name="SunPadCushion")
        lounger(0, sy * 7.5, 31, yaw=0)
        lounger(4, sy * 7.5, 31, yaw=0)
    prop(9, -5.5, 31, 7, 2.2, 3.6, "#2b1d14", "Wood", name="Bar")
    prop(9, -5.5, 34.6, 7.4, 2.6, 0.25, MARBLE, "Marble", name="BarTop")
    umbrella(6, 6, 31, d=10)
    # mástil de radar sobre el puente
    for sy in (-1, 1):
        F(21, sy * 7.6, 39, 23, sy * 6.4, 45, WH, name="Mast")
    F(20.6, -8, 45, 23.4, 8, 46.2, WH, name="Mast")
    F(21.2, -0.8, 46.2, 22.8, 0.8, 49, WH, name="Mast")
    for sy in (-1, 1):
        disc(22, sy * 4.8, 46.6, 1.2, 0.8, "#cfcfcf", "Metal", name="DomeBase")
        ball(22, sy * 4.8, 48.6, 4.2, "#f4f4f2", "SmoothPlastic", name="RadarDome")
    prop(22, 0, 49, 9, 0.8, 0.5, "#2b2f36", "Metal", name="Radar")
    for (yy, hh) in ((-2.5, 7), (2.5, 9)):
        disc(22.8, yy, 46.2 + hh / 2, 0.25, hh, "#d8d8d8", "Metal", name="Antenna", collide=False)
    lamp(22, 0, 50.4, "#ff3b3b", 10, 1, 0.5)

    # ============================================================ APARICIONES
    for (x, y, z) in (
            # popa / piscina
            (-77, -6, 11), (-76, 10, 11), (-66.5, -12.5, 11), (-48, 2, 11),
            # pasillos laterales
            (-30, -14, 11), (-10, 14, 11), (20, -14, 11), (30, 14, 11),
            # salón, vestíbulo, comedor
            (-12, -6, 11), (-38, 4, 11), (16, 0, 11), (30, -4, 11),
            # proa
            (42, -6, 11), (62, 10, 11), (62, -10, 11), (82, 0, 11),
            # cubierta superior y salón alto
            (-46, -9, 22), (-44, 8, 22), (-14, 4, 22), (24, 4, 22), (34, 8, 22), (0, 13.5, 22),
            # puente
            (-26, 0, 31), (2, -2, 31), (24, 0, 31),
            # cubierta inferior
            (-66, 0, 1), (-30, 0, 1), (8, 0, 1), (40, 0, 1), (-70, -10, 1), (34, 8, 1), (-36, 12, 1)):
        spawn(x, y, z)
    cover_from_json("MareaNegra", "locker")
    bounds(-100, -38, -6, 100, 38, 60)
    skip = "YS_Canopy,YS_FasciaUpper,YS_FasciaBlueUpper,YS_FasciaSun,YS_FasciaBlueSun,YS_FasciaBridge,YS_FasciaBlueBridge"
    return {"MareaNegra": {"KillY": -3, "SkinSkip": skip}}

# ==================================================================== MAPA 2: PRUEBA 59
def house(cx, cy, yaw, wall_col, trim, roof):
    push(cx, cy, 0, yaw)
    building(-12, -9, 12, 9, 2, wall_col, "Plaster", trim, balcony=True, name="House", roofcol=roof)
    # tejadillo retrofuturista y antena
    part("Awning", "Block", (0, -10.5, 7.8), (16, 4, 0.4), trim, "SmoothPlastic", rot=(12, 0, 0))
    cyl(9, 5, 22, 4, 0.3, "#cccccc", "Metal", axis="Z", name="Antenna")
    ball(9, 5, 24.4, 1.2, "#ff4f4f", "Neon", collide=False)
    # garaje abierto que comunica jardines
    box(12, -9, 0, 22, 4, 0.3, "#9c9c9c", "Concrete", name="Garage")
    box(12, -9, 8.5, 22.5, 4.5, 9.3, roof, "Concrete", name="GarageRoof")
    for gx in (12.3, 21.7):
        for gy in (-8.7, 4.2):
            box(gx - 0.3, gy - 0.3, 0, gx + 0.3, gy + 0.3, 8.5, trim, "Metal", name="GaragePost")
    box(21.5, -9, 0, 22.5, -2, 8.5, wall_col, "Plaster", name="GarageWall")
    car(17, -2.5, 0, 90, "#e86f4a" if wall_col != "#8fd3c7" else "#3a7bd5", "retro")
    # jardín trasero con valla baja y huecos
    for (x0, x1) in ((-20, -6), (0, 14), (18, 26)):
        box(x0, 21, 0, x1, 21.6, 3.4, "#f4f0e6", "WoodPlanks", name="Fence")
    for (y0, y1) in ((9, 14), (17, 21)):
        box(-20.6, y0, 0, -20, y1, 3.4, "#f4f0e6", "WoodPlanks", name="Fence")
    box(-6, 12, 0, -2, 15, 2.6, "#5a8f3a", "LeafyGrass", name="Hedge")
    box(4, 15, 0, 10, 17, 2.6, "#5a8f3a", "LeafyGrass", name="Hedge")
    cyl(-14, 15, 1.6, 3.2, 3, "#6fd0e0", "Metal", axis="Z", name="Barbecue")
    spawn(-10, 17, 0)
    spawn(14, 14, 0)
    spawn(-6, 0, 10)
    pop()

def map_prueba():
    reset()
    set_scale(MAP_SCALE)
    box(-90, -90, -3, 90, 90, 0, "#d9b98a", "Sand", name="Ground")
    # meseta perimetral irregular
    import random
    rnd = random.Random(59)
    for i in range(36):
        a = i / 36 * math.tau
        r = 82
        h = 10 + rnd.random() * 10
        part("Mesa", "Block", (math.cos(a) * r, math.sin(a) * r, h / 2 - 1), (16, 9, h), "#b9784a", "Sandstone", rot=(0, 0, math.degrees(a) + 90))
    # plaza circular y torre de observación
    cyl(0, 0, 0.2, 0.4, 36, "#cfc8bd", "Concrete", axis="Z", name="Plaza")
    cyl(0, 0, 0.45, 0.2, 30, "#e9a23b", "SmoothPlastic", axis="Z", name="PlazaRing", collide=False)
    for (x, y) in ((-5, -5), (5, -5), (-5, 5), (5, 5)):
        box(x - 0.6, y - 0.6, 0, x + 0.6, y + 0.6, 12, "#d0d0d0", "Metal", name="TowerLeg")
    box(-7, -7, 11, 7, 7, 12, "#9aa6b2", "DiamondPlate", name="TowerDeck")
    for (a, b, c, d) in ((-7, -7, 7, -6.6), (-7, 6.6, 7, 7), (-7, -7, -6.6, -2), (6.6, 2, 7, 7)):
        box(a, b, 12, c, d, 14.8, "#e9a23b", "Metal", name="TowerRail")
    ramp(-25, -4, 0, -7, -4, 12, 4, "#9aa6b2", "DiamondPlate", name="TowerRamp")
    ramp(25, 4, 0, 7, 4, 12, 4, "#9aa6b2", "DiamondPlate", name="TowerRamp")
    for (x, y) in ((-3, -3), (3, -3), (-3, 3), (3, 3)):
        box(x - 0.4, y - 0.4, 12, x + 0.4, y + 0.4, 20, "#d0d0d0", "Metal", name="TankLeg")
    ball(0, 0, 23, 9, "#f2f2f2", "SmoothPlastic", name="Tank")
    cyl(0, 0, 23, 9.2, 1, "#e9a23b", "SmoothPlastic", axis="X", name="TankBand", collide=False)
    sign(0, -4.7, 23, 7, 2, "PRUEBA 59", "#e9a23b", "#1d1d1d", yaw=0)
    lamp(0, 0, 15, "#ffe9b8", 30, 1.2, 0.8)
    # tres casas orientadas a la plaza
    cols = [("#f6c9a8", "#2f8f9d", "#5c4a3d"), ("#8fd3c7", "#e86f4a", "#4d4d4d"), ("#f3e3a1", "#c0392b", "#5c4a3d")]
    for i, a in enumerate((90, 210, 330)):
        ar = math.radians(a)
        cx, cy = math.cos(ar) * 46, math.sin(ar) * 46
        yaw = math.degrees(math.atan2(-math.cos(ar), math.sin(ar)))
        house(cx, cy, yaw, *cols[i])
    # coches de exhibición, barreras, carteles y monumento
    car(-22, 22, 0, 30, "#4ab3e8", "retro")
    car(24, -20, 0, -60, "#f2c94c", "retro")
    car(-30, -26, 0, 120, "#e84a7f", "retro")
    for (x, y, yaw) in ((14, 16, 30), (-16, -14, 75), (30, 8, 0), (-32, 4, 90), (4, -30, 0), (-4, 31, 0)):
        part("Barrier", "Block", (x, y, 1.6), (7, 1.6, 3.2), "#ececec", "Concrete", rot=(0, 0, yaw))
    for (x, y, yaw, txt) in ((0, -34, 0, "FERIA DEL MAÑANA"), (-38, 30, -50, "PRUEBA 59"), (38, 30, 50, "LA CASA DEL FUTURO")):
        push(x, y, 0, yaw)
        box(-0.4, -0.4, 0, 0.4, 0.4, 9, "#cccccc", "Metal", name="SignPost")
        sign(0, -0.5, 10, 14, 4, txt, "#2f8f9d", "#ffffff", glow=True)
        pop()
    # monumento atómico (cobertura central secundaria)
    push(-20, 0, 0)
    cyl(0, 0, 1.5, 3, 5, "#cfc8bd", "Concrete", axis="Z", name="Pedestal")
    ball(0, 0, 6, 2.5, "#e9a23b", "Neon", collide=False)
    for r in (0, 60, 120):
        part("Orbit", "Cylinder", (0, 0, 6), (0.3, 7, 7), "#2f8f9d", "Metal", rot=(r, 90, 0), collide=False)
    pop()
    for (x, y) in ((40, -38), (-44, -36), (2, 52), (-56, 10), (56, -4)):
        palm(x, y, 0, 12)
    for (x, y) in ((22, 30), (-28, -8), (30, -36), (-6, -48), (50, 22), (-52, -22)):
        crate(x, y, 0, 3.5, "#e9a23b", "Metal")
    # luces de la feria
    for i in range(12):
        a = i / 12 * math.tau
        lamp(math.cos(a) * 19, math.sin(a) * 19, 6, "#ffd27a", 14, 0.6, 0.5)
        box(math.cos(a) * 19 - 0.2, math.sin(a) * 19 - 0.2, 0, math.cos(a) * 19 + 0.2, math.sin(a) * 19 + 0.2, 5.6, "#d0d0d0", "Metal", name="LampPost")
    for (x, y) in ((0, 25), (17, -11), (-22, -18), (30, -2), (-26, 8), (0, -60), (52, 40), (-54, 40)):
        spawn(x, y, 0)
    bounds(-76, -76, -10, 76, 76, 60)
    return {"Prueba59": {"KillY": -10}}

# ==================================================================== MAPA 3: FRONTERA
def map_frontera():
    reset()
    set_scale(MAP_SCALE)
    box(-110, -60, -3, 110, 56, 0, "#b48a5f", "Ground", name="Ground")
    box(-66, -7, 0, 104, 7, 0.15, "#3a3a3c", "Asphalt", name="Street")
    for x in range(-60, 100, 10):
        box(x, -0.25, 0.15, x + 5, 0.25, 0.2, "#e8d06a", "SmoothPlastic", name="Lane", collide=False)
    box(-66, 7, 0, 104, 10, 0.5, "#a39a8e", "Pavement", name="Sidewalk")
    box(-66, -10, 0, 104, -7, 0.5, "#a39a8e", "Pavement", name="Sidewalk")
    # almacén oeste (ruta segura entre ambos extremos)
    wall(-98, -30, -66, -30, 0, 16, t=1.2, openings=[(12, 8, 0, 9)], color="#8d7a66", mat="CorrodedMetal", name="Warehouse")
    wall(-98, 30, -66, 30, 0, 16, t=1.2, openings=[(12, 8, 0, 9)], color="#8d7a66", mat="CorrodedMetal", name="Warehouse")
    wall(-98, -30, -98, 30, 0, 16, t=1.2, openings=[(26, 8, 0, 9)], color="#8d7a66", mat="CorrodedMetal", name="Warehouse")
    wall(-66, -30, -66, 30, 0, 16, t=1.2, openings=[(22, 16, 0, 11)], color="#8d7a66", mat="CorrodedMetal", name="Warehouse")
    box(-99, -31, 16, -65, 31, 17, "#6d5f52", "CorrodedMetal", name="WarehouseRoof")
    box(-97, 22, 8, -67, 29, 9, "#7f8a94", "DiamondPlate", name="Catwalk")
    box(-97, 22, 9, -67, 22.4, 11.6, "#e0b030", "Metal", name="CatwalkRail")
    stairs(-74, 25.5, 0, -88, 25.5, 8, 4.5, "#7f8a94", "DiamondPlate")
    for (x, y) in ((-90, -20), (-84, -12), (-76, -22), (-90, 4), (-80, 10), (-74, -4), (-92, 14)):
        crate(x, y, 0, 4)
        crate(x, y, 4, 3)
    box(-88, -4, 0, -82, 4, 2, "#5a4630", "Wood", name="Pallet")
    for x in (-90, -78):
        lamp(x, 0, 14.5, "#ffe0a0", 30, 1.0, 0.8)
    # fila norte
    building(-60, 10, -38, 32, 2, "#d9b38c", "Plaster", "#6b3f2a", name="Hotel")
    sign(-49, 9.2, 21, 12, 2.6, "HOTEL LA RAYA", "#6b3f2a", "#ffe7b0")
    building(-32, 10, -6, 32, 2, "#c98f6a", "Plaster", "#4b2e20", name="Cantina")
    sign(-19, 9.2, 8.6, 12, 2.4, "CANTINA EL PASO", "#2b1b12", "#ffb347", glow=True)
    building(26, 10, 50, 32, 2, "#d8c6a5", "Plaster", "#5c4a3d", name="Office")
    sign(38, 9.2, 8.6, 12, 2.4, "TELÉGRAFOS", "#5c4a3d", "#ffffff")
    building(56, 10, 78, 30, 1, "#b8a07e", "Brick", "#4d3b2f", balcony=False, name="Store")
    sign(67, 9.2, 8.6, 12, 2.4, "ABARROTES", "#a33a2a", "#ffffff")
    # plaza con fuente (x -6..26)
    box(-6, 10, 0, 26, 44, 0.4, "#c2b39b", "Cobblestone", name="Plaza")
    cyl(10, 27, 1.2, 2.4, 12, "#b8b0a0", "Concrete", axis="Z", name="Fountain")
    cyl(10, 27, 2.45, 0.2, 10.5, "#4fb3d9", "Glass", axis="Z", name="FountainWater", collide=False, transp=0.3)
    cyl(10, 27, 4.5, 4, 1.6, "#b8b0a0", "Concrete", axis="Z", name="FountainCol")
    for (x, y) in ((0, 18), (20, 18), (0, 38), (20, 38)):
        box(x - 2.5, y - 0.8, 0.4, x + 2.5, y + 0.8, 2.2, "#6b4f3a", "Wood", name="Bench")
    for (x, y) in ((-2, 26), (22, 26), (10, 41)):
        cyl(x, y, 1.2, 2.4, 3, "#a87a52", "Brick", axis="Z", name="Planter")
        ball(x, y, 4.2, 4, "#4f7a33", "LeafyGrass", collide=False)
    box(6, 40, 0.4, 14, 44, 8, "#e0d2b8", "Plaster", name="Kiosk")
    lamp(10, 27, 9, "#ffd9a0", 24, 1.0, 0.6)
    # callejón trasero norte y muro límite
    box(-60, 32, 0, 100, 44, 0.3, "#9b8a74", "Ground", name="Alley")
    for (x0, x1) in ((-66, -40), (-30, -8), (28, 60), (66, 100)):
        box(x0, 46, 0, x1, 47.5, 9, "#c9a27a", "Plaster", name="AdobeWall")
    for (x, y) in ((-44, 38), (-20, 40), (36, 40), (60, 36), (84, 38)):
        cyl(x, y, 1.6, 3.2, 2.4, "#3f5f3f", "Metal", axis="Z", name="Bin")
    for (x, y) in ((-36, 36), (54, 40), (90, 42)):
        crate(x, y, 0, 3)
    # fila sur
    building(-60, -32, -34, -10, 2, "#e0c9a6", "Plaster", "#7a4b2a", name="Market")
    sign(-47, -9.2, 8.6, 14, 2.4, "MERCADO", "#7a4b2a", "#ffe7b0", yaw=180)
    building(-28, -32, 0, -10, 2, "#c7a98d", "Plaster", "#5c4a3d", name="Houses")
    building(6, -28, 30, -10, 1, "#d7b48d", "Brick", "#5c3a2a", balcony=False, name="Shops")
    sign(18, -9.2, 8.6, 12, 2.4, "FERRETERÍA", "#5c3a2a", "#ffffff", yaw=180)
    # patio trasero sur (acceso por el pasaje x -34..-28)
    box(-66, -50, 0, 2, -32, 0.3, "#a89478", "Pavement", name="Courtyard")
    for (x0, x1) in ((-66, -40), (-30, 2)):
        box(x0, -52, 0, x1, -50.5, 9, "#c9a27a", "Plaster", name="AdobeWall")
    cyl(-30, -41, 1.5, 3, 4, "#8a8a8a", "Concrete", axis="Z", name="Well")
    for (x, y) in ((-54, -40), (-12, -44), (-20, -38)):
        crate(x, y, 0.3, 3.5)
    box(-48, -46, 0.3, -40, -44, 3, "#6b4f3a", "Wood", name="Cart")
    # gasolinera (x 44..96)
    box(44, -44, 0, 98, -10, 0.4, "#8c8c8c", "Concrete", name="GasLot")
    for (x, y) in ((50, -16), (74, -16), (50, -34), (74, -34)):
        box(x - 0.6, y - 0.6, 0.4, x + 0.6, y + 0.6, 10, "#d8d8d8", "Metal", name="CanopyPost")
    box(46, -38, 10, 78, -12, 11.2, "#c0392b", "SmoothPlastic", name="Canopy")
    box(46, -38, 9.6, 78, -12, 10, "#f2f2f2", "SmoothPlastic", name="CanopyUnder")
    for x in (56, 68):
        box(x - 1.2, -26, 0.4, x + 1.2, -23, 5.4, "#f2f2f2", "SmoothPlastic", name="Pump")
        box(x - 1.3, -27, 0.4, x + 1.3, -22, 1.2, "#555555", "Concrete", name="PumpIsland")
    building(80, -40, 96, -16, 1, "#efe6d8", "Plaster", "#c0392b", balcony=False, back_door=False, name="GasStore", interior=False)
    sign(62, -11.6, 12.5, 18, 2.6, "GASOLINERA FRONTERA", "#c0392b", "#ffffff", yaw=180, glow=True)
    for (x, y) in ((54, -20), (70, -30)):
        lamp(x, y, 9.2, "#ffffff", 20, 1.0, 0.6)
    # paso fronterizo (decorativo, límite este)
    box(98, -12, 0, 104, -8, 8, "#e8e8e8", "Plaster", name="Booth")
    box(97.5, -12.5, 8, 104.5, -7.5, 8.6, "#2f5f8a", "SmoothPlastic", name="BoothRoof")
    box(98.6, -7, 3.6, 99.2, 6, 4.0, "#ff3b3b", "SmoothPlastic", name="BarrierArm")
    for y in (-14, 14):
        box(101, y - 0.2, 0, 101.4, y + 0.2, 14, "#d8d8d8", "Metal", name="FlagPole")
    # vehículos y postes con cables
    car(-40, 4, 0, 0, "#7d8a5a", "truck")
    car(14, -4, 0, 180, "#2e6fa3", "sedan")
    car(40, 4.5, 0, 0, "#a3462e", "sedan")
    car(86, -3, 0, 180, "#d8d0b8", "truck")
    car(60, -28, 0.4, 90, "#3d3d3d", "sedan")
    for x in range(-56, 100, 24):
        for y in (-9.5, 9.5):
            box(x - 0.3, y - 0.3, 0.5, x + 0.3, y + 0.3, 15, "#5a4a3a", "Wood", name="Pole")
        box(x - 0.05, -9.5, 14.2, x + 0.05, 9.5, 14.3, "#111111", "SmoothPlastic", name="Cable", collide=False)
        lamp(x, -9, 12.5, "#ffcf8a", 22, 0.9, 0.5)
    for x in (-50, -20, 34, 66):
        box(x - 2, -9.8, 0.5, x + 2, -9.2, 3.6, "#7b5a3c", "Wood", name="StreetCover")
    for (x, y) in ((-64, -40), (-30, 50), (4, 48)):
        palm(x, y, 0, 10)
    # apariciones
    for (x, y, z) in ((-90, -10, 0), (-74, 16, 0), (-82, 25, 9), (-54, 38, 0), (-25, 42, 0), (0, 30, 0.4), (20, 32, 0.4),
                      (40, 40, 0), (70, 40, 0), (92, 20, 0), (-50, 20, 10), (36, 18, 10), (-44, -40, 0.3), (-12, -48, 0.3),
                      (-48, -18, 10), (12, -16, 0.3), (60, -40, 0.4), (90, -26, 0.4), (88, -46, 0), (-14, -20, 0.3)):
        spawn(x, y, z)
    bounds(-102, -56, -10, 106, 52, 70)
    return {"Frontera": {"KillY": -10}}

# ==================================================================== ESCENARIO DEL MENÚ
def lobby_stage():
    reset()
    Z = 600
    push(0, 0, Z)
    box(-40, -40, -2, 40, 40, 0, "#16181c", "Concrete", name="StageFloor")
    cyl(0, 0, 0.3, 0.6, 22, "#24272d", "DiamondPlate", axis="Z", name="Platform")
    cyl(0, 0, 0.62, 0.05, 22.4, "#ffb020", "Neon", axis="Z", name="PlatformRing", collide=False)
    part("Focus", "Block", (0, 0, 3), (1, 1, 1), "#000000", "SmoothPlastic", folder="Focus", transp=1, collide=False)
    # expositores de equipamiento (el constructor coloca modelos reales encima)
    for i, a in enumerate((90, 210, 330)):
        x, y = math.cos(math.radians(a)) * 6.5, math.sin(math.radians(a)) * 6.5
        cyl(x, y, 1.6, 2.6, 2.6, "#2c3038", "Metal", axis="Z", name="Pedestal")
        part("Display%d" % (i + 1), "Block", (x, y, 4.2), (0.5, 0.5, 0.5), "#000000", "SmoothPlastic", folder="Focus", transp=1, collide=False)
        lamp(x, y, 9, "#ffd28a", 10, 2.0, 0.3)
    # hangar de fondo
    for i in range(10):
        a = math.radians(i * 36)
        part("Rib", "Block", (math.cos(a) * 30, math.sin(a) * 30, 10), (2, 2, 20), "#2a2d33", "Metal", rot=(0, 0, i * 36))
    for (x, y, r) in ((-14, 12, 20), (15, 10, -15), (-10, -15, 40), (16, -12, 10), (0, 19, 0)):
        part("Crate", "Block", (x, y, 2), (4, 4, 4), "#4a4f3a", "Metal", rot=(0, 0, r))
        part("Crate", "Block", (x + 0.4, y, 5.4), (3, 3, 3), "#4a4f3a", "Metal", rot=(0, 0, r + 20))
    sign(0, 22, 9, 22, 4, "GUN GAME", "#111216", "#ffb020", yaw=180, glow=True)
    for (x, y) in ((-18, -18), (18, -18), (-20, 16), (20, 16)):
        lamp(x, y, 14, "#9ec8ff", 40, 0.8, 0.6)
    pop()
    return {"Lobby": {}}

# ==================================================================== ejecución
attrs = {}
groups = {}
import json
all_out = {}
for fn, render_target in ((map_marea, ((0, 0, 10), 170 * MAP_SCALE, 110 * MAP_SCALE)), (maps_v2.map_prueba2, ((0, 0, 5), 190, 150)), (maps_v2.map_frontera2, ((0, -6, 5), 260, 190)), (lobby_stage, None)):
    a = fn()
    name = list(a.keys())[0]
    tmp = os.path.join(OUT, name + ".json")
    n = export_json(tmp, {name: ["Geometry", "Spawns", "Bounds", "Lights", "Water", "Focus"]}, a)
    with open(tmp, encoding="utf-8") as f:
        all_out.update(json.load(f))
    os.remove(tmp)
    if render_target:
        render_preview(os.path.join(OUT, "preview_" + name + ".png"), *render_target)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "map_" + name + ".blend"))
    # modelos exportados (entregables): GLB y FBX con la geometría del mapa
    try:
        bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "map_" + name + ".glb"), export_format='GLB', use_selection=False)
        bpy.ops.export_scene.fbx(filepath=os.path.join(OUT, "map_" + name + ".fbx"), use_selection=False, apply_scale_options='FBX_SCALE_UNITS')
    except Exception as ex:
        print(f"[GG] exportación GLB/FBX de {name} falló: {ex}")
    print(f"[GG] {name}: {n} piezas")
with open(os.path.join(OUT, "maps.json"), "w", encoding="utf-8") as f:
    json.dump(all_out, f)
print("[GG] maps.json escrito")
