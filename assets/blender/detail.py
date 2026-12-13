# detail.py — biblioteca de modelado detallado para los mapas de GUN GAME (Blender 5.x, headless).
# Construye arquitectura y objetos con piezas de Roblox (Block/Wedge/Cylinder/Ball + materiales
# texturizados), en studs reales (1 unidad de Blender = 1 stud, Z arriba). Todo se agrupa con
# push()/pop() de gglib, así cada edificio o vehículo se diseña en coordenadas locales y se coloca
# girado donde haga falta. Las piezas pequeñas decorativas no colisionan (movimiento fluido).
import math, random
from gglib import part, box, cyl, ball, wall, floor_holes, stairs, ramp, lamp, sign, push, pop, begin_prop, end_prop, _prop

DOOR_W, DOOR_H = 4.6, 7.6
STORY = 12.0

# ------------------------------------------------------------------------------ utilidades
def deco(name, x0, y0, z0, x1, y1, z1, color, mat="SmoothPlastic", **kw):
    """Caja decorativa sin colisión."""
    kw.setdefault("collide", False)
    return box(x0, y0, z0, x1, y1, z1, color, mat, name=name, **kw)

def beam(p, q, w, h, color, mat="Metal", name="Beam", collide=True, **kw):
    """Viga recta entre dos puntos 3D (sección w x h)."""
    dx, dy, dz = q[0] - p[0], q[1] - p[1], q[2] - p[2]
    L = math.sqrt(dx * dx + dy * dy + dz * dz)
    if math.hypot(dx, dy) < 1e-4:
        # vertical: caja sin giro (evita el bloqueo de cardán al exportar los ángulos a Roblox)
        return part(name, "Block", ((p[0] + q[0]) / 2, (p[1] + q[1]) / 2, (p[2] + q[2]) / 2), (w, h, L), color, mat,
                    collide=collide, scale="none", **kw)
    yaw = math.degrees(math.atan2(dy, dx))
    pitch = -math.degrees(math.atan2(dz, math.hypot(dx, dy)))
    return part(name, "Block", ((p[0] + q[0]) / 2, (p[1] + q[1]) / 2, (p[2] + q[2]) / 2), (L, w, h), color, mat,
                rot=(0, pitch, yaw), collide=collide, scale="none", **kw)

# ------------------------------------------------------------------------------ fachadas
def facade(x0, y0, x1, y1, z0, h, t=1.0, wins=(), doors=(), color="#b9a48a", mat="Brick",
           frame="#e9e4d8", fmat="Wood", sill="#c9c2b5", name="Wall", plinth=None, cornice=None,
           bars=False, mullion=True, glass=False, shutters=None, planters=None, band=None, skin=None):
    """Muro con ventanas y puertas enmarcadas por ambas caras.
    wins:  [(desde, ancho, antepecho, dintel)]  ·  doors: [(desde, ancho, alto)]  (a lo largo del muro).
    shutters = color de contraventanas de lamas (cara exterior, ancho limitado por los huecos vecinos);
    planters = color de jardineras con flores sobre el alféizar; band = imposta corrida a media altura de forjado.
    skin = nº de objeto de la piel de Sculta del edificio: los recercados exteriores, alféizares, dinteles,
    zócalo y cornisa quedan en ese grupo (en Roblox se ocultan si la piel existe; sin piel se ven igual)."""
    def ext(on):
        if skin:
            if on:
                _prop.append(skin)
            else:
                _prop.pop()
    ops = [(a, w, zb, zt) for (a, w, zb, zt) in wins] + [(a, w, 0, ht) for (a, w, ht) in doors]
    wall(x0, y0, x1, y1, z0, h, t=t, openings=ops, color=color, mat=mat, name=name)
    dx, dy = x1 - x0, y1 - y0
    L = math.hypot(dx, dy)
    yaw = math.degrees(math.atan2(dy, dx))
    push(x0, y0, z0, yaw)
    ft = 0.35  # grosor del marco
    for (a, w, zb, zt) in wins:
        for side in (-1, 1):
            yo = side * (t / 2 + 0.12)
            if side == -1:
                ext(True)
            deco("WinFrame", a - ft, yo - 0.12, zb - ft, a, yo + 0.12, zt + ft, frame, fmat)
            deco("WinFrame", a + w, yo - 0.12, zb - ft, a + w + ft, yo + 0.12, zt + ft, frame, fmat)
            deco("WinFrame", a, yo - 0.12, zt, a + w, yo + 0.12, zt + ft, frame, fmat)
            if side == -1:
                ext(False)
        # alféizar saliente por fuera (-Y local) y dintel
        ext(True)
        deco("Sill", a - 0.6, -t / 2 - 0.7, zb - 0.45, a + w + 0.6, t / 2 + 0.2, zb, sill, "Concrete")
        deco("Lintel", a - 0.5, -t / 2 - 0.25, zt + ft, a + w + 0.5, -t / 2, zt + ft + 0.6, sill, "Concrete")
        ext(False)
        if mullion:
            deco("Mullion", a + w / 2 - 0.1, -0.1, zb, a + w / 2 + 0.1, 0.1, zt, frame, fmat)
            deco("Mullion", a, -0.1, (zb + zt) / 2 - 0.1, a + w, 0.1, (zb + zt) / 2 + 0.1, frame, fmat)
        if bars:
            for k in range(1, 4):
                bx = a + w * k / 4
                deco("WinBar", bx - 0.08, -t / 2 - 0.3, zb, bx + 0.08, -t / 2 - 0.15, zt, "#3a3a3a", "Metal")
        if glass:
            deco("Glass", a, -0.06, zb, a + w, 0.06, zt, "#9fb8c4", "Glass", transp=0.55, refl=0.15)
    for (a, w, ht) in doors:
        for side in (-1, 1):
            yo = side * (t / 2 + 0.15)
            if side == -1:
                ext(True)
            deco("DoorFrame", a - 0.45, yo - 0.15, 0, a, yo + 0.15, ht + 0.45, frame, fmat)
            deco("DoorFrame", a + w, yo - 0.15, 0, a + w + 0.45, yo + 0.15, ht + 0.45, frame, fmat)
            deco("DoorFrame", a, yo - 0.15, ht, a + w, yo + 0.15, ht + 0.45, frame, fmat)
            if side == -1:
                ext(False)
        deco("Threshold", a - 0.3, -t / 2 - 0.5, 0, a + w + 0.3, t / 2 + 0.5, 0.18, sill, "Concrete")
    if shutters:
        spans = sorted([(a, a + w) for (a, w, zb, zt) in wins] + [(a, a + w) for (a, w, ht) in doors])
        for (a, w, zb, zt) in wins:
            left = max([e for (s, e) in spans if e <= a] + [0.0])
            right = min([s for (s, e) in spans if s >= a + w] + [L])
            yo = -t / 2 - 0.2
            for (x0s, x1s) in ((max(left + (0 if left == 0 else (a - left) / 2), a - ft - w * 0.45), a - ft),
                               (a + w + ft, min(right - (0 if right == L else (right - a - w) / 2), a + w + ft + w * 0.45))):
                if x1s - x0s < 1.0:
                    continue
                deco("Shutter", x0s, yo - 0.1, zb, x1s, yo + 0.1, zt, shutters, "Wood")
                for zz in (zb + (zt - zb) * 0.33, zb + (zt - zb) * 0.66):
                    deco("ShutterRail", x0s + 0.12, yo - 0.2, zz - 0.12, x1s - 0.12, yo - 0.1, zz + 0.12, shutters, "Wood")
    if planters:
        for (a, w, zb, zt) in wins:
            deco("Planter", a + 0.2, -t / 2 - 0.65, zb, a + w - 0.2, -t / 2 - 0.05, zb + 0.75, planters, "Wood")
            deco("Flowers", a + 0.35, -t / 2 - 0.55, zb + 0.75, a + w - 0.35, -t / 2 - 0.15, zb + 1.2, "#5f8a3e", "Grass")
            for k in range(3):
                fx = a + w * (0.25 + 0.25 * k)
                ball(fx, -t / 2 - 0.35, zb + 1.25, 0.45, ("#d2453a", "#e8c13a", "#c95aa0")[k], "SmoothPlastic", name="Bloom", collide=False, scale="none")
    if band:
        deco("Band", -0.2, -t / 2 - 0.3, h - 0.35, L + 0.2, -t / 2, h + 0.15, band, "Concrete")
    if plinth:
        ext(True)
        deco("Plinth", 0, -t / 2 - 0.25, 0, L, -t / 2, 1.4, plinth, "Concrete")
        ext(False)
        deco("Plinth", 0, t / 2, 0, L, t / 2 + 0.25, 1.0, plinth, "Concrete")
    if cornice:
        ext(True)
        deco("Cornice", -0.4, -t / 2 - 0.6, h - 0.8, L + 0.4, t / 2 + 0.2, h, cornice, "Concrete")
        deco("Cornice", -0.2, -t / 2 - 0.35, h - 1.5, L + 0.2, -t / 2, h - 0.8, cornice, "Concrete")
        ext(False)
    pop()

def wall_lantern(x, y, z, yaw, frame="#2b2b2b", light=False):
    """Farol de pared: escuadra, linterna con marco y vidrio cálido. Coordenadas: punto en la cara del muro."""
    push(x, y, z, yaw)
    deco("LanternBracket", -0.12, -0.9, 0.9, 0.12, 0, 1.15, frame, "Metal")
    deco("LanternPlate", -0.4, -0.15, 0.2, 0.4, 0, 1.4, frame, "Metal")
    deco("LanternCap", -0.45, -1.35, 0.85, 0.45, -0.45, 1.05, frame, "Metal")
    deco("LanternGlass", -0.32, -1.22, -0.25, 0.32, -0.58, 0.85, "#ffd48a", "Neon")
    deco("LanternBase", -0.4, -1.3, -0.4, 0.4, -0.5, -0.25, frame, "Metal")
    if light:
        lamp(0, -0.9, 0.3, "#ffd9a0", 14, 0.9, 0.2)
    pop()

def utility_meter(x, y, z, yaw):
    """Contador eléctrico con caja, tubo de acometida hasta el alero y codo."""
    push(x, y, z, yaw)
    deco("Meter", -0.7, -0.45, 3.4, 0.7, 0, 5.6, "#8f948f", "Metal")
    deco("MeterDial", -0.35, -0.55, 4.6, 0.35, -0.45, 5.2, "#d9e0dc", "Glass")
    cyl(0, -0.25, 7.8, 4.4, 0.3, "#6e706c", "Metal", axis="Z", name="Conduit", collide=False, scale="none")
    cyl(0, -0.25, 1.9, 3.0, 0.3, "#6e706c", "Metal", axis="Z", name="Conduit", collide=False, scale="none")
    pop()

def open_door(x, y, z, yaw, w=DOOR_W, h=DOOR_H, color="#6b4a32", ang=75):
    """Hoja de puerta abierta (sin colisión) con pomo."""
    push(x, y, z, yaw)
    push(0, 0, 0, ang)
    deco("DoorLeaf", 0, -0.12, 0.05, w, 0.12, h - 0.05, color, "Wood")
    deco("DoorPanel", 0.5, -0.2, 0.6, w - 0.5, -0.12, h * 0.45, color, "Wood")
    deco("DoorPanel", 0.5, -0.2, h * 0.52, w - 0.5, -0.12, h - 0.6, color, "Wood")
    ball(w - 0.5, -0.3, h * 0.48, 0.3, "#c9b27a", "Metal", name="Knob", collide=False)
    pop()
    pop()

def gable_roof(x0, y0, x1, y1, z, rise, color="#5b3f33", mat="Slate", over=1.2, fascia="#e9e4d8", ridge=True):
    """Tejado a dos aguas con la cumbrera a lo largo de X (cierra los hastiales)."""
    W, D = x1 - x0, y1 - y0
    half = D / 2 + over
    r = rise * half / (D / 2)
    zb = z - (r - rise)
    cy = (y0 + y1) / 2
    # mitad sur: el lado alto (cumbrera) queda hacia +Y → girar 180°
    part("Roof", "Wedge", ((x0 + x1) / 2, cy - half / 2, zb + r / 2), (W + 2 * over, half, r), color, mat, rot=(0, 0, 180), scale="none")
    part("Roof", "Wedge", ((x0 + x1) / 2, cy + half / 2, zb + r / 2), (W + 2 * over, half, r), color, mat, scale="none")
    if ridge:
        cyl((x0 + x1) / 2, cy, z + rise + 0.05, W + 2 * over + 0.2, 0.9, color, mat, axis="X", name="Ridge", collide=False, scale="none")
    # imposta / tablas de alero
    deco("Fascia", x0 - over, y0 - over - 0.25, zb - 0.6, x1 + over, y0 - over + 0.05, zb + 0.3, fascia, "Wood")
    deco("Fascia", x0 - over, y1 + over - 0.05, zb - 0.6, x1 + over, y1 + over + 0.25, zb + 0.3, fascia, "Wood")
    # canalones y bajantes
    for yy in (y0 - over - 0.5, y1 + over + 0.5):
        cyl((x0 + x1) / 2, yy, zb - 0.2, W + 2 * over, 0.5, "#8c8c8c", "Metal", axis="X", name="Gutter", collide=False, scale="none")
        cyl(x0 - over + 0.5, yy, zb / 2, zb, 0.35, "#8c8c8c", "Metal", axis="Z", name="Downpipe", collide=False, scale="none")

def flat_roof(x0, y0, x1, y1, z, color="#4a4a4a", parapet="#8a7a6a", pmat="Brick", ph=1.6, t=0.8, hole=None, skip=()):
    """Azotea con pretil. skip = lados sin pretil (0 sur, 1 norte, 2 oeste, 3 este) para accesos."""
    floor_holes(x0, y0, x1, y1, z + t, t=t, holes=[hole] if hole else [], color=color, mat="Concrete", name="Roof")
    sides = ((x0, y0, x1, y0 + 0.6), (x0, y1 - 0.6, x1, y1), (x0, y0, x0 + 0.6, y1), (x1 - 0.6, y0, x1, y1))
    for i, (a, b, c, d) in enumerate(sides):
        if i in skip:
            continue
        box(a, b, z + t, c, d, z + t + ph, parapet, pmat, name="Parapet")
        deco("Coping", a - 0.1, b - 0.1, z + t + ph, c + 0.1, d + 0.1, z + t + ph + 0.25, "#9a9590", "Concrete")

def chimney(x, y, zroof, h=7, color="#7a4a3a"):
    box(x - 1.2, y - 1.2, zroof - 2, x + 1.2, y + 1.2, zroof + h, color, "Brick", name="Chimney")
    deco("ChimneyCap", x - 1.5, y - 1.5, zroof + h, x + 1.5, y + 1.5, zroof + h + 0.4, "#5e5e5e", "Concrete")

def ac_unit(x, y, z, yaw=0):
    push(x, y, z, yaw)
    box(-1.6, -1.2, 0, 1.6, 1.2, 2.2, "#c9c9c4", "Metal", name="ACUnit")
    cyl(0, -1.25, 1.1, 0.1, 1.8, "#3c3c3c", "DiamondPlate", axis="Y", name="ACFan", collide=False)
    pop()

def pipe_run(p, q, d=0.6, color="#7d7468"):
    beam(p, q, d, d, color, "Metal", name="Pipe", collide=False)

# ------------------------------------------------------------------------------ interiores
def table(x, y, z, w=4, d=2.6, color="#6b4a32", yaw=0, chairs=True):
    push(x, y, z, yaw)
    box(-w / 2, -d / 2, 2.6, w / 2, d / 2, 3.0, color, "Wood", name="Table")
    for sx in (-1, 1):
        for sy in (-1, 1):
            deco("TableLeg", sx * (w / 2 - 0.4) - 0.15, sy * (d / 2 - 0.3) - 0.15, 0, sx * (w / 2 - 0.4) + 0.15, sy * (d / 2 - 0.3) + 0.15, 2.6, color, "Wood")
    if chairs:
        for sx in (-1, 1):
            push(sx * (w / 2 + 0.9), 0, 0, 90 if sx > 0 else -90)
            box(-0.8, -0.8, 1.6, 0.8, 0.8, 1.9, color, "Wood", name="Chair", collide=False)
            deco("ChairBack", -0.8, 0.6, 1.9, 0.8, 0.8, 3.8, color, "Wood")
            for cx in (-0.6, 0.6):
                for cy2 in (-0.6, 0.6):
                    deco("ChairLeg", cx - 0.1, cy2 - 0.1, 0, cx + 0.1, cy2 + 0.1, 1.6, color, "Wood")
            pop()
    pop()

def sofa(x, y, z, L=6, yaw=0, color="#7a6a58"):
    push(x, y, z, yaw)
    box(-L / 2, -1.3, 0, L / 2, 1.3, 1.6, color, "Fabric", name="Sofa")
    box(-L / 2, 0.8, 1.6, L / 2, 1.3, 3.4, color, "Fabric", name="SofaBack")
    for s in (-1, 1):
        box(s * L / 2 - 0.5, -1.3, 1.6, s * L / 2 + 0.0 if s > 0 else s * L / 2 + 0.5, 1.3, 2.4, color, "Fabric", name="SofaArm", collide=False)
    for i in range(int(L // 2)):
        deco("Cushion", -L / 2 + 0.3 + i * 2, -1.1, 1.6, -L / 2 + 2.1 + i * 2, 0.7, 2.0, color, "Fabric")
    pop()

def bed(x, y, z, yaw=0, color="#e8e2d6", frame="#5a3e2a"):
    push(x, y, z, yaw)
    box(-2.3, -3.6, 0, 2.3, 3.6, 1.4, frame, "Wood", name="BedFrame")
    deco("Mattress", -2.1, -3.4, 1.4, 2.1, 3.4, 2.2, color, "Fabric")
    deco("Pillow", -1.8, 2.2, 2.2, 1.8, 3.2, 2.7, "#f4f1ea", "Fabric")
    deco("Blanket", -2.15, -3.45, 1.9, 2.15, 0.5, 2.3, "#5d6f86", "Fabric")
    box(-2.3, 3.4, 0, 2.3, 3.8, 4.2, frame, "Wood", name="Headboard", collide=False)
    pop()

def shelf(x, y, z, L=6, h=7, yaw=0, color="#5d5348", goods=True, rnd=None):
    rnd = rnd or random.Random(int(x * 13 + y * 7))
    push(x, y, z, yaw)
    for sx in (-L / 2, L / 2 - 0.3):
        box(sx, -1, 0, sx + 0.3, 1, h, color, "Metal", name="ShelfPost")
    for k in range(4):
        zz = 0.4 + k * (h - 0.6) / 3
        deco("ShelfBoard", -L / 2, -1, zz, L / 2, 1, zz + 0.2, color, "Metal")
        if goods and k < 3:
            gx = -L / 2 + 0.5
            while gx < L / 2 - 1:
                s = 0.6 + rnd.random() * 0.8
                c = rnd.choice(["#8a6a3c", "#a8a090", "#6d7f5a", "#b5523b", "#3f5f7a"])
                deco("Goods", gx, -0.7, zz + 0.2, gx + s, 0.7, zz + 0.2 + s, c, "Cardboard" if rnd.random() < 0.6 else "Plastic")
                gx += s + 0.25
    pop()

def counter(x, y, z, L=6, yaw=0, color="#d9d2c4", top="#4a4a4a"):
    push(x, y, z, yaw)
    box(-L / 2, -1.2, 0, L / 2, 1.2, 3.2, color, "Wood", name="Counter")
    deco("CounterTop", -L / 2 - 0.15, -1.35, 3.2, L / 2 + 0.15, 1.35, 3.45, top, "Marble")
    pop()

def kitchen(x, y, z, L=10, yaw=0):
    push(x, y, z, yaw)
    counter(0, 0, 0, L, 0, "#e6e1d6", "#3c3c3c")
    box(L / 2 + 0.2, -1.3, 0, L / 2 + 2.8, 1.3, 6.8, "#dcdcd6", "Metal", name="Fridge")
    deco("FridgeLine", L / 2 + 0.2, -1.4, 4.2, L / 2 + 2.8, -1.3, 4.35, "#9a9a9a", "Metal")
    deco("Sink", -1.2, -0.9, 3.3, 1.2, 0.9, 3.5, "#b9bec2", "Metal")
    deco("UpperCab", -L / 2, 0.6, 5.2, L / 2, 1.3, 7.6, "#e6e1d6", "Wood")
    pop()

def tv_set(x, y, z, yaw=0):
    push(x, y, z, yaw)
    box(-2, -0.8, 0, 2, 0.8, 2.2, "#4a3a2c", "Wood", name="TVStand")
    box(-1.6, -0.5, 2.2, 1.6, 0.6, 4.6, "#2a2a2a", "SmoothPlastic", name="TV")
    deco("Screen", -1.3, -0.56, 2.5, 1.3, -0.5, 4.2, "#20303a", "Glass", refl=0.2)
    pop()

def rug(x0, y0, x1, y1, z, color="#7a3b2e"):
    deco("Rug", x0, y0, z, x1, y1, z + 0.08, color, "Fabric")

def ceiling_light(x, y, z, color="#fff2d6", rng=18, bright=0.9):
    deco("LightFixture", x - 0.8, y - 0.8, z - 0.3, x + 0.8, y + 0.8, z, "#d8d8d8", "Metal")
    lamp(x, y, z - 0.5, color, rng, bright, 0.6)

def fluo_tube(x, y, z, L=6, yaw=0, light=True, rng=20, bright=0.8):
    push(x, y, z, yaw)
    deco("FluoHousing", -L / 2, -0.6, -0.2, L / 2, 0.6, 0.2, "#cfcfcf", "Metal")
    for s in (-0.25, 0.25):
        cyl(0, s, -0.35, L - 0.4, 0.3, "#f4fbff", "Neon", axis="X", name="FluoTube", collide=False, scale="none")
    pop()
    if light:
        lamp(x, y, z - 0.8, "#e8f4ff", rng, bright, 0.3)

# ------------------------------------------------------------------------------ exterior
def crate_stack(x, y, z, yaw=0, n=3, s=4, color="#8a6a3c", rnd=None):
    rnd = rnd or random.Random(int(x * 31 + y * 17))
    push(x, y, z, yaw)
    for i in range(n):
        ox = (i % 2) * (s + 0.2)
        oz = (i // 2) * s
        part("Crate", "Block", (ox, 0, oz + s / 2), (s, s, s), color, "WoodPlanks", rot=(0, 0, rnd.uniform(-6, 6)), scale="none")
        for e in (-s / 2 - 0.05, s / 2 + 0.05):
            deco("CrateBand", ox - s / 2, e - 0.05, oz + s * 0.15, ox + s / 2, e + 0.05, oz + s * 0.3, "#5a4024", "Wood")
            deco("CrateBand", ox - s / 2, e - 0.05, oz + s * 0.7, ox + s / 2, e + 0.05, oz + s * 0.85, "#5a4024", "Wood")
    pop()

def barrel(x, y, z, color="#4c6a4a", tipped=False):
    if tipped:
        cyl(x, y, z + 1.4, 3.6, 2.8, color, "Metal", axis="X", name="Barrel", scale="none")
    else:
        begin_prop("Barrel", x, y, z, 0, (1.0, 1.0, 1.0), color)
        cyl(x, y, z + 1.8, 3.6, 2.8, color, "Metal", axis="Z", name="Barrel", scale="none")
        for zz in (0.9, 2.7):
            cyl(x, y, z + zz, 0.2, 2.95, "#3a3a3a", "Metal", axis="Z", name="BarrelRing", collide=False, scale="none")
        end_prop()

def pallet(x, y, z, yaw=0, load=True):
    push(x, y, z, yaw)
    for k in range(5):
        deco("PalletSlat", -2, -2 + k * 0.95, 0.55, 2, -1.55 + k * 0.95, 0.75, "#a88a5c", "WoodPlanks")
    box(-2, -2, 0, 2, 2, 0.55, "#8a6e48", "WoodPlanks", name="Pallet")
    if load:
        box(-1.8, -1.8, 0.75, 1.8, 1.8, 3.4, "#c2b8a0", "Fabric", name="PalletLoad")
    pop()

def sandbags(x, y, z, L=6, yaw=0, rows=3):
    push(x, y, z, yaw)
    for r in range(rows):
        off = (r % 2) * 0.9
        k = 0
        xx = -L / 2 + off
        while xx < L / 2 - 0.5:
            part("Sandbag", "Block", (xx + 0.9, 0, r * 0.95 + 0.48), (1.8, 1.4, 0.95), "#a89878", "Fabric", rot=(0, 0, (k % 3 - 1) * 4), scale="none")
            xx += 1.85
            k += 1
    pop()

def dumpster(x, y, z, yaw=0, color="#2f5a3f"):
    push(x, y, z, yaw)
    box(-3.2, -1.8, 0.4, 3.2, 1.8, 4.2, color, "Metal", name="Dumpster")
    part("DumpsterLid", "Block", (0, -0.2, 4.6), (6.6, 3.8, 0.25), "#2a2a2a", "Plastic", rot=(10, 0, 0), collide=False, scale="none")
    for sx in (-2.6, 2.6):
        cyl(sx, 0, 0.3, 3.2, 0.6, "#1b1b1b", "Rubber", axis="Y", name="Caster", collide=False, scale="none")
    pop()

def hydrant(x, y, z, color="#b83a2a"):
    cyl(x, y, z + 1.2, 2.4, 1.0, color, "Metal", name="Hydrant", scale="none")
    ball(x, y, z + 2.5, 1.0, color, "Metal", name="HydrantTop", collide=False)
    cyl(x, y, z + 1.6, 1.6, 0.45, color, "Metal", axis="X", name="HydrantNozzle", collide=False, scale="none")

def mailbox(x, y, z, yaw=0, color="#2f4f7a"):
    push(x, y, z, yaw)
    box(-0.15, -0.15, 0, 0.15, 0.15, 3.4, "#e8e4da", "Wood", name="MailPost", collide=False)
    box(-0.6, -1.0, 3.4, 0.6, 1.0, 4.4, color, "Metal", name="Mailbox", collide=False)
    deco("MailFlag", 0.6, 0.2, 3.9, 0.7, 0.4, 5.0, "#c0392b", "Metal")
    pop()

def bench(x, y, z, yaw=0):
    push(x, y, z, yaw)
    begin_prop("Bench", 0, 0, 0)
    for k in range(3):
        deco("BenchSlat", -3, -0.9 + k * 0.6, 1.8, 3, -0.5 + k * 0.6, 2.0, "#7a5a3a", "WoodPlanks")
    deco("BenchBack", -3, 0.8, 2.2, 3, 1.0, 3.6, "#7a5a3a", "WoodPlanks")
    for sx in (-2.6, 2.6):
        box(sx - 0.15, -1, 0, sx + 0.15, 1, 1.8, "#2c2c2c", "Metal", name="BenchLeg", collide=False)
    end_prop()
    pop()

def cone(x, y, z):
    cyl(x, y, z + 0.1, 0.2, 1.4, "#e0602a", "Plastic", name="ConeBase", collide=False, scale="none")
    for k, d in enumerate((1.0, 0.75, 0.5)):
        cyl(x, y, z + 0.45 + k * 0.55, 0.55, d, "#f07030" if k != 1 else "#f2f2f2", "Plastic", name="Cone", collide=False, scale="none")

def street_lamp(x, y, z, yaw=0, h=16, light=True, color="#ffd9a6", rng=30, bright=1.1):
    push(x, y, z, yaw)
    begin_prop("StreetLamp", 0, 0, 0, 0, (1.0, 1.0, h / 16.0))
    cyl(0, 0, 0.6, 1.2, 1.4, "#3d3d3d", "Metal", name="LampBase", scale="none")
    cyl(0, 0, h / 2, h, 0.55, "#4a4a4a", "Metal", name="LampPole", scale="none")
    beam((0, 0, h - 0.4), (3.2, 0, h + 0.4), 0.35, 0.35, "#4a4a4a", "Metal", name="LampArm", collide=False)
    deco("LampHead", 2.6, -0.7, h - 0.1, 4.6, 0.7, h + 0.6, "#3a3a3a", "Metal")
    deco("LampGlow", 2.8, -0.5, h - 0.25, 4.4, 0.5, h - 0.1, "#fff1d0", "Neon")
    end_prop()
    pop()
    if light:
        a = math.radians(yaw)
        lamp(x + math.cos(a) * 3.6, y + math.sin(a) * 3.6, z + h - 1, color, rng, bright, 0.3)

def power_pole(x, y, z, h=24, color="#5e4a38"):
    cyl(x, y, h / 2 + z, h, 1.0, color, "Wood", name="PowerPole", scale="none")
    deco("CrossArm", x - 3.5, y - 0.3, z + h - 2, x + 3.5, y + 0.3, z + h - 1.4, color, "Wood")
    for k in (-3, -1, 1, 3):
        cyl(x + k, y, z + h - 1.1, 0.6, 0.35, "#a8b8a0", "Glass", name="Insulator", collide=False, scale="none")
    cyl(x + 0.9, y, z + h - 5, 2.2, 1.6, "#7a7a7a", "Metal", name="Transformer", collide=False, scale="none")

def wires(p, q, sag=1.5, n=4):
    """Cable con caída (catenaria aproximada por tramos)."""
    pts = []
    for i in range(n + 1):
        t = i / n
        pts.append((p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t, p[2] + (q[2] - p[2]) * t - sag * 4 * t * (1 - t)))
    for i in range(n):
        beam(pts[i], pts[i + 1], 0.12, 0.12, "#1c1c1c", "SmoothPlastic", name="Wire", collide=False)

def pine(x, y, z, h=26, rnd=None):
    rnd = rnd or random.Random(int(x * 7 + y * 3))
    sc = h / 30.0
    begin_prop("Pine", x, y, z, rnd.uniform(0, 360), (sc, sc, sc))
    cyl(x, y, z + h * 0.3, h * 0.6, 1.3, "#4a3a2c", "Wood", name="PineTrunk", scale="none")
    layers = 6
    for k in range(layers):
        t = k / (layers - 1)
        d = (h * 0.42) * (1 - t * 0.8) + rnd.uniform(-0.6, 0.6)
        zz = z + h * 0.22 + t * h * 0.72
        col = rnd.choice(["#2f4a32", "#34503a", "#2a4430", "#3a5640"])
        cyl(x, y, zz, h * 0.16, d, col, "Grass", axis="Z", name="PineLeaves", collide=False, scale="none")
    cyl(x, y, z + h * 0.98, h * 0.08, h * 0.06, "#2f4a32", "Grass", name="PineTop", collide=False, scale="none")
    end_prop()

def bush(x, y, z, d=4, color="#4f6a3a"):
    ball(x, y, z + d * 0.35, d, color, "Grass", name="Bush", collide=False)

def leafy_tree(x, y, z, h=18, color="#5b7a3c", rnd=None):
    rnd = rnd or random.Random(int(x * 5 + y * 11))
    sc = h / 18.0
    begin_prop("LeafyTree", x, y, z, rnd.uniform(0, 360), (sc, sc, sc), color)
    cyl(x, y, z + h * 0.35, h * 0.7, 1.4, "#5a4632", "Wood", name="TreeTrunk", scale="none")
    for k in range(5):
        a = rnd.uniform(0, math.tau)
        r = rnd.uniform(1, 3.2)
        d = rnd.uniform(6, 9)
        ball(x + math.cos(a) * r, y + math.sin(a) * r, z + h * 0.72 + rnd.uniform(-1, 2), d, color, "Grass", name="TreeLeaves", collide=False)
    end_prop()

def chain_fence(x0, y0, x1, y1, z, h=9, post=8.0, color="#8d9295"):
    dx, dy = x1 - x0, y1 - y0
    L = math.hypot(dx, dy)
    n = max(1, int(L // post))
    for i in range(n + 1):
        t = i / n
        cyl(x0 + dx * t, y0 + dy * t, z + h / 2, h, 0.4, color, "Metal", name="FencePost", scale="none")
    yaw = math.degrees(math.atan2(dy, dx))
    part("FenceMesh", "Block", ((x0 + x1) / 2, (y0 + y1) / 2, z + h / 2), (L, 0.15, h), "#9aa0a3", "DiamondPlate", rot=(0, 0, yaw), transp=0.72, scale="none")
    beam((x0, y0, z + h), (x1, y1, z + h), 0.25, 0.25, color, "Metal", name="FenceRail", collide=False)
    beam((x0, y0, z + 0.4), (x1, y1, z + 0.4), 0.2, 0.2, color, "Metal", name="FenceRail", collide=False)

def picket_fence(x0, y0, x1, y1, z, h=3.6, color="#efeae0", gap=None):
    """Valla de tablillas; gap = (desde, ancho) hueco de paso."""
    dx, dy = x1 - x0, y1 - y0
    L = math.hypot(dx, dy)
    yaw = math.degrees(math.atan2(dy, dx))
    push(x0, y0, z, yaw)
    segs = [(0, L)] if not gap else [(0, gap[0]), (gap[0] + gap[1], L)]
    for (a, b) in segs:
        if b - a < 0.5:
            continue
        box(a, -0.15, 0.9, b, 0.15, 1.4, color, "Wood", name="FenceRail")
        deco("FenceRail", a, -0.15, h - 1.0, b, 0.15, h - 0.6, color, "Wood")
        xx = a + 0.2
        while xx < b - 0.3:
            deco("Picket", xx, -0.3, 0, xx + 0.5, -0.15, h, color, "Wood")
            xx += 0.95
    pop()

def low_wall(x0, y0, x1, y1, z, h=3.2, t=1.0, color="#a89a88", mat="Brick"):
    wall(x0, y0, x1, y1, z, h, t=t, color=color, mat=mat, name="LowWall")
    dx, dy = x1 - x0, y1 - y0
    L = math.hypot(dx, dy)
    yaw = math.degrees(math.atan2(dy, dx))
    push(x0, y0, z, yaw)
    deco("WallCap", -0.2, -t / 2 - 0.2, h, L + 0.2, t / 2 + 0.2, h + 0.35, "#b9b3a8", "Concrete")
    pop()

def hedge(x0, y0, x1, y1, z, h=4.0, color="#4a6836"):
    box(x0, y0, z, x1, y1, z + h, color, "Grass", name="Hedge")

# ------------------------------------------------------------------------------ vehículos
def vehicle(x, y, z, yaw=0, color="#9b2d20", kind="sedan", rnd=None):
    """Vehículos de varias piezas: carrocería, capó, cabina acristalada, parachoques, faros, ruedas."""
    begin_prop("Car_" + kind, x, y, z, yaw, color=color)
    push(x, y, z, yaw)
    glass_c = "#25323a"
    def wheel(wx, wy, d=2.2, w=1.0):
        cyl(wx, wy, d / 2, w, d, "#161616", "Rubber", axis="Y", name="Wheel", collide=False, scale="none")
        cyl(wx, wy + (0.52 if wy > 0 else -0.52) * w, d / 2, 0.1, d * 0.55, "#a8a8a8", "Metal", axis="Y", name="Hubcap", collide=False, scale="none")
    if kind in ("sedan", "coupe"):
        L, W = 9.6, 4.4
        box(-L / 2, -W / 2, 0.9, L / 2, W / 2, 2.6, color, "Metal", name="CarBody")
        part("CarHood", "Wedge", (L / 2 - 1.6, 0, 2.95), (W, 3.2, 0.7), color, "Metal", rot=(0, 0, -90), collide=False, scale="none")
        box(-2.6, -W / 2 + 0.2, 2.6, 1.6, W / 2 - 0.2, 4.4, color, "Metal", name="CarCabin")
        deco("CarGlass", -2.5, -W / 2 + 0.15, 2.75, 1.5, W / 2 - 0.15, 4.25, glass_c, "Glass", refl=0.25)
        part("Windshield", "Wedge", (2.15, 0, 3.5), (W - 0.5, 1.1, 1.8), glass_c, "Glass", rot=(0, 0, -90), collide=False, scale="none", refl=0.25)
        part("RearGlass", "Wedge", (-3.15, 0, 3.5), (W - 0.5, 1.1, 1.8), glass_c, "Glass", rot=(0, 0, 90), collide=False, scale="none", refl=0.25)
        deco("CarRoof", -2.5, -W / 2 + 0.3, 4.4, 1.5, W / 2 - 0.3, 4.6, color, "Metal")
        wx = 3.0
    elif kind == "pickup":
        L, W = 11, 4.8
        box(-L / 2, -W / 2, 1.2, L / 2, W / 2, 3.2, color, "Metal", name="TruckBody")
        box(0.2, -W / 2 + 0.1, 3.2, 3.4, W / 2 - 0.1, 5.8, color, "Metal", name="TruckCab")
        deco("CabGlass", 0.1, -W / 2 + 0.05, 3.6, 3.5, W / 2 - 0.05, 5.4, glass_c, "Glass", refl=0.25)
        deco("BedFloor", -L / 2, -W / 2 + 0.3, 3.2, -0.2, W / 2 - 0.3, 3.3, "#3a3a3a", "DiamondPlate")
        for s in (-1, 1):
            deco("BedSide", -L / 2, s * W / 2 - 0.15, 3.2, -0.2, s * W / 2 + 0.15, 4.6, color, "Metal")
        deco("Tailgate", -L / 2 - 0.1, -W / 2, 3.2, -L / 2 + 0.15, W / 2, 4.6, color, "Metal")
        wx = 3.6
    elif kind == "van":
        L, W = 12, 5.2
        box(-L / 2, -W / 2, 1.2, L / 2, W / 2, 8.2, color, "Metal", name="VanBody")
        part("VanNose", "Wedge", (L / 2 + 0.6, 0, 5.2), (W, 1.2, 3.0), color, "Metal", rot=(0, 0, -90), collide=False, scale="none")
        for s in (-1, 1):
            deco("VanGlass", L / 2 - 3, s * (W / 2 + 0.02) - 0.05, 4.6, L / 2 - 0.4, s * (W / 2 + 0.02) + 0.05, 7.0, glass_c, "Glass", refl=0.25)
            deco("VanStripe", -L / 2, s * (W / 2 + 0.03) - 0.04, 3.4, L / 2, s * (W / 2 + 0.03) + 0.04, 3.9, "#e8e2d0", "SmoothPlastic")
        deco("VanWind", L / 2 - 0.02, -W / 2 + 0.3, 5.0, L / 2 + 0.08, W / 2 - 0.3, 7.4, glass_c, "Glass", refl=0.25)
        wx = 4.0
    elif kind == "truck":
        L, W = 22, 6.6
        box(-L / 2, -W / 2, 1.6, L / 2, W / 2, 3.0, "#2a2a2a", "Metal", name="TruckChassis")
        box(L / 2 - 5.5, -W / 2, 3.0, L / 2, W / 2, 10.0, color, "Metal", name="TruckCab")
        deco("CabGlass", L / 2 - 0.05, -W / 2 + 0.4, 6.4, L / 2 + 0.05, W / 2 - 0.4, 9.2, glass_c, "Glass", refl=0.25)
        box(-L / 2, -W / 2 - 0.2, 3.0, L / 2 - 6, W / 2 + 0.2, 13.0, "#d8d4c8", "Metal", name="TruckBox")
        for k in range(8):
            xx = -L / 2 + 0.6 + k * 2.1
            for s in (-1, 1):
                deco("BoxRib", xx, s * (W / 2 + 0.2) - 0.1, 3.0, xx + 0.25, s * (W / 2 + 0.2) + 0.1, 13.0, "#b8b4a8", "Metal")
        wx = None
        for px in (-L / 2 + 2.4, -L / 2 + 5.0, L / 2 - 2.8):
            for s in (-1, 1):
                wheel(px, s * (W / 2 - 0.4), 3.0, 1.2)
    elif kind == "bus":
        L, W = 32, 7.4
        box(-L / 2, -W / 2, 1.6, L / 2, W / 2, 10.4, color, "Metal", name="BusBody")
        for s in (-1, 1):
            for k in range(9):
                xx = -L / 2 + 2 + k * 3.2
                deco("BusWindow", xx, s * (W / 2 + 0.02) - 0.06, 6.0, xx + 2.6, s * (W / 2 + 0.02) + 0.06, 9.0, glass_c, "Glass", refl=0.2)
            deco("BusStripe", -L / 2, s * (W / 2 + 0.03) - 0.05, 4.6, L / 2, s * (W / 2 + 0.03) + 0.05, 5.0, "#1f1f1f", "SmoothPlastic")
        deco("BusRearWin", -L / 2 - 0.06, -W / 2 + 0.6, 6.0, -L / 2 + 0.05, W / 2 - 0.6, 9.2, glass_c, "Glass", refl=0.2)
        deco("BusDoor", L / 2 - 4.5, -W / 2 - 0.06, 1.8, L / 2 - 2.2, -W / 2 + 0.05, 9.4, glass_c, "Glass", refl=0.2)
        deco("BusWind", L / 2 - 0.05, -W / 2 + 0.4, 5.4, L / 2 + 0.06, W / 2 - 0.4, 9.6, glass_c, "Glass", refl=0.25)
        deco("BusRoof", -L / 2 + 0.3, -W / 2 + 0.3, 10.4, L / 2 - 0.3, W / 2 - 0.3, 10.8, color, "Metal")
        wx = None
        for px in (-L / 2 + 5, L / 2 - 6):
            for s in (-1, 1):
                wheel(px, s * (W / 2 - 0.4), 3.2, 1.2)
    if wx is not None:
        for px in (-wx, wx):
            for s in (-1, 1):
                wheel(px, s * (W / 2 - 0.3))
    # parachoques, faros y pilotos
    hz = 1.6 if kind in ("sedan", "coupe") else 2.0
    deco("Bumper", L / 2 - 0.1, -W / 2 + 0.2, hz - 0.6, L / 2 + 0.35, W / 2 - 0.2, hz, "#bdbdbd", "Metal")
    deco("Bumper", -L / 2 - 0.35, -W / 2 + 0.2, hz - 0.6, -L / 2 + 0.1, W / 2 - 0.2, hz, "#bdbdbd", "Metal")
    for s in (-1, 1):
        deco("Headlight", L / 2 - 0.05, s * (W / 2 - 0.9) - 0.45, hz + 0.3, L / 2 + 0.12, s * (W / 2 - 0.9) + 0.45, hz + 0.8, "#f4f0dc", "Neon")
        deco("Taillight", -L / 2 - 0.12, s * (W / 2 - 0.7) - 0.35, hz + 0.3, -L / 2 + 0.05, s * (W / 2 - 0.7) + 0.35, hz + 0.8, "#8a1a1a", "Neon")
        deco("Mirror", L / 2 - 3.6 if kind in ("sedan", "coupe") else L / 2 - 1.2, s * (W / 2 + 0.3) - 0.15, 3.4, L / 2 - 3.1 if kind in ("sedan", "coupe") else L / 2 - 0.7, s * (W / 2 + 0.3) + 0.15, 4.0, "#2a2a2a", "Metal")
    pop()
    end_prop()

# ------------------------------------------------------------------------------ ferrocarril
def track(x0, x1, y, z=0, ties=3.2, rail="#5d5149", tie="#4a3a2c"):
    box(x0, y - 4.2, z - 0.5, x1, y + 4.2, z + 0.15, "#6f6a62", "Pebble", name="Ballast")
    xx = x0 + 0.6
    while xx < x1 - 0.6:
        deco("Tie", xx, y - 3.6, z + 0.15, xx + 1.0, y + 3.6, z + 0.55, tie, "WoodPlanks")
        xx += ties
    for s in (-1, 1):
        box(x0, y + s * 2.4 - 0.18, z + 0.55, x1, y + s * 2.4 + 0.18, z + 1.05, rail, "CorrodedMetal", name="Rail", collide=False)

def bogie(x, y, z):
    deco("BogieFrame", x - 3.2, y - 3.0, z + 0.9, x + 3.2, y + 3.0, z + 2.0, "#2b2b2b", "CorrodedMetal")
    for wx in (-1.9, 1.9):
        for s in (-1, 1):
            cyl(x + wx, y + s * 2.4, z + 1.55, 0.7, 3.0, "#3a3532", "CorrodedMetal", axis="Y", name="TrainWheel", collide=False, scale="none")
    for s in (-1, 1):
        deco("Spring", x - 0.6, y + s * 2.9 - 0.3, z + 1.3, x + 0.6, y + s * 2.9 + 0.3, z + 2.6, "#4a4a4a", "Metal")

def tank_car(x, y, z=1.05, L=36, color="#1f2224", label=True, rnd=None):
    begin_prop("TankCar", x, y, z, 0, (L / 36.0, 1, 1), color)
    push(x, y, z)
    for bx in (-L / 2 + 5, L / 2 - 5):
        bogie(bx, 0, 0)
    box(-L / 2 - 1, -1.6, 2.0, L / 2 + 1, 1.6, 3.2, "#262626", "CorrodedMetal", name="TankFrame")
    cyl(0, 0, 7.4, L, 8.8, color, "Metal", axis="X", name="TankBody", scale="none")
    for e in (-1, 1):
        cyl(e * (L / 2 + 0.25), 0, 7.4, 0.6, 8.0, color, "Metal", axis="X", name="TankEnd", collide=False, scale="none")
        cyl(e * (L / 2 + 0.6), 0, 7.4, 0.5, 6.0, color, "Metal", axis="X", name="TankEnd", collide=False, scale="none")
    for k in (-L / 3, 0, L / 3):
        cyl(k, 0, 7.4, 0.35, 9.0, "#151515", "Metal", axis="X", name="TankBand", collide=False, scale="none")
    cyl(0, 0, 12.2, 1.4, 3.0, color, "Metal", axis="Z", name="TankDome", collide=False, scale="none")
    deco("TankWalk", -3, -2.2, 11.7, 3, 2.2, 11.9, "#3a3a3a", "DiamondPlate")
    for s in (-1, 1):
        for k in range(6):
            deco("LadderRung", L / 2 - 1.8, s * 4.5 - 0.05, 2.5 + k * 1.4, L / 2 - 0.4, s * 4.5 + 0.05, 2.65 + k * 1.4, "#c9b23a", "Metal")
        deco("Hazard", -1.6, s * 4.42 - 0.05, 6.2, 1.6, s * 4.42 + 0.05, 8.6, "#e6e0c8", "SmoothPlastic")
        deco("TankStripe", -L / 2 + 2, s * 4.42 - 0.04, 4.6, -L / 2 + 2.4, s * 4.42 + 0.04, 10.0, "#c8a83a", "SmoothPlastic")
    deco("Coupler", L / 2, -0.4, 2.2, L / 2 + 1.6, 0.4, 2.8, "#2a2a2a", "Metal")
    deco("Coupler", -L / 2 - 1.6, -0.4, 2.2, -L / 2, 0.4, 2.8, "#2a2a2a", "Metal")
    pop()
    end_prop()

def box_car(x, y, z=1.05, L=34, color="#6a4232", door_open=False):
    begin_prop("BoxCar_open" if door_open else "BoxCar", x, y, z, 0, (L / 34.0, 1, 1), color)
    push(x, y, z)
    for bx in (-L / 2 + 5, L / 2 - 5):
        bogie(bx, 0, 0)
    box(-L / 2, -4.4, 2.2, L / 2, 4.4, 13.6, color, "CorrodedMetal", name="BoxCarBody")
    deco("BoxCarRoof", -L / 2 - 0.2, -4.6, 13.6, L / 2 + 0.2, 4.6, 14.1, "#4a3a32", "CorrodedMetal")
    deco("RoofWalk", -L / 2, -0.9, 14.1, L / 2, 0.9, 14.3, "#3a3a3a", "WoodPlanks")
    for s in (-1, 1):
        k = -L / 2 + 1.2
        while k < L / 2 - 1:
            deco("BoxRib", k, s * 4.45 - 0.12, 2.2, k + 0.3, s * 4.45 + 0.12, 13.6, "#523228", "CorrodedMetal")
            k += 2.6
        off = 3.5 if door_open else 0
        deco("SlideDoor", -3.5 + off, s * 4.62 - 0.15, 2.4, 3.5 + off, s * 4.62 + 0.15, 12.2, "#5a382a", "CorrodedMetal")
        deco("DoorRail", -8, s * 4.75 - 0.08, 12.3, 8, s * 4.75 + 0.08, 12.6, "#2a2a2a", "Metal")
        deco("Placard", -L / 2 + 2.5, s * 4.6 - 0.04, 9.2, -L / 2 + 7.5, s * 4.6 + 0.04, 11.2, "#d8d0b8", "SmoothPlastic")
    deco("Coupler", L / 2, -0.4, 2.2, L / 2 + 1.6, 0.4, 2.8, "#2a2a2a", "Metal")
    deco("Coupler", -L / 2 - 1.6, -0.4, 2.2, -L / 2, 0.4, 2.8, "#2a2a2a", "Metal")
    pop()
    end_prop()

def container(x, y, z, yaw=0, L=20, color="#2f5f7a"):
    begin_prop("Container", x, y, z, yaw, (L / 20.0, 1, 1), color)
    push(x, y, z, yaw)
    box(-L / 2, -4, 0, L / 2, 4, 8.6, color, "CorrodedMetal", name="Container")
    for s in (-1, 1):
        k = -L / 2 + 0.6
        while k < L / 2 - 0.5:
            deco("ContainerRib", k, s * 4.05 - 0.1, 0.4, k + 0.35, s * 4.05 + 0.1, 8.2, color, "CorrodedMetal")
            k += 1.2
    for e in (-1, 1):
        deco("ContainerDoor", e * L / 2 - 0.1, -3.8, 0.3, e * L / 2 + 0.1, 3.8, 8.3, color, "CorrodedMetal")
        for yy in (-2, -0.6, 0.6, 2):
            deco("DoorBar", e * (L / 2 + 0.15) - 0.05, yy - 0.08, 0.5, e * (L / 2 + 0.15) + 0.05, yy + 0.08, 8.1, "#3c3c3c", "Metal")
    pop()
    end_prop()

def flat_car(x, y, z=1.05, L=34, load=None):
    push(x, y, z)
    for bx in (-L / 2 + 5, L / 2 - 5):
        bogie(bx, 0, 0)
    box(-L / 2, -4.2, 2.0, L / 2, 4.2, 3.2, "#3a3330", "WoodPlanks", name="FlatDeck")
    pop()
    if load == "container":
        container(x, y, z + 3.2, 0, L - 6, "#8a3a2a")
    elif load == "pipes":
        for i, (yy, zz) in enumerate(((-2.4, 4.4), (0, 4.4), (2.4, 4.4), (-1.2, 6.5), (1.2, 6.5))):
            cyl(x, y + yy, z + zz, L - 4, 2.3, "#5a5652", "CorrodedMetal", axis="X", name="PipeLoad", scale="none")

def gantry(x, y, z, span=44, h=30, L=10, color="#7d7a70"):
    """Pórtico grúa de celosía (como la estructura remachada de la referencia)."""
    push(x, y, z)
    for sy in (-span / 2, span / 2):
        for sx in (-L / 2, L / 2):
            box(sx - 0.8, sy - 0.8, 0, sx + 0.8, sy + 0.8, h, color, "CorrodedMetal", name="GantryLeg")
        for k in range(4):
            z0, z1 = k * h / 4, (k + 1) * h / 4
            beam((-L / 2, sy, z0), (L / 2, sy, z1), 0.6, 0.6, color, "CorrodedMetal", name="GantryBrace", collide=False)
            deco("GantryTie", -L / 2, sy - 0.3, z1 - 0.3, L / 2, sy + 0.3, z1 + 0.3, color, "CorrodedMetal")
        box(-L / 2 - 1, sy - 2, 0, L / 2 + 1, sy + 2, 1.0, "#6a6a6a", "Concrete", name="GantryFoot")
    for sx in (-L / 2, L / 2):
        box(sx - 1, -span / 2 - 4, h, sx + 1, span / 2 + 4, h + 3.2, color, "DiamondPlate", name="GantryGirder")
        k = -span / 2
        while k < span / 2:
            beam((sx, k, h), (sx, k + 4, h + 3.2), 0.4, 0.4, "#6a675e", "CorrodedMetal", name="GirderLattice", collide=False)
            k += 4
    box(-L / 2 - 1, -3, h + 3.2, L / 2 + 1, 3, h + 6.0, "#c9a83a", "Metal", name="Trolley")
    for s in (-0.6, 0.6):
        beam((s, 0, h), (s, 0, h - 12), 0.15, 0.15, "#2a2a2a", "Metal", name="HoistCable", collide=False)
    box(-1.2, -1.2, h - 14, 1.2, 1.2, h - 12, "#c9a83a", "Metal", name="HookBlock", collide=False)
    beam((0, 0, h - 14), (0.8, 0, h - 15.5), 0.5, 0.5, "#3a3a3a", "Metal", name="Hook", collide=False)
    pop()

def water_tower(x, y, z, h=34, color="#6e6a62"):
    push(x, y, z)
    for a in (45, 135, 225, 315):
        r = math.radians(a)
        cyl(math.cos(r) * 6, math.sin(r) * 6, h / 2, h, 1.0, color, "CorrodedMetal", name="TowerLeg", scale="none")
    for k in range(3):
        zz = (k + 1) * h / 4
        for a in (0, 90, 180, 270):
            r1, r2 = math.radians(a + 45), math.radians(a + 135)
            beam((math.cos(r1) * 6, math.sin(r1) * 6, zz - h / 4), (math.cos(r2) * 6, math.sin(r2) * 6, zz), 0.3, 0.3, color, "Metal", name="TowerBrace", collide=False)
    cyl(0, 0, h + 6, 12, 15, "#7a6f60", "WoodPlanks", name="TowerTank", scale="none")
    for k in range(4):
        cyl(0, 0, h + 1.5 + k * 3, 0.3, 15.3, "#3a3a3a", "Metal", name="TankHoop", collide=False, scale="none")
    for k, d in enumerate((15.6, 12, 8, 4)):
        cyl(0, 0, h + 12.4 + k * 0.9, 0.9, d, "#4a4642", "Metal", name="TankRoof", collide=False, scale="none")
    pop()

def footbridge(x0, x1, y, h=16, w=6, color="#6c6a64"):
    """Pasarela peatonal sobre las vías con escaleras a ambos lados."""
    run = h * 1.7
    box(x0, y - w / 2, h - 0.8, x1, y + w / 2, h, "#7a7670", "Concrete", name="BridgeDeck")
    for s in (-1, 1):
        box(x0, y + s * w / 2 - 0.3, h, x1, y + s * w / 2 + 0.3, h + 3.6, color, "Metal", name="BridgeSide", transp=0.0)
    for xx in (x0 + 1, x1 - 1, (x0 + x1) / 2):
        for s in (-1, 1):
            box(xx - 0.7, y + s * (w / 2 - 0.7) - 0.7, 0, xx + 0.7, y + s * (w / 2 - 0.7) + 0.7, h - 0.8, color, "Metal", name="BridgePier")
    # escaleras: bajan desde los extremos en dirección X
    stairs(x0 - run, y, 0, x0, y, h - 0.05, w - 0.6, "#7a7670", "Concrete")
    stairs(x1 + run, y, 0, x1, y, h - 0.05, w - 0.6, "#7a7670", "Concrete")
    for (a, b) in ((x0 - run, x0), (x1, x1 + run)):
        for s in (-1, 1):
            beam((a, y + s * w / 2, 3.2 if a < x0 else h + 3.2), (b, y + s * w / 2, h + 3.2 if a < x0 else 3.2), 0.3, 0.3, color, "Metal", name="StairRail", collide=False)
    for k in range(int((x1 - x0) // 8) + 1):
        xx = x0 + k * 8
        fluo_tube(min(xx, x1 - 2), y, h + 3.4, 4, 0, light=(k % 2 == 0), rng=16, bright=0.6)

def platform_shed(x0, x1, y0, y1, zf=3.2, h=13, color="#6f6d68"):
    """Andén de hormigón con columnas de acero y cubierta con tubos fluorescentes (ref. 2 y 3)."""
    box(x0, y0, 0, x1, y1, zf, "#8f8b84", "Concrete", name="Platform")
    deco("PlatformEdge", x0, y0 - 0.1, zf - 0.05, x1, y0 + 1.2, zf + 0.06, "#c9b23a", "SmoothPlastic")
    deco("PlatformEdge", x0, y1 - 1.2, zf - 0.05, x1, y1 + 0.1, zf + 0.06, "#c9b23a", "SmoothPlastic")
    k = x0 + 3
    i = 0
    while k < x1 - 2:
        for yy in (y0 + 2.5, y1 - 2.5):
            box(k - 0.5, yy - 0.5, zf, k + 0.5, yy + 0.5, zf + h, color, "Metal", name="ShedColumn")
            deco("ColumnBase", k - 0.9, yy - 0.9, zf, k + 0.9, yy + 0.9, zf + 0.8, "#7a7670", "Concrete")
        beam((k, y0 + 2.5, zf + h), (k, y1 - 2.5, zf + h), 0.8, 1.6, color, "Metal", name="ShedBeam", collide=False)
        if i % 2 == 0:
            fluo_tube(k + 3, (y0 + y1) / 2, zf + h - 0.4, 6, 90, light=True, rng=22, bright=0.7)
        k += 12
        i += 1
    box(x0 - 1, y0 - 1, zf + h + 0.6, x1 + 1, y1 + 1, zf + h + 1.4, "#55534e", "CorrodedMetal", name="ShedRoof")
    deco("ShedFascia", x0 - 1, y0 - 1.2, zf + h, x1 + 1, y0 - 0.9, zf + h + 1.4, "#4a4844", "Metal")
    deco("ShedFascia", x0 - 1, y1 + 0.9, zf + h, x1 + 1, y1 + 1.2, zf + h + 1.4, "#4a4844", "Metal")
    # rampa de acceso en ambos extremos
    ramp(x0 - 10, (y0 + y1) / 2, 0, x0, (y0 + y1) / 2, zf, y1 - y0 - 1, "#8f8b84", "Concrete", scale="none")
    ramp(x1 + 10, (y0 + y1) / 2, 0, x1, (y0 + y1) / 2, zf, y1 - y0 - 1, "#8f8b84", "Concrete", scale="none")

def hills(cx, cy, rx, ry, n, rnd, color="#5d6a52", mat="Grass", hmin=18, hmax=40):
    """Colinas de fondo alrededor del mapa (fuera de los límites jugables)."""
    for i in range(n):
        a = i / n * math.tau
        x = cx + math.cos(a) * rx
        y = cy + math.sin(a) * ry
        h = rnd.uniform(hmin, hmax)
        w = rnd.uniform(40, 70)
        part("Hill", "Block", (x, y, h / 2 - 4), (w, 34, h), color, mat, rot=(rnd.uniform(-8, 8), rnd.uniform(-10, 10), math.degrees(a) + 90), scale="none", collide=False)
