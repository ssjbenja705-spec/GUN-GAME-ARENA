# map_mirador.py — MIRADOR: pueblo de montaña compacto de tres carriles (diseño original de GUN GAME).
# Cualidades tomadas como guía (no copiadas): mapa pequeño de partidas rápidas, tres carriles claros,
# un hito visible desde todo el mapa y alturas que controlan las líneas de visión.
#   Carril norte  "CALLE ALTA"  (y 44..62, z 0)     combate cercano entre fachadas, con un lavadero en medio
#   Carril central "PLAZA"      (y -22..22, z 0)    distancia media: fuente, puestos del mercado y coches
#   Carril sur    "MIRADOR"     (y -72..-44, z 10.5) terraza elevada sobre el valle: distancia larga
#   Conectores: pasajes junto a la torre, el café y el hostal (dos plantas, la alta sale al mirador),
#   la escalinata central y las escaleras de los accesos oeste/este (zonas de aparición).
# Simetría especular en X (ningún lado es mejor). 1 unidad = 1 stud; avatar ≈ 5 studs.
import math, random, sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gglib import *
from gglib import _prop
from detail import *
import sculta_skin

ZT = 10.5          # altura de la terraza del mirador (= 2.ª planta del hostal)
H = 9.5            # altura de planta
STONE, STONE2 = "#9c9282", "#7f7668"
COBBLE = "#8e8474"
ROOF = "#9a4a32"   # teja roja: color de acento del mapa
WOOD = "#5e4430"
PALETTE = [("#e7dcc6", "#f4efe4"), ("#d9b98f", "#f1e6d2"), ("#c9d1c6", "#eef0ea"), ("#e3c7a8", "#f6eee2"), ("#d4c4b0", "#efe7da")]


def building(x0, y0, x1, y1, floors, color, trim, doors=(), roof="gable", roofcol=ROOF, z0=0.0, upper_doors=(), name="House", lit=True):
    """Edificio enterable con suelo, plantas, escalera interior y ventanas.
    doors / upper_doors: [(lado 'S'|'N'|'W'|'E', centro absoluto, ancho)] (planta baja / planta alta)."""
    W, D = x1 - x0, y1 - y0
    t = 1.0
    box(x0 - 0.5, y0 - 0.5, z0, x1 + 0.5, y1 + 0.5, z0 + 1.0, "#867c6c", "Concrete", name="Foundation")
    # piel exterior de Sculta: marcador en la esquina (x0, y0, z0); medidas y huecos exactos a sculta_skin
    kind = "Skin%s%d" % (name, len(sculta_skin.SKINS))
    sk = begin_prop(kind, x0, y0, z0, 0.0, (1.0, 1.0, 1.0), color)
    end_prop()
    skin_open = {}
    def openings(side, f):
        ds = doors if f == 0 else (upper_doors if f == 1 else ())
        L = W if side in "SN" else D
        out_d = []
        for (sd, c, w) in ds:
            if sd != side:
                continue
            if side == "S": a = c - w / 2 - x0
            elif side == "N": a = x1 - c - w / 2
            elif side == "E": a = c - w / 2 - y0
            else: a = y1 - c - w / 2
            out_d.append((a, w, DOOR_H))
        wins = []
        n = max(1, int(L // 9))
        for k in range(n):
            a = (k + 0.5) * L / n - 1.6
            if a < 1.5 or a + 3.2 > L - 1.5:
                continue
            if any(not (a + 3.2 < d[0] - 1.0 or a > d[0] + d[1] + 1.0) for d in out_d):
                continue
            wins.append((a, 3.2, 3.4, 7.6))
        return wins, out_d
    for f in range(floors):
        z = z0 + 1.0 + f * H
        for side, (ax, ay, bx, by) in (("S", (x0, y0, x1, y0)), ("E", (x1, y0, x1, y1)), ("N", (x1, y1, x0, y1)), ("W", (x0, y1, x0, y0))):
            wins, ds = openings(side, f)
            skin_open[(side, f)] = (wins, ds)
            facade(ax, ay, bx, by, z, H, t, wins=wins, doors=ds, color=color, mat="Plaster", frame=trim, fmat="Wood",
                   sill=trim, plinth="#8a7f70" if f == 0 else None, cornice=trim if f == floors - 1 else None, skin=sk)
        if lit:
            ceiling_light((x0 + x1) / 2, (y0 + y1) / 2, z + H - 1.2, rng=22, bright=0.7)
    deco("FloorTiles", x0 + 0.5, y0 + 0.5, z0 + 1.0, x1 - 0.5, y1 - 0.5, z0 + 1.08, "#8c6f55", "WoodPlanks")
    # plantas superiores con hueco de escalera junto al muro norte
    run = 2.0 * math.ceil(H)
    sx0, sy0 = x0 + 1.0, y1 - 0.5 - 5.5
    for f in range(1, floors):
        z = z0 + 1.0 + f * H
        hole = (sx0 + run - 12, sy0, sx0 + run + 0.2, y1 - 0.5)
        floor_holes(x0 + 0.5, y0 + 0.5, x1 - 0.5, y1 - 0.5, z, t=0.8, holes=[hole], color="#7a6450", mat="WoodPlanks", name="UpperFloor")
        box(hole[0], sy0 - 0.3, z, hole[2], sy0, z + 3.2, WOOD, "Wood", name="StairRail")
        zb = z - H
        stairs(sx0, sy0 + 2.75, zb, sx0 + run, sy0 + 2.75, z, 5.2, "#6b5340", "WoodPlanks", steps=int(math.ceil(H)))
    top = z0 + 1.0 + floors * H
    if roof == "gable":
        _prop.append(sk)  # el tejado de cuñas queda como colisión bajo el tejado de tejas de Sculta
        gable_roof(x0, y0, x1, y1, top, min(7.0, D * 0.32), roofcol, "ClayRoofTiles", fascia=trim)
        _prop.pop()
        box(x0, y0, top - 0.6, x1, y1, top, "#6b5a48", "Wood", name="Ceiling")
    else:
        flat_roof(x0, y0, x1, y1, top - 0.8, color="#6a6560", parapet=color, pmat="Plaster")
    sculta_skin.add(kind, W, D, floors, H, skin_open, roof, rise=min(7.0, D * 0.32))


def backdrop(x0, x1, y0, y1, h, color, trim, face="S", roofcol=ROOF, rnd=None):
    """Bloque cerrado de fondo (sólido) con ventanas falsas, balcones y tejado."""
    box(x0, y0, 0, x1, y1, h, color, "Plaster", name="Backdrop")
    fy = y0 if face == "S" else y1
    sgn = -1 if face == "S" else 1
    n = max(1, int((x1 - x0) // 8))
    for k in range(n):
        cx = x0 + (k + 0.5) * (x1 - x0) / n
        for zb in range(3, int(h) - 5, 10):
            deco("FakeWin", cx - 1.6, fy + sgn * 0.05 - 0.08, zb + 1.5, cx + 1.6, fy + sgn * 0.13, zb + 6.0, "#2d3440", "Glass", refl=0.2)
            deco("WinTrim", cx - 2.0, fy + sgn * 0.25 - 0.1, zb + 1.1, cx + 2.0, fy + sgn * 0.35, zb + 1.5, trim, "Concrete")
            deco("Shutter", cx - 3.0, fy + sgn * 0.15 - 0.08, zb + 1.5, cx - 1.8, fy + sgn * 0.23, zb + 6.0, "#3f6a4a", "Wood")
            deco("Shutter", cx + 1.8, fy + sgn * 0.15 - 0.08, zb + 1.5, cx + 3.0, fy + sgn * 0.23, zb + 6.0, "#3f6a4a", "Wood")
            if rnd and zb > 5 and rnd.random() < 0.35:
                deco("Balcony", cx - 2.6, fy + sgn * 1.6, zb, cx + 2.6, fy, zb + 0.4, "#6b6b6b", "Metal")
                deco("BalconyRail", cx - 2.6, fy + sgn * 1.6 - 0.1, zb + 0.4, cx + 2.6, fy + sgn * 1.6 + 0.1, zb + 3.2, "#2e2e2e", "Metal")
                if rnd.random() < 0.5:
                    deco("Flowers", cx - 2.2, fy + sgn * 1.4 - 0.3, zb + 0.4, cx + 2.2, fy + sgn * 1.4 + 0.3, zb + 1.2, "#b8443a", "Fabric")
    deco("Plinth", x0, fy + sgn * 0.3 - 0.15, 0, x1, fy + sgn * 0.3 + 0.15, 1.6, "#7c7366", "Concrete")
    gable_roof(x0, y0, x1, y1, h, min(6.0, (y1 - y0) * 0.3), roofcol, "ClayRoofTiles", fascia=trim)


def stall(x, y, yaw, canopy):
    """Puesto del mercado: mostrador (cobertura baja 3), postes y toldo de tela."""
    push(x, y, 0, yaw)
    begin_prop("MarketStall", 0, 0, 0, 0, (1.0, 1.0, 1.0), canopy)
    box(-4, -1.4, 0, 4, 1.4, 3.0, WOOD, "WoodPlanks", name="StallCounter")
    deco("StallTop", -4.2, -1.6, 3.0, 4.2, 1.6, 3.25, "#8a6a4a", "Wood")
    for gx in (-3.8, 3.8):
        for gy in (-1.2, 2.6):
            box(gx - 0.2, gy - 0.2, 0, gx + 0.2, gy + 0.2, 8.0, "#4a3a2c", "Wood", name="StallPost")
    part("StallCanopy", "Wedge", (0, 0.7, 8.6), (9.0, 5.0, 1.4), canopy, "Fabric", rot=(0, 0, 180), collide=False, scale="none")
    for k in range(4):
        c = ("#c8462f", "#e0a63a", "#6f9a3a", "#b8443a")[k]
        ball(-3 + k * 2, -0.4, 3.7, 1.0, c, "SmoothPlastic", name="Fruit", collide=False)
    end_prop()
    crate(5.2, 0, 0, 2.6, "#8a6a3c", "WoodPlanks")
    pop()


def fountain(x, y):
    begin_prop("Fountain", x, y, 0)
    cyl(x, y, 1.25, 2.5, 16, STONE, "Concrete", axis="Z", name="FountainBasin")
    cyl(x, y, 2.45, 0.2, 14.4, "#4f7f92", "Glass", axis="Z", name="FountainWater", collide=False, transp=0.25, refl=0.3)
    cyl(x, y, 2.6, 0.3, 16.6, STONE2, "Concrete", axis="Z", name="FountainLip", collide=False)
    cyl(x, y, 4.5, 6.0, 2.4, STONE, "Concrete", axis="Z", name="FountainColumn")
    cyl(x, y, 7.6, 0.6, 6.0, STONE2, "Concrete", axis="Z", name="FountainBowl")
    ball(x, y, 8.6, 1.6, "#c9b27a", "Metal", name="FountainTop", collide=False)
    end_prop()
    lamp(x, y, 3.2, "#9fd6ff", 14, 0.5, 0.6)


def clock_tower(x, y):
    """Hito del mapa: torre del reloj de 52 studs (más de 1,5 veces las casas)."""
    box(x - 7, y - 7, 0, x + 7, y + 7, 34, "#b9ae9a", "Sandstone", name="Tower")
    for (cx, cy) in ((-7, -7), (7, -7), (7, 7), (-7, 7)):
        box(x + cx - 1.2, y + cy - 1.2, 0, x + cx + 1.2, y + cy + 1.2, 36, STONE2, "Concrete", name="TowerPilaster")
    for zc in (1.6, 12.0, 24.0):
        deco("TowerCornice", x - 7.8, y - 7.8, zc - 0.8, x + 7.8, y + 7.8, zc, "#d8cdb8", "Concrete")
    # campanario abierto (solo decorativo: no se puede subir)
    for (cx, cy) in ((-6, -6), (6, -6), (6, 6), (-6, 6)):
        box(x + cx - 1, y + cy - 1, 34, x + cx + 1, y + cy + 1, 44, "#b9ae9a", "Sandstone", name="Belfry")
    box(x - 7.5, y - 7.5, 44, x + 7.5, y + 7.5, 45.2, "#d8cdb8", "Concrete", name="BelfryTop")
    cyl(x, y, 39.5, 4.5, 4.2, "#8c6a2a", "Metal", axis="Z", name="Bell", collide=False)
    part("TowerRoof", "Wedge", (x, y - 3.9, 48.6), (16, 7.8, 6.8), ROOF, "ClayRoofTiles", rot=(0, 0, 180), scale="none")
    part("TowerRoof", "Wedge", (x, y + 3.9, 48.6), (16, 7.8, 6.8), ROOF, "ClayRoofTiles", scale="none")
    cyl(x, y, 54, 4.0, 0.4, "#2b2b2b", "Metal", axis="Z", name="Vane", collide=False)
    ball(x, y, 56.2, 0.9, "#c9b27a", "Metal", name="VaneBall", collide=False)
    # esferas del reloj en las cuatro caras
    for yaw in (0, 90, 180, 270):
        push(x, y, 0, yaw)
        cyl(0, -7.25, 29, 0.4, 7.2, "#f3eee2", "SmoothPlastic", axis="Y", name="ClockFace", collide=False)
        cyl(0, -7.5, 29, 0.2, 7.8, "#2b2b2b", "Metal", axis="Y", name="ClockRim", collide=False)
        deco("ClockHand", -0.15, -7.65, 29, 0.15, -7.55, 31.6, "#1d1d1d", "Metal")
        deco("ClockHand", 0, -7.65, 28.85, 2.0, -7.55, 29.15, "#1d1d1d", "Metal")
        deco("TowerWin", -1.2, -7.1, 16, 1.2, -6.95, 21, "#2d3440", "Glass", refl=0.2)
        pop()
    lamp(x, y - 8.2, 26.5, "#ffe2b0", 26, 1.0, 0.7)


def half(s):
    """Mitad del mapa (s = -1 oeste, s = +1 este): todo se refleja en X."""
    X = lambda v: s * v
    def B(x0, y0, x1, y1, *a, doors=(), upper_doors=(), **kw):
        flip = lambda d: [({"W": "E", "E": "W"}.get(sd, sd), X(c) if sd in "SN" else c, w) for (sd, c, w) in d]
        building(min(X(x0), X(x1)), y0, max(X(x0), X(x1)), y1, *a, doors=flip(doors), upper_doors=flip(upper_doors), **kw)
    rnd = random.Random(31 + s)
    # --- manzana entre la plaza y la calle alta: CAFÉ (dos plantas, ventanas a ambos carriles)
    B(-74, 24, -22, 42, 2, "#e3c7a8", "#f6eee2", doors=[("S", -58, 5.4), ("S", -36, 5.4), ("N", -46, 5.4), ("E", 33, 5.0)], name="Cafe")
    sign(X(-48), 23.2, 7.6, 14, 2.2, "CAFÉ DEL RELOJ" if s < 0 else "FARMACIA", "#3a2a1e", "#f3e2c0")
    for k in range(3):
        cx = X(-66 + k * 14)
        push(cx, 19.5, 0, 0)
        table(0, 0, 0, 3.6, 3.6, "#6b4a32", chairs=True)
        pop()
    part("Awning", "Wedge", (X(-48), 21.6, 8.6), (40, 4.0, 1.2), "#7a2f22" if s < 0 else "#2f5a4a", "Fabric", rot=(0, 0, 180), collide=False, scale="none")
    # pasaje entre el café y la torre (arco)
    for yy in (24, 42):
        box(X(-22), yy - 1, 10.5, X(-8), yy + 1, 13, "#b9ae9a", "Sandstone", name="Arch")
    # --- manzana entre la plaza y el mirador: HOSTAL (la 2.ª planta sale a la terraza)
    B(-74, -42, -16, -24, 2, "#d9b98f", "#f1e6d2", doors=[("N", -60, 5.4), ("N", -30, 5.4), ("W", -33, 5.0)],
      upper_doors=[("S", -45, 5.4), ("S", -24, 5.0)], name="Hostal")
    sign(X(-45), -23.2, 7.6, 14, 2.2, "HOSTAL ALBA" if s < 0 else "TALLER", "#26323a", "#e8eef0")
    # --- fondo norte (cerrado) y calle alta
    xs = [(-108, -84), (-84, -60), (-60, -36), (-36, -12)]
    for i, (a, b) in enumerate(xs):
        c, tr = PALETTE[(i + (0 if s < 0 else 2)) % len(PALETTE)]
        backdrop(min(X(a), X(b)), max(X(a), X(b)), 62, 80, 24 + (i % 2) * 5, c, tr, "S", rnd=rnd)
    for i in range(4):
        street_lamp(X(-96 + i * 24), 45.2, 0, 90, 13, light=i % 2 == 0)
    # cobertura de la calle alta: carro, cajas y barriles junto a las fachadas
    crate_stack(X(-70), 58, 0, 0, 3, 3.6, rnd=rnd)
    barrel(X(-54), 46.5, 0)
    barrel(X(-52.6), 47.2, 0, "#6a4a2a")
    vehicle(X(-30), 56.5, 0, 0, "#7a8f9a" if s < 0 else "#a3492f", "van", rnd)
    # --- mercado (carril central, rompe la visión larga de la plaza)
    for (x, y, yaw, c) in ((-46, 12, 90, "#c8462f"), (-46, -6, 90, "#e0a63a"), (-64, 3, -90, "#3f6a8a"), (-80, 14, 0, "#6f9a3a")):
        stall(X(x), y, yaw if s < 0 else -yaw, c)
    vehicle(X(-76), -14, 0, 90, "#c9c3b5" if s < 0 else "#2f4f7a", "sedan", rnd)
    for (x, y) in ((-34, 20), (-34, -20)):
        box(X(x) - 2, y - 2, 0, X(x) + 2, y + 2, 2.6, STONE2, "Concrete", name="Planter")
        leafy_tree(X(x), y, 2.6, 16, "#5b7a3c", rnd)
    for x in (-92, -56):
        street_lamp(X(x), -21, 0, -90, 13, light=True)
    bench(X(-26), 0, 0, 90 if s < 0 else -90)
    # --- terraza del mirador (carril sur, elevado)
    box(X(-108), -74, -2, X(-14), -44, ZT, "#8e8474", "Cobblestone", name="Terrace")
    for x0 in range(-104, -14, 14):
        deco("TerraceStone", X(x0), -44.2, 0.5, X(x0 + 13), -43.8, ZT - 0.5, STONE2, "Concrete")
    low_wall(X(-108), -73.5, X(-14), -73.5, ZT, h=3.2, t=1.2, color=STONE, mat="Concrete")
    box(X(-108), -75, ZT + 3.2, X(-14), -73, ZT + 30, "#ffffff", "SmoothPlastic", name="EdgeBlock", transp=1.0)
    for (x, y) in ((-90, -54), (-34, -54)):
        box(X(x) - 2.4, y - 2.4, ZT, X(x) + 2.4, y + 2.4, ZT + 3.0, STONE2, "Concrete", name="Planter")
        bush(X(x), y, ZT + 3.0, 4.4)
    # monumento del mirador: corta la línea de visión de 216 studs a lo largo de la terraza
    # (pasos libres de 12 studs a cada lado: hacia el pretil y hacia la fachada del hostal)
    mx0, mx1 = min(X(-67), X(-57)), max(X(-67), X(-57))
    box(mx0, -61, ZT, mx1, -57, ZT + 1.2, STONE2, "Concrete", name="MonumentBase")
    box(mx0 + 1, -60.5, ZT + 1.2, mx1 - 1, -57.5, ZT + 8.0, "#b9ae9a", "Sandstone", name="Monument")
    deco("MonumentCap", mx0 + 0.6, -60.9, ZT + 8.0, mx1 - 0.6, -57.1, ZT + 8.6, "#d8cdb8", "Concrete")
    # quiosco junto al pretil: escalona el paso sur del monumento (zigzag, sin pasillo recto)
    kx0, kx1 = min(X(-32), X(-25)), max(X(-32), X(-25))
    box(kx0, -72.9, ZT, kx1, -60, ZT + 7.4, "#3f6a4a", "Wood", name="Kiosk")
    deco("KioskRoof", kx0 - 0.6, -73.0, ZT + 7.4, kx1 + 0.6, -59.4, ZT + 8.0, "#2e3a32", "Metal")
    deco("KioskCounter", kx0 + 0.8, -59.9, ZT + 3.2, kx1 - 0.8, -59.3, ZT + 3.5, "#8a6a4a", "Wood")
    deco("MonumentPlaque", X(-62) - 2.2, -60.66, ZT + 3.0, X(-62) + 2.2, -60.46, ZT + 5.4, "#6f5a2c", "Metal")
    vehicle(X(-48), -50, ZT, 0, "#d9cfb8" if s < 0 else "#4a6a3a", "pickup", rnd)
    # parada de autobús (cobertura alta en la terraza)
    push(X(-76), -48, ZT, 0)
    box(-5, -0.3, 0, 5, 0.3, 7.6, "#9fb8c4", "Glass", name="ShelterGlass", transp=0.45)
    deco("ShelterRoof", -5.6, -2.6, 7.6, 5.6, 0.6, 8.2, "#3a4a52", "Metal")
    for gx in (-5, 5):
        box(gx - 0.2, -2.4, 0, gx + 0.2, -2.0, 7.6, "#3a4a52", "Metal", name="ShelterPost")
    bench(0, -1.2, 0, 180)
    pop()
    for x in (-98, -70, -42, -20):
        street_lamp(X(x), -71.5, ZT, 90, 13, light=x in (-98, -42))
    # --- acceso lateral (zona de aparición): calle transversal con escalera al mirador
    box(X(-124), -80, 0, X(-108), 84, 34, "#cfc3ad", "Plaster", name="EdgeBuilding")
    for yy in range(-70, 80, 12):
        deco("EdgeWin", X(-108.05) if s < 0 else X(-108.05), yy, 4, X(-107.9), yy + 4, 10, "#2d3440", "Glass", refl=0.2)
    stairs(X(-98), -20, 0, X(-98), -44, ZT, 14, STONE2, "Concrete", steps=11)
    for xx in (-105.5, -90.5):
        box(X(xx) - 0.5, -44, 0, X(xx) + 0.5, -20, 3.0 + ZT * 0.0, STONE, "Concrete", name="StairWall")
    box(X(-90), -44, 0, X(-74), -42, ZT, STONE, "Concrete", name="RetainWall")
    sandbags(X(-97), 30, 0, 6, 0, rows=3)
    crate_stack(X(-102), 8, 0, 0, 2, 4, rnd=rnd)
    # apariciones: suelo despejado en el acceso y al fondo de cada carril
    for (x, y, z) in ((-100, 52, 0), (-97, 18, 0), (-100, -8, 0), (-96, -62, ZT), (-84, 54, 0)):
        spawn(X(x), y, z)


def map_mirador():
    reset()
    set_scale(1.0)
    rnd = random.Random(2412)
    box(-200, -170, -44, 200, 170, -40, "#5f6a4a", "Grass", name="Valley")
    box(-130, -80, -40, 130, 100, 0, "#7a7060", "Ground", name="Ground")
    box(-108, -44, -0.05, 108, 62, 0.02, COBBLE, "Cobblestone", name="Street", collide=False)
    deco("PlazaPaving", -30, -22, 0.02, 30, 22, 0.08, "#a79b86", "Pavement")
    for k in range(-26, 27, 8):
        deco("PlazaLine", k - 0.3, -22, 0.08, k + 0.3, 22, 0.1, "#7f7464", "Concrete")
    half(-1)
    half(1)
    # --- centro: fuente y torre del reloj
    fountain(0, 0)
    clock_tower(0, 33)
    # lavadero cubierto en mitad de la calle alta (obliga a rodear: rompe la visión del carril)
    box(-7, 52, 0, 7, 62, 3.0, STONE, "Concrete", name="Washhouse")
    deco("WashWater", -6, 53, 2.6, 6, 61, 2.9, "#4f7f92", "Glass", transp=0.3)
    for gx in (-6.5, 6.5):
        box(gx - 0.5, 52, 0, gx + 0.5, 53, 11, WOOD, "Wood", name="WashPost")
    part("WashRoof", "Wedge", (0, 56, 12), (16, 10, 2.4), ROOF, "ClayRoofTiles", rot=(0, 0, 180), collide=True, scale="none")
    # escalinata central plaza → mirador, con barandillas y glorieta arriba
    stairs(0, -22, 0, 0, -44, ZT, 22, STONE2, "Concrete", steps=11)
    for xx in (-11.5, 11.5):
        box(xx - 0.5, -44, 0, xx + 0.5, -22, 1.2, STONE, "Concrete", name="StairCurb")
    box(-14, -74, -2, 14, -44, ZT, "#8e8474", "Cobblestone", name="Terrace")
    low_wall(-14, -73.5, 14, -73.5, ZT, h=3.2, t=1.2, color=STONE, mat="Concrete")
    box(-14, -75, ZT + 3.2, 14, -73, ZT + 30, "#ffffff", "SmoothPlastic", name="EdgeBlock", transp=1.0)
    # glorieta (cobertura completa en el centro del carril sur)
    cyl(0, -60, ZT + 0.4, 0.8, 16, STONE2, "Concrete", axis="Z", name="Bandstand")
    box(-5, -61, ZT, 5, -59, ZT + 7.5, "#e9e2d2", "Plaster", name="BandstandWall")
    for a in range(8):
        r = math.radians(a * 45 + 22.5)
        box(math.cos(r) * 7 - 0.4, -60 + math.sin(r) * 7 - 0.4, ZT, math.cos(r) * 7 + 0.4, -60 + math.sin(r) * 7 + 0.4, ZT + 9, "#ece6d8", "Wood", name="BandstandPost")
    cyl(0, -60, ZT + 9.4, 0.8, 17, ROOF, "ClayRoofTiles", axis="Z", name="BandstandRoof", collide=False)
    ball(0, -60, ZT + 10.4, 3, ROOF, "ClayRoofTiles", name="BandstandDome", collide=False)
    lamp(0, -60, ZT + 8, "#ffd9a6", 20, 0.8)
    # cables y banderines entre fachadas de la calle alta (detalle, sin colisión)
    for x in (-80, -40, 40, 80):
        wires((x, 45, 14), (x + 12, 61, 16), sag=1.2, n=2)
    # valle y montañas al fondo (solo vista)
    # cordillera de fondo: crestas de dos cuñas (silueta escalonada; solo vista, sin colisión)
    for i in range(22):
        ang = math.radians(-170 + i * 16.2)
        r = rnd.uniform(230, 290)
        x, y = math.cos(ang) * r * 1.15, -20 + math.sin(ang) * r
        h, w, d = rnd.uniform(55, 115), rnd.uniform(90, 150), rnd.uniform(60, 90)
        yaw = math.degrees(ang) + 90
        col = ("#5d6650", "#66705a", "#59614f")[i % 3]
        push(x, y, -40, yaw)
        part("Mountain", "Wedge", (0, -d / 4, h / 2), (w, d / 2, h), col, "Rock", rot=(0, 0, 180), collide=False, scale="none")
        part("Mountain", "Wedge", (0, d / 4, h / 2), (w, d / 2, h), col, "Rock", collide=False, scale="none")
        if h > 95:
            part("Snow", "Wedge", (0, -d / 16, h - h * 0.12), (w * 0.3, d / 8, h * 0.24), "#e8ecef", "Snow", rot=(0, 0, 180), collide=False, scale="none")
            part("Snow", "Wedge", (0, d / 16, h - h * 0.12), (w * 0.3, d / 8, h * 0.24), "#e8ecef", "Snow", collide=False, scale="none")
        pop()
    for i in range(40):
        a = rnd.uniform(math.pi * 1.05, math.pi * 1.95)
        r = rnd.uniform(110, 170)
        pine(math.cos(a) * r * 1.2, -80 + math.sin(a) * r * 0.6, -40, rnd.uniform(24, 36), rnd)
    for i in range(16):
        pine(rnd.uniform(-130, 130), rnd.uniform(86, 110), 0, rnd.uniform(26, 36), rnd)
    spawn(0, 48, 0)
    spawn(0, -10, 0)
    bounds(-112, -78, -12, 112, 90, 90)
    return {"Mirador": {"KillY": -12}}


if __name__ == "__main__":
    import sys, os, json, bpy
    out = sys.argv[sys.argv.index("--") + 1]
    os.makedirs(out, exist_ok=True)
    a = map_mirador()
    tmp = os.path.join(out, "Mirador.json")
    n = export_json(tmp, {"Mirador": ["Geometry", "Spawns", "Bounds", "Lights", "Water", "Focus"]}, a)
    print(f"[GG] Mirador: {n} piezas")
    sp = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "sculta", "mirador_skins.sp")
    print(f"[GG] Mirador: {sculta_skin.write(sp, 'Pieles de Mirador')} pieles de Sculta en {sp}")
    for i, (tgt, dist, hgt) in enumerate((((0, -5, 5), 230, 170), ((0, -40, 10), 120, 40), ((-60, 50, 4), 90, 22))):
        render_preview(os.path.join(out, f"preview_Mirador_{i}.png"), tgt, dist, hgt)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(out, "map_Mirador.blend"))
