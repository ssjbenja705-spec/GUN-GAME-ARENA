# build_maps.py — genera en Blender los 3 mapas originales de GUN GAME y el escenario del menú.
# Uso: blender -b --factory-startup --python build_maps.py -- <carpeta_salida>
# Salida: maps.json (para tools/build_assets.luau), GunGameMaps.blend y vistas previas PNG.
import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
from gglib import *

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
def map_marea():
    reset()
    set_scale(MAP_SCALE)
    WHITE, NAVY, TEAK, GLASS = "#f4f4f0", "#1d2a44", "#c47a43", "#9fd6ff"
    box(-500, -500, -40, 500, 500, 0, "#123a5c", "SmoothPlastic", name="Sea", folder="Water", collide=False, transp=0.08, refl=0.35)
    # casco
    for sy in (-1, 1):
        y = sy * 18
        box(-80, y - 0.8, -6, 60, y + 0.8, 4, NAVY, "SmoothPlastic", name="Hull")
        box(-80, y - 0.8, 4, 60, y + 0.8, 12, WHITE, "SmoothPlastic", name="Hull")
        # proa en V
        part("Bow", "Block", (76, sy * 9, 3), (36.5, 1.6, 18), WHITE, "SmoothPlastic", rot=(0, 0, -sy * 29.5))
        part("BowLow", "Block", (76, sy * 9, -3.5), (36.5, 1.7, 5), NAVY, "SmoothPlastic", rot=(0, 0, -sy * 29.5))
    box(-81.6, -18.8, -6, -80, 18.8, 12, WHITE, "SmoothPlastic", name="Stern")
    box(-82, -18, -6, -80.5, 18, 2, NAVY, "SmoothPlastic", name="Stern")
    # cubierta inferior (sala de máquinas, almacén, comedor) — suelo en z=1
    box(-80, -17.2, 0, 60, 17.2, 1, "#5d5f63", "DiamondPlate", name="LowerDeck")
    for (x0, x1, w) in ((60, 70, 15), (70, 80, 10), (80, 88, 5)):
        box(x0, -w, 0, x1, w, 1, "#5d5f63", "DiamondPlate", name="LowerDeck")
    # tabiques del pasillo central (y = ±4) con puertas
    for sy in (-1, 1):
        wall(-78, sy * 4, 58, sy * 4, 1, 9, t=0.8, openings=[(8, 5, 0, 7), (30, 5, 0, 7), (60, 5, 0, 7), (95, 5, 0, 7), (120, 5, 0, 7)],
             color="#8c939c", mat="Metal", name="LowerWall")
    wall(-10, 4, -10, 17.2, 1, 9, t=0.8, openings=[(5, 5, 0, 7)], color="#8c939c", mat="Metal", name="LowerWall")
    wall(22, -4, 22, -17.2, 1, 9, t=0.8, openings=[(5, 5, 0, 7)], color="#8c939c", mat="Metal", name="LowerWall")
    # sala de máquinas
    for i, x in enumerate((-6, 4, 14)):
        box(x, 7, 1, x + 6, 14, 6, "#b33a2b" if i == 1 else "#6f7880", "Metal", name="Engine")
        cyl(x + 3, 10.5, 7.5, 3, 2, "#c7c7c7", "Metal", axis="X", name="Pipe")
    box(-8, 6, 9.2, 30, 7, 9.8, "#a9a9a9", "Metal", name="Pipe")
    for x in range(-74, 56, 12):
        lamp(x, 0, 9.3, "#cfe3ff", 18, 0.8, 0.5)
    for (x, y) in ((-60, -10), (-52, -12), (-46, -8), (-60, 10), (-48, 12), (30, -12), (40, -8)):
        crate(x, y, 1, 3.5)
    box(28, -15, 1, 44, -11, 4, "#7b5a3c", "Wood", name="MessTable")
    # cubierta principal z=11 con huecos: piscina y dos escaleras
    holes = [(-28, -7, -8, 7), (-36, 10, -18, 15.5), (34, -15.5, 52, -10)]
    floor_holes(-80, -17.2, 60, 17.2, 11, t=1, holes=holes, color=TEAK, mat="WoodPlanks", name="MainDeck")
    for (x0, x1, w) in ((60, 70, 15), (70, 80, 10), (80, 88, 5)):
        box(x0, -w, 10, x1, w, 11, TEAK, "WoodPlanks", name="MainDeck")
    stairs(-18, 12.75, 1, -36, 12.75, 11, 5.0, "#8c939c", "Metal")
    stairs(52, -12.75, 1, 34, -12.75, 11, 5.0, "#8c939c", "Metal")
    # piscina
    box(-28, -7, 7.5, -8, 7, 8.5, "#2a9fd6", "CeramicTiles", name="PoolFloor")
    for (a, b, c, d) in ((-28.6, -7.6, -8, -7), (-28.6, 7, -8, 7.6), (-28.6, -7.6, -28, 7.6), (-8, -7.6, -7.4, 7.6)):
        box(a, b, 7.5, c, d, 11, "#e8f4fb", "CeramicTiles", name="PoolWall")
    box(-28, -7, 8.5, -8, 7, 10.4, "#3fc3ff", "Glass", name="PoolWater", collide=False, transp=0.55)
    for x in (-24, -18, -12):
        box(x - 1, -11, 11, x + 1, -9, 11.8, "#ffffff", "Fabric", name="Lounger")
        box(x - 1, 9, 11, x + 1, 11, 11.8, "#ffffff", "Fabric", name="Lounger")
    # barandillas laterales
    for sy in (-1, 1):
        railing(-80, sy * 17.4, 60, sy * 17.4, 11)
    # botes salvavidas (cobertura)
    for x in (-50, 40):
        for sy in (-1, 1):
            box(x, sy * 15, 11, x + 9, sy * 15 + sy * 2.4, 14.2, "#ff7a1a", "SmoothPlastic", name="Lifeboat")
    # proa: cabrestantes y cajas
    cyl(70, -5, 12.5, 3, 3, "#555", "Metal", axis="Y", name="Winch")
    cyl(70, 5, 12.5, 3, 3, "#555", "Metal", axis="Y", name="Winch")
    crate(64, 0, 11, 4)
    crate(76, -3, 11, 3)
    box(84, -0.4, 11, 92, 0.4, 13, "#d8d8d8", "Metal", name="BowRail")
    # popa: helipuerto
    cyl(-70, 0, 11.15, 0.3, 18, "#2d2f33", "Concrete", axis="Z", name="Helipad")
    box(-73, -3.5, 11.3, -72, 3.5, 11.35, "#ffd21a", "Neon", name="HMark", collide=False)
    box(-68, -3.5, 11.3, -67, 3.5, 11.35, "#ffd21a", "Neon", name="HMark", collide=False)
    box(-73, -0.5, 11.3, -67, 0.5, 11.35, "#ffd21a", "Neon", name="HMark", collide=False)
    # camarotes de popa (habitaciones) x[-60,-40], techo-solárium accesible por rampa
    wall(-60, -14, -40, -14, 11, 9, openings=[(8, 5, 0, 7.5)], color=WHITE, name="CabinWall")
    wall(-60, 14, -40, 14, 11, 9, openings=[(8, 5, 0, 7.5)], color=WHITE, name="CabinWall")
    wall(-60, -14, -60, 14, 11, 9, openings=[(4, 4, 3, 7), (12, 5, 0, 7.5), (21, 4, 3, 7)], color=WHITE, name="CabinWall")
    wall(-40, -14, -40, 14, 11, 9, openings=[(3, 4, 3, 7), (12, 5, 0, 7.5), (22, 4, 3, 7)], color=WHITE, name="CabinWall")
    wall(-60, -4, -40, -4, 11, 9, t=0.6, openings=[(3, 4, 0, 7.5), (13, 4, 0, 7.5)], color="#e8dccb", name="CabinWall")
    wall(-60, 4, -40, 4, 11, 9, t=0.6, openings=[(3, 4, 0, 7.5), (13, 4, 0, 7.5)], color="#e8dccb", name="CabinWall")
    for (x, y) in ((-56, -10), (-46, 10), (-56, 10)):
        box(x - 2.5, y - 2, 11, x + 2.5, y + 2, 12.6, "#2f4e7a", "Fabric", name="Bed")
    floor_holes(-61, -15, -39, 15, 21, t=1, color=TEAK, mat="WoodPlanks", name="SunDeck")
    stairs(-78, -15.5, 11, -61, -15.5, 21, 3.4, "#d8d8d8", "Metal")
    railing(-61, 15, -39, 15, 21)
    railing(-39, -15, -39, 15, 21)
    lamp(-50, 0, 18.6, "#fff0d0", 20, 0.9, 0.6)
    # salón acristalado x[0,32]
    for (x0, y0, x1, y1, ops) in ((0, -12, 32, -12, [(13.5, 5, 0, 8)]), (0, 12, 32, 12, [(13.5, 5, 0, 8)]),
                                  (0, -12, 0, 12, [(3, 5, 0, 8), (16, 5, 0, 8)]), (32, -12, 32, 12, [(9.5, 5, 0, 8)])):
        wall(x0, y0, x1, y1, 11, 10, t=0.6, openings=ops, color=GLASS, mat="Glass", name="SalonGlass", transp=0.55)
    for (x, y) in ((0, -12), (0, 12), (32, -12), (32, 12), (16, -12), (16, 12)):
        box(x - 0.6, y - 0.6, 11, x + 0.6, y + 0.6, 21, WHITE, "SmoothPlastic", name="Column")
    box(6, -3, 11, 9, 3, 14.6, "#3a2a1f", "Wood", name="Bar")
    for (x, y) in ((14, -7), (22, -7), (14, 7), (22, 7)):
        box(x - 3, y - 1.5, 11, x + 3, y + 1.5, 13, "#efe6d8", "Fabric", name="Sofa")
    box(25, -2, 11, 29, 2, 13.4, "#111111", "SmoothPlastic", name="Piano")
    lamp(16, 0, 19.6, "#fff2d2", 26, 1.1, 1.2)
    # techo del salón = cubierta superior z=22, con huecos para las escaleras exteriores
    floor_holes(-2, -17.2, 34, 17.2, 22, t=1, holes=[(14, -17.2, 34, -12.6), (-2, 12.6, 18, 17.2)], color=TEAK, mat="WoodPlanks", name="UpperDeck")
    stairs(36, -14.9, 11, 15, -14.9, 22, 4.2, "#d8d8d8", "Metal")
    stairs(-4, 14.9, 11, 17, 14.9, 22, 4.2, "#d8d8d8", "Metal")
    railing(-2, -17.2, 14, -17.2, 22)
    railing(18, 17.2, 34, 17.2, 22)
    railing(-2, -12.6, -2, 12.6, 22)
    # puente de mando
    wall(18, -9, 34, -9, 22, 8, openings=[(5, 5, 0, 7)], color=WHITE, name="Bridge")
    wall(18, 9, 34, 9, 22, 8, openings=[(5, 5, 0, 7)], color=WHITE, name="Bridge")
    wall(18, -9, 18, 9, 22, 8, openings=[(6.5, 5, 0, 7)], color=WHITE, name="Bridge")
    wall(34, -9, 34, 9, 22, 8, openings=[(2, 14, 3, 6.5)], color=WHITE, name="Bridge")
    box(17.5, -9.5, 30, 34.5, 9.5, 31, WHITE, "SmoothPlastic", name="BridgeRoof")
    box(30, -6, 22, 33, 6, 25, "#2b2f36", "Metal", name="Console")
    cyl(26, 0, 34, 6, 0.5, "#d8d8d8", "Metal", axis="Z", name="Mast")
    lamp(26, 0, 37.5, "#ff3b3b", 10, 1, 0.5)
    for x in (2, 10):
        box(x - 1, -10, 22, x + 1, -8, 22.8, "#ffffff", "Fabric", name="Lounger")
    lamp(26, 0, 29.2, "#d8f0ff", 18, 0.8, 0.5)
    # luces de cubierta
    for x in range(-76, 60, 16):
        for sy in (-1, 1):
            lamp(x, sy * 16.8, 12.2, "#fff0c8", 14, 0.6, 0.4)
    # --- detalle de lujo (diseño propio): franjas azules, toldo, jacuzzi, escotillas, bolardos ---
    BLUE = "#2f5fb3"
    for sy in (-1, 1):
        y = sy * 18
        box(-80, y - 0.85, 8.6, 60, y + 0.85, 9.4, BLUE, "SmoothPlastic", name="HullStripe", collide=False)
        box(-80, y - 0.86, 5.2, 60, y + 0.86, 5.6, BLUE, "SmoothPlastic", name="HullStripe", collide=False)
    for (x0, y0, x1, y1) in ((-2.2, -17.4, 34.2, -17.0), (-2.2, 17.0, 34.2, 17.4), (-2.2, -17.4, -1.8, 17.4)):
        box(x0, y0, 20.4, x1, y1, 21.0, BLUE, "SmoothPlastic", name="SalonStripe", collide=False)
    box(17.3, -9.6, 29.2, 34.7, 9.6, 29.8, BLUE, "SmoothPlastic", name="BridgeStripe", collide=False)
    # toldo blanco curvo sobre la popa (sombra para la zona del helipuerto)
    for i, (x0, x1, z) in enumerate(((-80, -74, 17.2), (-74, -68, 17.8), (-68, -62, 18.1))):
        box(x0, -14, z, x1, 14, z + 0.4, WHITE, "SmoothPlastic", name="Canopy")
    for sy in (-1, 1):
        box(-80, sy * 13.6 - 0.4, 11, -79.2, sy * 13.6 + 0.4, 17.2, WHITE, "Metal", name="CanopyPost")
        box(-62.8, sy * 13.6 - 0.4, 11, -62, sy * 13.6 + 0.4, 18.1, WHITE, "Metal", name="CanopyPost")
    # jacuzzi redondo en la proa
    cyl(78, 3, 11.9, 1.8, 7, WHITE, "SmoothPlastic", axis="Z", name="JacuzziRim")
    cyl(78, 3, 12.5, 0.4, 6, "#46c6e8", "Glass", axis="Z", name="JacuzziWater", collide=False, transp=0.35)
    # escotillas de cubierta y bolardos (detalle náutico)
    for (x, y) in ((-46, 6), (-6, -12), (24, 14), (52, 4), (70, -6)):
        box(x - 1.6, y - 1.1, 11, x + 1.6, y + 1.1, 11.12, "#9aa3ab", "DiamondPlate", name="Hatch", collide=False)
    for x in (-74, -40, 0, 30, 56):
        for sy in (-1, 1):
            cyl(x, sy * 16.4, 11.6, 1.2, 1.1, "#d9dde2", "Metal", axis="Z", name="Bollard")
    # macetas blancas redondas con arbustos
    for (x, y) in ((-34, -14), (-2, 14.5), (36, -14.5), (58, 12)):
        cyl(x, y, 12, 2, 2.6, WHITE, "SmoothPlastic", axis="Z", name="Planter")
        ball(x, y, 13.6, 2.4, "#4f7a33", "LeafyGrass", collide=False)
    # mástil con radar sobre el puente
    box(25.4, -0.4, 31, 26.6, 0.4, 33, WHITE, "Metal", name="RadarBase")
    box(23, -0.2, 33.2, 29, 0.2, 33.5, "#2b2f36", "Metal", name="Radar")

    # apariciones
    for (x, y, z) in ((-74, -10, 11), (-74, 10, 11), (-66, 0, 11.3), (-50, -9, 11), (-50, 9, 11), (-32, -12, 11), (-4, 12, 11),
                      (-4, -14, 11), (7, -8, 11), (20, 0, 11), (44, 6, 11), (66, -8, 11), (66, 8, 11), (-66, 0, 1),
                      (-30, 0, 1), (8, 0, 1), (40, 0, 1), (-50, 8, 21), (6, 4, 22), (-22, 14, 1), (50, -12, 1)):
        spawn(x, y, z)
    bounds(-100, -38, -6, 100, 38, 60)
    return {"MareaNegra": {"KillY": -3}}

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
for fn, render_target in ((map_marea, ((0, 0, 10), 170 * MAP_SCALE, 110 * MAP_SCALE)), (map_prueba, ((0, 0, 5), 150 * MAP_SCALE, 120 * MAP_SCALE)), (map_frontera, ((0, -6, 5), 210 * MAP_SCALE, 150 * MAP_SCALE)), (lobby_stage, None)):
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
    print(f"[GG] {name}: {n} piezas")
with open(os.path.join(OUT, "maps.json"), "w", encoding="utf-8") as f:
    json.dump(all_out, f)
print("[GG] maps.json escrito")
