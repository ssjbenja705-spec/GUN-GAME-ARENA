# maps_v2.py — mapas detallados de GUN GAME (versión 2), generados en Blender con Python.
#   FRONTERA  (inspiración: pueblo industrial/urbano de distintas alturas, con estación de carga)
#   PRUEBA 59 (inspiración: barrio de pruebas ficticio con dos casas enfrentadas)
# Diseños originales: ninguna geometría, textura ni distribución procede de otros juegos.
# Escala real: 1 unidad = 1 stud (personaje ≈ 5 studs, puertas 7,6, plantas de 11–12).
import math, random
from gglib import *
from detail import *

# ==================================================================================== CASAS
def corner_posts(W, D, z0, h, t, color, mat):
    for (x, y) in ((0, 0), (W, 0), (W, D), (0, D)):
        box(x - t / 2, y - t / 2, z0, x + t / 2, y + t / 2, z0 + h, color, mat, name="Corner")

def house2(x, y, yaw, W=30, D=24, color="#d9d2c2", mat="WoodPlanks", trim="#f2efe8", roof="#4a4440",
           roofmat="RoofShingles", floors=2, H=11.0, back_door=True, side_door=False, porch=True,
           style="family", rnd=None, lights=True, chimney_at=None):
    """Casa de 1–2 plantas con interiores amueblados, escalera, porche y tejado a dos aguas.
    Coordenadas locales: x 0..W, y 0..D; la fachada principal mira a -Y (y = 0)."""
    rnd = rnd or random.Random(int(x * 3 + y * 5 + W))
    shut = random.Random(int(x * 7 + y * 11)).choice(["#2f4a3a", "#2c3a52", "#5a2e2a", "#3a3a3a", "#4a5a3a"])
    push(x, y, 0, yaw)
    t = 1.0
    # cimentación y suelos
    box(-0.6, -0.6, 0, W + 0.6, D + 0.6, 1.0, "#8d877c", "Concrete", name="Foundation")
    deco("FloorBoards", 0.5, 0.5, 1.0, W - 0.5, D - 0.5, 1.08, "#9a7a58", "WoodPlanks")
    run = H * 1.55
    hole = (1.0, D - 6.4, 2.0 + run, D - 0.6)
    for f in range(floors):
        z = 1.0 + f * H
        dw = W / 2 - DOOR_W / 2
        front_w = [(W * 0.12, 5.0, 3.2, 8.0), (W * 0.7, 5.0, 3.2, 8.0)] if f == 0 else [(W * 0.12, 5.0, 3.2, 8.0), (dw - 0.2, 5.0, 3.2, 8.0), (W * 0.72, 5.0, 3.2, 8.0)]
        front_d = [(dw, DOOR_W, DOOR_H)] if f == 0 else []
        facade(0, 0, W, 0, z, H, t, wins=front_w, doors=front_d, color=color, mat=mat, frame=trim, sill=trim, plinth="#7d776c" if f == 0 else None,
               shutters=shut, planters=shut if f == 0 else None, band=trim if f < floors - 1 else None)
        side_w = [(D * 0.25, 4.6, 3.2, 8.0), (D * 0.62, 4.6, 3.2, 8.0)]
        right_d = [(D * 0.45, DOOR_W, DOOR_H)] if (side_door and f == 0) else []
        right_w = [w for w in side_w if not right_d or abs(w[0] - right_d[0][0]) > 6]
        facade(W, 0, W, D, z, H, t, wins=right_w, doors=right_d, color=color, mat=mat, frame=trim, sill=trim)
        back_w = [(W * 0.18, 4.6, 3.2, 8.0), (W * 0.62, 4.6, 3.2, 8.0)]
        back_d = [(W * 0.42, DOOR_W, DOOR_H)] if (back_door and f == 0) else []
        facade(W, D, 0, D, z, H, t, wins=back_w, doors=back_d, color=color, mat=mat, frame=trim, sill=trim, shutters=shut)
        facade(0, D, 0, 0, z, H, t, wins=[(D * 0.5, 4.6, 3.2, 8.0)] if f == 0 else side_w, color=color, mat=mat, frame=trim, sill=trim)
        corner_posts(W, D, z, H, t + 0.3, trim, "Wood")
        # tabique interior con paso (divide salón y cocina / dormitorios)
        part_x = W * 0.55
        wall(part_x, 0.5, part_x, D - 7, z, H - 0.2, t=0.6, openings=[(D * 0.35, 5, 0, 8)], color="#e6e0d4", mat="Plaster", name="Partition")
        if f == 0:
            open_door(dw, 0, z, 0, DOOR_W, DOOR_H, "#7a5236", ang=-70)
            wall_lantern(dw - 1.2, -t / 2, z + DOOR_H - 1.6, 0)
            wall_lantern(dw + DOOR_W + 1.2, -t / 2, z + DOOR_H - 1.6, 0)
            utility_meter(W + t / 2, D * 0.82, z, 90)
            sofa(W * 0.28, D * 0.45, z, 7, 180, rnd.choice(["#6d5f50", "#5f6d72", "#7a5a48"]))
            tv_set(W * 0.28, D * 0.2 + 0.3, z, 0)
            rug(W * 0.12, D * 0.25, W * 0.45, D * 0.62, z + 0.08, rnd.choice(["#7a3b2e", "#3e5a6e", "#6e5a3a"]))
            kitchen(W * 0.8, D - 2.2, z, min(10, W * 0.35), 180)
            table(W * 0.8, D * 0.42, z, 5, 3, "#6b4a32", 0)
        else:
            bed(W * 0.75, D * 0.62, z, 0)
            bed(W * 0.25, D * 0.35, z, 90, "#e0d8c8", "#6a4a34")
            shelf(W * 0.92, D * 0.25, z, 5, 6.5, 90, "#6b5a48", rnd=rnd)
        if lights:
            ceiling_light(W * 0.3, D * 0.45, z + H - 0.2, "#ffe7c2", 20, 0.8)
            if f == 0:
                ceiling_light(W * 0.78, D * 0.45, z + H - 0.2, "#ffe7c2", 18, 0.7)
        # forjado / escalera
        top = z + H
        if f < floors - 1:
            floor_holes(0.5, 0.5, W - 0.5, D - 0.5, top + 0.08, t=0.9, holes=[hole], color="#9a7a58", mat="WoodPlanks", name="Slab")
            stairs(2.0 + run, D - 3.5, z, 2.0, D - 3.5, top + 0.08, 4.4, "#7a5a40", "WoodPlanks")
            box(2.0 + run, D - 6.6, top, 2.5 + run, D - 0.6, top + 3.4, trim, "Wood", name="StairRail", collide=True)
            deco("Baluster", 1.0, D - 6.6, top, 2.0 + run, D - 6.4, top + 3.2, trim, "Wood", transp=0.0)
        # techo plano interior del último piso (debajo del tejado)
        if f == floors - 1:
            box(0.5, 0.5, top - 0.1, W - 0.5, D - 0.5, top + 0.6, "#e9e4da", "Plaster", name="Ceiling")
    top = 1.0 + floors * H
    gable_roof(0, 0, W, D, top + 0.6, D * 0.32, roof, roofmat, over=1.4, fascia=trim)
    if chimney_at:
        chimney(chimney_at[0], chimney_at[1], top + D * 0.25, 7, "#7a4a3a")
    # porche delantero con columnas y tejadillo
    if porch:
        pw = min(W * 0.6, 18)
        px0 = W / 2 - pw / 2
        box(px0, -7, 0, px0 + pw, 0, 1.0, "#a29a8c", "Concrete", name="Porch")
        for k in range(3):
            deco("PorchStep", W / 2 - 3, -7 - (k + 1) * 0.9, 0, W / 2 + 3, -7 - k * 0.9, 1.0 - k * 0.33, "#a29a8c", "Concrete")
        for xx in (px0 + 0.6, px0 + pw - 0.6):
            box(xx - 0.4, -6.6, 1.0, xx + 0.4, -5.8, 10.4, trim, "Wood", name="PorchColumn")
        part("PorchRoof", "Wedge", (W / 2, -3.8, 10.9), (pw + 1.6, 8.0, 1.2), roof, roofmat, rot=(0, 0, 180), scale="none")
        deco("PorchBeam", px0, -6.9, 10.0, px0 + pw, -5.5, 10.5, trim, "Wood")
        for xx in (px0 + 0.6, px0 + pw - 0.6):
            pass
        deco("PorchRail", px0, -6.4, 3.2, W / 2 - 3.2, -6.0, 3.6, trim, "Wood")
        deco("PorchRail", W / 2 + 3.2, -6.4, 3.2, px0 + pw, -6.0, 3.6, trim, "Wood")
        if lights:
            lamp(W / 2 + DOOR_W / 2 + 1.2, -0.8, 8.6, "#ffcf8a", 14, 0.7, 0.4)
    pop()

# ==================================================================================== FRONTERA
def warehouse(x0, y0, x1, y1, rnd):
    """Almacén de ladrillo de dos alturas: muelle de carga, estanterías y entreplanta."""
    W, D = x1 - x0, y1 - y0
    H = 22
    push(x0, y0, 0, 0)
    box(0, 0, 0, W, D, 0.4, "#6e6a64", "Concrete", name="WarehouseFloor")
    wins_hi = [(k, 6, 13, 19) for k in range(6, int(W) - 8, 12)]
    doors_f = [(12, 12, 13.0), (W - 24, 12, 13.0)]
    facade(0, 0, W, 0, 0.4, H, 1.4, wins=[w for w in wins_hi], doors=doors_f, color="#8a4b38", mat="Brick",
           frame="#3d3a36", fmat="Metal", sill="#9a948a", plinth="#5d5852", cornice="#9a948a", mullion=True)
    facade(W, 0, W, D, 0.4, H, 1.4, wins=[(k, 6, 13, 19) for k in range(6, int(D) - 8, 12)], doors=[(D / 2 - 3, 6, DOOR_H + 0.5)],
           color="#8a4b38", mat="Brick", frame="#3d3a36", fmat="Metal", sill="#9a948a", cornice="#9a948a")
    facade(W, D, 0, D, 0.4, H, 1.4, wins=[(k, 6, 4, 9) for k in range(8, int(W) - 8, 14)] + [(k + 2, 6, 13, 19) for k in range(8, int(W) - 8, 14)],
           color="#8a4b38", mat="Brick", frame="#3d3a36", fmat="Metal", sill="#9a948a", cornice="#9a948a", bars=True)
    facade(0, D, 0, 0, 0.4, H, 1.4, wins=[(k, 6, 13, 19) for k in range(6, int(D) - 8, 12)], doors=[(D / 2 - 3, 6, DOOR_H + 0.5)],
           color="#8a4b38", mat="Brick", frame="#3d3a36", fmat="Metal", sill="#9a948a", cornice="#9a948a")
    corner_posts(W, D, 0.4, H + 0.6, 2.0, "#7a4232", "Brick")
    # pilastras de ladrillo en la fachada del muelle
    for k in range(0, int(W) + 1, 12):
        deco("Pilaster", k - 0.8, -1.4, 0.4, k + 0.8, -0.7, H, "#7a4232", "Brick")
    # persianas enrollables a media altura (sin colisión) sobre los portones
    for (a, w, ht) in doors_f:
        deco("ShutterBox", a - 0.3, -1.6, ht, a + w + 0.3, -0.6, ht + 1.4, "#5a5650", "Metal")
        deco("Shutter", a, -0.9, ht - 2.6, a + w, -0.7, ht, "#8c8a84", "CorrodedMetal")
    # muelle de carga exterior con escaleras
    box(4, -8, 0, W - 4, 0, 4.2, "#8a857c", "Concrete", name="LoadingDock")
    deco("DockEdge", 4, -8.2, 3.9, W - 4, -7.8, 4.3, "#c9b23a", "SmoothPlastic")
    for k in range(3):
        deco("Bumper", 10 + k * 22, -8.6, 1.4, 12 + k * 22, -8.0, 3.6, "#1b1b1b", "Rubber")
    stairs(-2, -4, 0, 4, -4, 4.2, 4, "#7a7670", "Concrete")
    stairs(W + 2, -4, 0, W - 4, -4, 4.2, 4, "#7a7670", "Concrete")
    # interior: estanterías en pasillos y entreplanta con escalera de acero
    for k in range(3):
        for j in range(2):
            shelf(18 + k * 14, D * 0.45 + j * 12, 0.4, 9, 9, 90, "#4d5a66", rnd=rnd)
    mez = 11.0
    box(W - 22, 1.4, mez - 0.6, W - 1.4, D - 1.4, mez, "#5d6670", "DiamondPlate", name="Mezzanine")
    for (xx, yy) in ((W - 22, 8), (W - 22, D - 8), (W - 22, D / 2)):
        box(xx - 0.5, yy - 0.5, 0.4, xx + 0.5, yy + 0.5, mez - 0.6, "#4a4f55", "Metal", name="MezColumn")
    deco("MezRail", W - 22.3, 1.4, mez, W - 21.9, D - 9, mez + 3.4, "#c9a83a", "Metal")
    box(W - 22.3, 1.4, mez, W - 21.9, D - 9, mez + 3.4, "#c9a83a", "Metal", name="MezRailSolid", transp=1.0)
    stairs(W - 30, D - 5, 0.4, W - 22, D - 5, mez, 4.6, "#5d6670", "DiamondPlate")
    for k in range(3):
        crate_stack(W - 16 + (k % 2) * 5, 8 + k * 8, mez, 0, 2, 3.5, rnd=rnd)
    for k in range(4):
        pallet(8 + k * 7, D - 6, 0.4, rnd.uniform(-10, 10))
    barrel(6, 8, 0.4)
    barrel(8.5, 6.5, 0.4, "#7a3a2a")
    barrel(6, 5, 0.4, "#3a4a6a", tipped=True)
    # cubierta: dientes de sierra con lucernarios
    box(-1, -1, H + 0.4, W + 1, D + 1, H + 1.4, "#4a4642", "CorrodedMetal", name="WarehouseRoof")
    for k in range(4):
        part("Sawtooth", "Wedge", (W / 2, 6 + k * (D - 6) / 4, H + 3.4), (W, (D - 6) / 4, 4.0), "#55504a", "CorrodedMetal", scale="none")
        deco("Skylight", 1, 6 + k * (D - 6) / 4 - (D - 6) / 8 - 0.1, H + 1.4, W - 1, 6 + k * (D - 6) / 4 - (D - 6) / 8 + 0.1, H + 5.3, "#a8c0c8", "Glass", transp=0.45)
    for k in range(4):
        fluo_tube(W * (0.2 + 0.2 * k), D * 0.5, H - 1.2, 8, 90, light=(k % 2 == 0), rng=30, bright=0.8)
    sign(W / 2, -1.6, H - 2.5, 24, 3, "ALMACÉN 3 · CARGAS DEL NORTE", "#2a2622", "#e8dcc0")
    pipe_run((W + 1.6, 4, 2), (W + 1.6, 4, H + 3))
    pipe_run((W + 1.6, 4, H + 3), (W + 1.6, D - 4, H + 3))
    ac_unit(W - 8, D - 6, H + 1.4)
    ac_unit(W - 14, D - 6, H + 1.4)
    pop()

def station(x0, y0, x1, y1, rnd):
    """Estación de ladrillo de una planta con sala de espera y taquilla."""
    W, D = x1 - x0, y1 - y0
    H = 12
    push(x0, y0, 0)
    box(-0.5, -0.5, 0, W + 0.5, D + 0.5, 0.8, "#8a857c", "Concrete", name="StationFloor")
    deco("Tiles", 0.5, 0.5, 0.8, W - 0.5, D - 0.5, 0.86, "#b7aa94", "CeramicTiles")
    facade(0, 0, W, 0, 0.8, H, 1.2, wins=[(4, 6, 3.4, 9), (W - 10, 6, 3.4, 9)], doors=[(W / 2 - 3, 6, 8.4)], color="#9a5440", mat="Brick",
           frame="#2f3a36", fmat="Metal", sill="#c9c2b5", plinth="#5d5852", cornice="#c9c2b5")
    facade(W, 0, W, D, 0.8, H, 1.2, wins=[(D / 2 - 2.5, 5, 3.4, 9)], color="#9a5440", mat="Brick", frame="#2f3a36", fmat="Metal", cornice="#c9c2b5")
    facade(W, D, 0, D, 0.8, H, 1.2, wins=[(4, 6, 3.4, 9), (W - 10, 6, 3.4, 9)], doors=[(W / 2 - 3, 6, 8.4)], color="#9a5440", mat="Brick",
           frame="#2f3a36", fmat="Metal", cornice="#c9c2b5")
    facade(0, D, 0, 0, 0.8, H, 1.2, wins=[(D / 2 - 2.5, 5, 3.4, 9)], color="#9a5440", mat="Brick", frame="#2f3a36", fmat="Metal", cornice="#c9c2b5")
    corner_posts(W, D, 0.8, H, 1.8, "#7f4433", "Brick")
    flat_roof(-0.6, -0.6, W + 0.6, D + 0.6, H + 0.8, "#4a4a48", "#8a4b38", "Brick", 1.4)
    counter(W * 0.75, D * 0.5, 0.8, 8, 90, "#6b4a32", "#3a3a3a")
    deco("TicketGlass", W * 0.75 - 1.5, D * 0.5 - 4, 4.0, W * 0.75 - 1.3, D * 0.5 + 4, 8.6, "#a8c0c8", "Glass", transp=0.5)
    for k in range(3):
        bench(W * 0.18 + k * 6, D * 0.65, 0.8, 180)
    ceiling_light(W * 0.3, D / 2, H + 0.6, "#fff1d6", 24, 0.8)
    sign(W / 2, -0.8, H - 1.6, 16, 2.4, "ESTACIÓN FRONTERA", "#1f2a26", "#e8dcc0")
    # reloj de andén
    cyl(W / 2, D + 1.4, H - 2, 0.6, 2.6, "#f2efe6", "SmoothPlastic", axis="Y", name="Clock", collide=False, scale="none")
    pop()

def shop_row_unit(x0, y0, W, D, floors, color, mat, trim, name_txt, sign_c, rnd, roof="flat", awning=None):
    """Edificio de calle con escaparate en planta baja (fachada principal hacia +Y: mira a la calle norte)."""
    H = 11.5
    push(x0 + W, y0 + D, 0, 180)  # girado: la fachada local -Y queda hacia el norte (+Y mundial)
    box(-0.5, -0.5, 0, W + 0.5, D + 0.5, 0.8, "#85807a", "Concrete", name="ShopFloor")
    deco("ShopTiles", 0.5, 0.5, 0.8, W - 0.5, D - 0.5, 0.86, rnd.choice(["#9a8a74", "#7a6e62", "#a89a86"]), "CeramicTiles")
    for f in range(floors):
        z = 0.8 + f * H
        if f == 0:
            facade(0, 0, W, 0, z, H, 1.0, wins=[(2.0, W / 2 - 5.5, 2.2, 8.6)], doors=[(W / 2 - 1.5, DOOR_W, DOOR_H)], color=color, mat=mat,
                   frame=trim, fmat="Wood", sill=trim, plinth="#6d6862", mullion=False)
            deco("ShopGlass", 2.0, -0.05, 2.2, W / 2 - 3.5, 0.05, 8.6, "#9fb3bc", "Glass", transp=0.65, refl=0.1)
            if floors > 1:
                deco("Band", -0.2, -0.8, z + H - 0.35, W + 0.2, -0.5, z + H + 0.15, trim, "Concrete")
            wall_lantern(W / 2 - 1.5 + DOOR_W + 1.0, -0.5, z + DOOR_H - 1.4, 0)
        else:
            facade(0, 0, W, 0, z, H, 1.0, wins=[(W * 0.15, 4.6, 3.2, 8.4), (W * 0.62, 4.6, 3.2, 8.4)], color=color, mat=mat, frame=trim, sill=trim,
                   shutters=rnd.choice(["#2f4a3a", "#2c3a52", "#5a2e2a"]))
        facade(W, 0, W, D, z, H, 1.0, wins=[(D * 0.4, 4.4, 3.2, 8.4)], color=color, mat=mat, frame=trim, sill=trim)
        facade(W, D, 0, D, z, H, 1.0, wins=[(W * 0.6, 4.4, 3.2, 8.4)], doors=[(W * 0.2, DOOR_W, DOOR_H)] if f == 0 else [], color=color, mat=mat, frame=trim, sill=trim, bars=True)
        facade(0, D, 0, 0, z, H, 1.0, wins=[(D * 0.4, 4.4, 3.2, 8.4)], color=color, mat=mat, frame=trim, sill=trim)
        corner_posts(W, D, z, H, 1.4, trim, "Concrete")
        if f < floors - 1:
            run = H * 1.55
            floor_holes(0.5, 0.5, W - 0.5, D - 0.5, z + H + 0.1, t=0.9, holes=[(W - 2 - run, D - 6.2, W - 1, D - 0.6)], color="#8a6e52", mat="WoodPlanks", name="Slab")
            stairs(W - 2 - run, D - 3.4, z, W - 2, D - 3.4, z + H + 0.1, 4.2, "#6b5038", "WoodPlanks")
        ceiling_light(W / 2, D / 2, z + H - 0.2, "#ffe6c0", 20, 0.7)
    if floors == 1 or True:
        shelf(3, D * 0.6, 0.8, 6, 7, 90, "#5d5348", rnd=rnd)
        counter(W * 0.65, D * 0.55, 0.8, 7, 0)
    topz = 0.8 + floors * H
    if roof == "flat":
        flat_roof(-0.5, -0.5, W + 0.5, D + 0.5, topz, "#474542", trim, "Concrete", 1.8)
    else:
        box(-0.5, -0.5, topz, W + 0.5, D + 0.5, topz + 0.6, "#e9e4da", "Plaster", name="Ceiling")
        gable_roof(0, 0, W, D, topz + 0.6, D * 0.28, roof, "ClayRoofTiles", over=1.2, fascia=trim)
    sign(W / 2, -1.0, 10.3, min(W - 2, 16), 2.2, name_txt, sign_c, "#f2ead6")
    if awning:
        part("Awning", "Wedge", (W / 2, -2.4, 9.0), (W - 2, 4.4, 1.3), awning, "Fabric", rot=(0, 0, 180), scale="none", collide=False)
    pop()

def gas_station(x0, y0, rnd):
    push(x0, y0, 0)
    box(0, 0, 0, 60, 34, 0.35, "#8a8884", "Concrete", name="GasLot")
    for (x, y) in ((8, 8), (34, 8), (8, 24), (34, 24)):
        box(x - 0.7, y - 0.7, 0.35, x + 0.7, y + 0.7, 13, "#d8d8d8", "Metal", name="CanopyPost")
    box(2, 2, 13, 40, 30, 14.6, "#b93a2a", "Metal", name="Canopy")
    deco("CanopyUnder", 2, 2, 12.7, 40, 30, 13.0, "#ecebe6", "SmoothPlastic")
    deco("CanopyStripe", 1.9, 1.9, 13.5, 40.1, 30.1, 14.0, "#f2f2f2", "SmoothPlastic")
    for k in range(3):
        fluo_tube(21, 7 + k * 9, 12.6, 14, 0, light=(k == 1), rng=26, bright=0.9)
    for yy in (12, 20):
        box(10, yy - 1.4, 0.35, 32, yy + 1.4, 1.1, "#7a7670", "Concrete", name="PumpIsland")
        for xx in (15, 27):
            box(xx - 1.3, yy - 0.9, 1.1, xx + 1.3, yy + 0.9, 6.4, "#e8e6e0", "Metal", name="Pump")
            deco("PumpScreen", xx - 0.9, yy - 0.95, 4.6, xx + 0.9, yy - 0.9, 5.8, "#20303a", "Glass")
            deco("PumpTop", xx - 1.4, yy - 1.0, 6.4, xx + 1.4, yy + 1.0, 7.0, "#b93a2a", "Metal")
    # tienda
    push(44, 6, 0)
    W, D = 16, 22
    box(0, 0, 0.35, W, D, 0.8, "#8a857c", "Concrete", name="StoreFloor")
    facade(0, 0, W, 0, 0.8, 11, 1.0, wins=[(1.5, 6, 2.4, 8.4)], doors=[(9, DOOR_W, DOOR_H)], color="#e4ded0", mat="Plaster", frame="#b93a2a", fmat="Metal", glass=False, mullion=False)
    facade(W, 0, W, D, 0.8, 11, 1.0, wins=[(8, 5, 3.4, 8.4)], color="#e4ded0", mat="Plaster", frame="#b93a2a", fmat="Metal")
    facade(W, D, 0, D, 0.8, 11, 1.0, doors=[(4, DOOR_W, DOOR_H)], color="#e4ded0", mat="Plaster", frame="#b93a2a", fmat="Metal")
    facade(0, D, 0, 0, 0.8, 11, 1.0, wins=[(8, 5, 3.4, 8.4)], color="#e4ded0", mat="Plaster", frame="#b93a2a", fmat="Metal")
    corner_posts(W, D, 0.8, 11, 1.3, "#b93a2a", "Metal")
    flat_roof(-0.5, -0.5, W + 0.5, D + 0.5, 11.8, "#474542", "#b93a2a", "Metal", 1.2)
    shelf(4, 12, 0.8, 6, 6, 0, "#6a6a6a", rnd=rnd)
    shelf(11, 16, 0.8, 6, 6, 0, "#6a6a6a", rnd=rnd)
    counter(12, 5, 0.8, 5, 90, "#d8d0c0")
    ceiling_light(W / 2, D / 2, 11.6, "#f4fbff", 20, 0.8)
    pop()
    sign(21, 30.4, 13.8, 22, 1.4, "GASOLINERA FRONTERA", "#b93a2a", "#ffffff", yaw=180, glow=True)
    box(54, 31, 0.35, 55, 32, 22, "#cfcfcf", "Metal", name="PriceSignPole")
    sign(54.5, 32.4, 20, 6, 5, "92 · 1,19", "#1b1b1b", "#ffcf4a", yaw=180, glow=True)
    pop()

def workshop(x0, y0, rnd):
    """Taller con portón abierto, foso, coche dentro y escalera exterior a la azotea."""
    W, D, H = 40, 28, 14
    push(x0, y0, 0)
    box(0, 0, 0, W, D, 0.5, "#6a6762", "Concrete", name="ShopFloor")
    facade(0, D, W, D, 0.5, H, 1.2, wins=[(28, 6, 4, 10)], doors=[(4, 14, 11.5)], color="#a7a296", mat="Concrete", frame="#3a3a3a", fmat="Metal", sill="#8a857c", cornice="#7a766e")
    facade(W, D, W, 0, 0.5, H, 1.2, wins=[(6, 6, 4, 10), (18, 6, 4, 10)], color="#a7a296", mat="Concrete", frame="#3a3a3a", fmat="Metal", cornice="#7a766e")
    facade(W, 0, 0, 0, 0.5, H, 1.2, wins=[(10, 6, 4, 10)], doors=[(28, DOOR_W, DOOR_H)], color="#a7a296", mat="Concrete", frame="#3a3a3a", fmat="Metal", cornice="#7a766e", bars=True)
    facade(0, 0, 0, D, 0.5, H, 1.2, wins=[(10, 6, 4, 10)], color="#a7a296", mat="Concrete", frame="#3a3a3a", fmat="Metal", cornice="#7a766e")
    corner_posts(W, D, 0.5, H, 1.6, "#8a857c", "Concrete")
    flat_roof(-0.6, -0.6, W + 0.6, D + 0.6, H + 0.5, "#4a4846", "#8a857c", "Concrete", 1.8, skip=(2,))
    vehicle(12, 12, 0.5, 90, "#3a4a5a", "sedan")
    deco("Pit", 20, 4, 0.5, 30, 20, 0.56, "#2a2a2a", "DiamondPlate")
    for k in range(3):
        shelf(36, 6 + k * 7, 0.5, 6, 8, 90, "#4a4a4a", rnd=rnd)
    box(24, 22, 0.5, 34, 25, 3.6, "#6d2a22", "Metal", name="Workbench")
    barrel(3, 3, 0.5, "#7a2a2a")
    barrel(5.6, 3, 0.5, "#2a4a7a")
    for k in range(2):
        fluo_tube(W * 0.33 + k * 14, D / 2, H - 0.6, 8, 90, light=True, rng=24, bright=0.8)
    # escalera exterior metálica a la azotea (lado oeste)
    stairs(-3, 4, 0, -3, D - 3, H + 1.3, 4, "#4d5560", "DiamondPlate")
    box(-5.2, 4, 0, -4.8, D - 3, H + 4.4, "#c9a83a", "Metal", name="StairGuard", transp=0.0, collide=False)
    deco("Lettering", W / 2 - 9, D + 0.62, H - 3, W / 2 + 9, D + 0.7, H - 0.8, "#c9a83a", "SmoothPlastic")
    pop()
    sign(x0 + W / 2, y0 + D + 0.9, H - 1.9, 16, 2.0, "TALLER MECÁNICO", "#1f1f1f", "#e8c64a", yaw=180)

def container_yard(x0, y0, rnd):
    cols = ["#2f5f7a", "#8a3a2a", "#3d6b3d", "#b08a2a", "#5a5a6a", "#7a2f4a"]
    layout = [(0, 0, 0, 0), (0, 10, 0, 0), (24, 4, 0, 90), (34, 4, 0, 90), (34, 4, 1, 90),
              (10, 30, 0, 0), (10, 40, 0, 0), (40, 38, 0, 0), (40, 38, 1, 0), (-4, 52, 0, 90)]
    for i, (dx, dy, lvl, yaw) in enumerate(layout):
        container(x0 + dx, y0 + dy, lvl * 8.6, yaw, 20, cols[i % len(cols)])
    # escalera de acceso a la fila superior (altura táctica)
    stairs(x0 - 2, y0 - 9, 0, x0 + 14, y0 - 9, 8.6, 4.2, "#5d6670", "DiamondPlate")
    box(x0 + 8, y0 - 11.2, 8.6, x0 + 12, y0 - 4, 9.0, "#5d6670", "DiamondPlate", name="ContainerLanding")

def map_frontera2():
    reset()
    set_scale(1.0)
    rnd = random.Random(1907)
    # terreno: tierra compactada, hierba en bordes y grava en el patio ferroviario
    box(-230, -190, -4, 230, 190, 0, "#6f6a5c", "Ground", name="Ground")
    box(-160, -120, -0.05, 160, 120, 0.02, "#7a7466", "Ground", name="Ground", collide=False)
    box(-170, -34, 0, 170, 30, 0.05, "#6a665e", "Pebble", name="Gravel", collide=False)
    # --- patio ferroviario (vías a lo largo de X)
    for ty in (-22, -8, 18):
        track(-165, 165, ty)
    tank_car(-110, -22, color="#1d2022")
    tank_car(-70, -22, color="#2a2420")
    box_car(20, -22, color="#6a4232")
    tank_car(95, -22, color="#202a2a")
    box_car(-30, -8, color="#5a3a2c", door_open=True)
    flat_car(60, -8, load="pipes")
    tank_car(130, -8, color="#1d2022")
    tank_car(-100, 18, color="#262220")
    box_car(80, 18, color="#6a4a3a")
    flat_car(120, 18, load="container")
    # andén cubierto entre vías (ref. de andén con columnas y fluorescentes)
    platform_shed(-60, 30, -2.6, 12.6)
    for k in range(4):
        bench(-50 + k * 22, 5, 3.2, 0)
        barrel(-44 + k * 22, 9, 3.2, "#4c4c44")
    crate_stack(-20, 2, 3.2, 0, 3, 3.6, rnd=rnd)
    crate_stack(12, 7, 3.2, 90, 2, 3.6, rnd=rnd)
    pallet(-2, 3, 3.2, 15)
    # pasarela peatonal sobre las vías (cruza en Y)
    push(-100, 0, 0, 90)
    footbridge(-36, 36, 0, h=18, w=6)
    pop()
    # pórtico grúa remachado sobre las vías
    gantry(50, -2, 0, span=66, h=34, L=10)
    # postes de catenaria/telegráficos y cables a lo largo de la vía
    prev = None
    for xx in range(-160, 170, 40):
        power_pole(xx, -32, 0, 24)
        if prev:
            for k in (-3, 1, 3):
                wires((prev + k, -32, 23), (xx + k, -32, 23), 1.6, 4)
        prev = xx
    # --- zona norte
    warehouse(-80, 42, -16, 96, rnd)
    house2(2, 46, 0, 30, 24, "#e3e0d6", "WoodPlanks", "#f4f2ec", "#4c4a46", "RoofShingles", 2, back_door=True, side_door=True, porch=True, rnd=rnd, chimney_at=(24, 12))
    sign(17, 45.2, 13.2, 12, 1.8, "OFICINA DE CARGAS", "#2a3a44", "#f2ead6")
    water_tower(60, 78, 0, 34)
    container_yard(86, 40, rnd)
    for (xx, yy) in ((40, 40), (46, 44), (44, 100), (-40, 28), (-8, 100), (128, 96)):
        crate_stack(xx, yy, 0, rnd.uniform(0, 90), rnd.choice((2, 3)), 4, rnd=rnd)
    vehicle(-6, 34, 0, 0, "#6a6e5a", "pickup")
    vehicle(70, 46, 0, 90, "#8a2a22", "truck")
    dumpster(-12, 62, 0, 90)
    for k in range(3):
        sandbags(30 + k * 7, 36, 0, 6, 0, 3)
    # límite norte: muro de ladrillo con valla
    for (a, b) in ((-160, 60), (70, 160)):
        low_wall(a, 112, b, 112, 0, 8, 1.2, "#7a4a3a", "Brick")
    chain_fence(60, 112, 70, 112, 0, 10)
    chain_fence(-160, -118, -160, 112, 0, 10)
    chain_fence(160, -118, 160, 112, 0, 10)
    # --- zona sur: calle del pueblo (a lo largo de X en y = -62)
    box(-175, -74, 0, 175, -50, 0.12, "#3b3b3c", "Asphalt", name="Street")
    for xx in range(-170, 170, 12):
        deco("LaneMark", xx, -62.25, 0.12, xx + 6, -61.75, 0.16, "#d8c86a", "SmoothPlastic")
    for (y0, y1) in ((-50, -44), (-80, -74)):
        box(-175, y0, 0, 175, y1, 0.7, "#9a968e", "Pavement", name="Sidewalk")
        deco("Curb", -175, (y0 if y0 > -60 else y1) - 0.25, 0, 175, (y0 if y0 > -60 else y1) + 0.25, 0.8, "#b8b4aa", "Concrete")
    # lado norte de la calle: estación y muro bajo hacia las vías
    station(-40, -46, 0, -32, rnd)
    for (a, b) in ((-160, -106), (-94, -46), (6, 40), (80, 160)):
        low_wall(a, -34, b, -34, 0, 4, 1.0, "#8a5a46", "Brick")
    chain_fence(40, -34, 80, -34, 0, 9)
    # lado sur: fila de edificios (fachadas hacia el norte)
    shop_row_unit(-152, -112, 34, 30, 2, "#9a5a48", "Brick", "#d9d2c2", "HOTEL LA RAYA", "#3a2a24", rnd, roof="flat")
    shop_row_unit(-114, -108, 26, 26, 1, "#c7b9a2", "Plaster", "#6a4a34", "FERRETERÍA", "#6a2a22", rnd, roof="flat", awning="#7a2e24")
    shop_row_unit(-80, -110, 28, 28, 2, "#d6c6a8", "Plaster", "#5a4a3a", "CAFÉ CENTRAL", "#2a3a2a", rnd, roof="#6a3a2a", awning="#2e5a3e")
    shop_row_unit(-46, -106, 24, 24, 1, "#8f9a8c", "Concrete", "#3a3a3a", "CORREOS", "#1f3a5a", rnd, roof="flat")
    gas_station(-10, -112, rnd)
    workshop(70, -112, rnd)
    shop_row_unit(122, -108, 28, 26, 2, "#a8603e", "Brick", "#e0d8c8", "PENSIÓN", "#3a2a24", rnd, roof="flat")
    # mobiliario urbano
    for xx in range(-150, 160, 36):
        street_lamp(xx, -46.5, 0.7, -90, 16, light=(xx // 36) % 2 == 0)
        street_lamp(xx + 18, -77.5, 0.7, 90, 16, light=False)
    for xx in (-130, -60, 10, 100):
        hydrant(xx, -48, 0.7)
    for xx in (-96, -34, 116):
        mailbox(xx, -77, 0.7, 0)
        bench(xx + 6, -78.4, 0.7, 180)
    vehicle(-120, -56, 0.12, 0, "#2e4a6a", "sedan")
    vehicle(-80, -68, 0.12, 180, "#8a8478", "van")
    vehicle(-30, -56, 0.12, 0, "#6a2a22", "sedan")
    vehicle(40, -68, 0.12, 180, "#4a5a3a", "pickup")
    vehicle(110, -56, 0.12, 0, "#d8d2c4", "sedan")
    vehicle(144, -68, 0.12, 180, "#2a2a2a", "truck")
    for (xx, yy) in ((-64, -66), (-60, -60), (2, -52), (64, -60)):
        cone(xx, yy, 0.12)
    sandbags(-8, -66, 0.12, 8, 0, 3)
    sandbags(86, -58, 0.12, 8, 10, 3)
    dumpster(-88, -84, 0.7, 0, "#2f4a5f")
    for (xx, yy) in ((-150, -86), (60, -86), (150, -88)):
        crate_stack(xx, yy, 0.7, rnd.uniform(0, 90), 2, 3.6, rnd=rnd)
    # límite sur (callejón trasero cerrado)
    low_wall(-160, -118, 160, -118, 0, 10, 1.2, "#8a7a6a", "Brick")
    # --- fondo: pinos y colinas (fuera de los límites jugables)
    for i in range(70):
        a = rnd.uniform(0, math.tau)
        r = rnd.uniform(1.0, 1.25)
        px, py = math.cos(a) * 185 * r, math.sin(a) * 140 * r
        pine(px, py, 0, rnd.uniform(26, 40), rnd)
    for (xx, yy) in ((-150, 100), (-130, 104), (148, 100), (150, 70), (-150, -100), (155, -60)):
        pine(xx, yy, 0, rnd.uniform(24, 32), rnd)
    hills(0, 0, 250, 205, 26, rnd, "#56604c", "Grass", 30, 60)
    # apariciones (suelo despejado; repartidas por zonas y alturas)
    for (x, y, z) in ((-140, 70, 0), (-124, 30, 0), (-60, 30, 0), (-40, 74, 0.4), (-26, 58, 0.4), (10, 30, 0), (22, 84, 0),
                      (50, 60, 0), (142, 60, 0), (120, 104, 0), (-146, -40, 0), (-24, -42, 0.8), (60, -42, 0), (140, -42, 0),
                      (-150, -62, 0.12), (-56, -62, 0.12), (30, -56, 0.12), (100, -66, 0.12), (-130, -96, 0.8), (30, -96, 0.35),
                      (98, -104, 0.5), (-40, 6, 3.2), (-10, -16, 0), (0, 100, 0)):
        spawn(x, y, z)
    cover_from_json("Frontera")
    bounds(-158, -116, -10, 158, 110, 90)
    return {"Frontera": {"KillY": -10}}

# ==================================================================================== PRUEBA 59
def mannequin(x, y, z, yaw=0, color="#d8c8a8", pose=0):
    """Maniquí de pruebas (figura articulada sin rasgos, sin violencia)."""
    push(x, y, z, yaw)
    box(-0.5, -0.4, 0, -0.1, 0.4, 2.6, color, "SmoothPlastic", name="MannequinLeg", collide=False)
    box(0.1, -0.4, 0, 0.5, 0.4, 2.6, color, "SmoothPlastic", name="MannequinLeg", collide=False)
    box(-0.8, -0.45, 2.6, 0.8, 0.45, 5.0, color, "SmoothPlastic", name="MannequinTorso", collide=False)
    part("MannequinArm", "Block", (-1.1, 0, 3.8), (0.4, 0.4, 2.4), color, "SmoothPlastic", rot=(0, 15 + pose * 40, 0), collide=False, scale="none")
    part("MannequinArm", "Block", (1.1, 0, 3.8), (0.4, 0.4, 2.4), color, "SmoothPlastic", rot=(0, -15, 0), collide=False, scale="none")
    ball(0, 0, 5.6, 1.1, color, "SmoothPlastic", name="MannequinHead", collide=False)
    pop()

def yard(x0, y0, x1, y1, z=0, color="#5d7a3e"):
    box(x0, y0, z - 0.2, x1, y1, z + 0.1, color, "Grass", name="Lawn")

def map_prueba2():
    reset()
    set_scale(1.0)
    rnd = random.Random(5959)
    # valle árido de pruebas
    box(-240, -200, -4, 240, 200, 0, "#b79c78", "Sand", name="Ground")
    box(-130, -95, -0.02, 130, 95, 0.02, "#a8916e", "Ground", name="Ground", collide=False)
    # calle central en U (cul-de-sac) a lo largo de Y con rotonda
    box(-12, -110, 0, 12, 60, 0.12, "#3e3d3c", "Asphalt", name="Street")
    cyl(0, 60, 0.06, 0.12, 46, "#3e3d3c", "Asphalt", axis="Z", name="CulDeSac", scale="none")
    cyl(0, 60, 0.3, 0.6, 14, "#8a8278", "Concrete", axis="Z", name="Island", scale="none")
    cyl(0, 60, 0.66, 0.15, 12.5, "#5d7a3e", "Grass", axis="Z", name="IslandGrass", collide=False, scale="none")
    leafy_tree(0, 60, 0.6, 20, "#6a7a3a", rnd)
    for yy in range(-104, 40, 12):
        deco("LaneMark", -0.25, yy, 0.12, 0.25, yy + 6, 0.16, "#e8e0b0", "SmoothPlastic")
    for sx in (-1, 1):
        box(sx * 12, -110, 0, sx * 18, 40, 0.6, "#a8a296", "Concrete", name="Sidewalk")
        deco("Curb", sx * 12 - 0.25, -110, 0, sx * 12 + 0.25, 40, 0.7, "#c4beb2", "Concrete")
    # casas enfrentadas (2 a cada lado: una grande de 2 plantas y otra de 1) — fachadas hacia la calle
    # lado oeste: fachada mirando a +X (yaw -90 → la cara local -Y queda hacia +X)
    house2(-26, -8, 90, 34, 26, "#d8c9a8", "WoodPlanks", "#f4f0e6", "#4a3f3a", "RoofShingles", 2, rnd=rnd, chimney_at=(28, 8))
    house2(-26, 58, 90, 28, 24, "#a8c0b4", "WoodPlanks", "#f4f0e6", "#5a4a40", "RoofShingles", 1, side_door=True, rnd=rnd)
    # lado este: fachada mirando a -X (yaw 90 en coordenadas giradas → cara -Y hacia -X)
    house2(26, 26, -90, 34, 26, "#e2c4a2", "WoodPlanks", "#fbf6ee", "#3f4a52", "RoofShingles", 2, rnd=rnd, chimney_at=(6, 18))
    house2(26, -40, -90, 28, 24, "#c9b6d0", "WoodPlanks", "#f4f0e6", "#4a4a4a", "RoofShingles", 1, side_door=True, rnd=rnd)
    # jardines delanteros, vallas de tablillas, buzones y caminos
    for sx in (-1, 1):
        yard(sx * 18, -92, sx * 26, 92, 0, "#6a8040")
        for (yy, gap) in ((-92, None), (92, None)):
            pass
    for (x0, y0, x1, y1) in ((-18.5, -60, -18.5, -12), (-18.5, 34, -18.5, 54), (18.5, -10, 18.5, 2), (18.5, 56, 18.5, 80)):
        picket_fence(x0, y0, x1, y1, 0.6)
    for (x, y, yaw) in ((-16, -26, 90), (-16, 44, 90), (16, 12, -90), (16, -52, -90)):
        mailbox(x, y, 0.6, yaw)
    # patios traseros con vallas, setos, barbacoa, columpio y piscina hinchable
    for sx in (-1, 1):
        bx = sx * 62
        yard(sx * 52, -95, sx * 95, 95, 0, "#5d7a3e")
        picket_fence(sx * 95, -95, sx * 95, 95, 0, 4.2)
        picket_fence(sx * 52, -95, sx * 95, -95, 0, 4.2, gap=(14, 6))
        picket_fence(sx * 52, 95, sx * 95, 95, 0, 4.2, gap=(20, 6))
        hedge(sx * 66 - 3, -20, sx * 66 + 3, -6, 0, 4.2)
        hedge(sx * 80 - 3, 30, sx * 80 + 3, 48, 0, 4.2)
        barrel(sx * 72, -60, 0, "#6a6a6a")
        cyl(sx * 74, 70, 0.8, 1.6, 12, "#3a8ac0", "Plastic", axis="Z", name="KiddiePool", scale="none")
        cyl(sx * 74, 70, 1.62, 0.1, 11, "#6ab8d8", "Glass", axis="Z", name="PoolWater", collide=False, transp=0.35, scale="none")
        push(sx * 84, -40, 0)
        for s in (-1, 1):
            beam((s * 5, -2, 0), (s * 4, 0, 10), 0.4, 0.4, "#c9c2b0", "Metal", name="SwingFrame")
            beam((s * 5, 2, 0), (s * 4, 0, 10), 0.4, 0.4, "#c9c2b0", "Metal", name="SwingFrame")
        beam((-4, 0, 10), (4, 0, 10), 0.5, 0.5, "#c9c2b0", "Metal", name="SwingBar")
        for s in (-1.5, 1.5):
            beam((s, 0, 10), (s, 0, 2.2), 0.1, 0.1, "#3a3a3a", "Metal", name="SwingRope", collide=False)
            deco("SwingSeat", s - 0.8, -0.4, 2.0, s + 0.8, 0.4, 2.3, "#a83a2a", "Plastic")
        pop()
        bench(sx * 60, 20, 0, 90 if sx < 0 else -90)
        table(sx * 70, 16, 0, 5, 3, "#c9c2b0", 0)
    # garajes abiertos (unen jardín delantero y trasero)
    for (gx, gy, sx) in ((-26, -34, -1), (26, 52, 1)):
        box(gx + sx * 0 - (16 if sx < 0 else 0), gy - 14, 0, gx + (0 if sx < 0 else 16), gy, 0.5, "#8a857c", "Concrete", name="GarageFloor")
        x0g, x1g = (gx - 16, gx) if sx < 0 else (gx, gx + 16)
        box(x0g - 0.5, gy - 14.5, 10.5, x1g + 0.5, gy + 0.5, 11.3, "#4a4440", "RoofShingles", name="GarageRoof")
        for (px, py) in ((x0g + 0.5, gy - 13.5), (x1g - 0.5, gy - 13.5)):
            box(px - 0.4, py - 0.4, 0.5, px + 0.4, py + 0.4, 10.5, "#f4f0e6", "Wood", name="GaragePost")
        wall(x0g, gy, x1g, gy, 0.5, 10, t=1.0, color="#d8c9a8", mat="WoodPlanks", name="GarageWall")
        vehicle((x0g + x1g) / 2, gy - 7, 0.5, 0, "#2a5a7a" if sx < 0 else "#7a2a2a", "sedan")
        shelf(x0g + 2 if sx > 0 else x1g - 2, gy - 3, 0.5, 4, 6, 0, "#6a6a6a", rnd=rnd)
    # centro de la calle: autobús averiado, furgoneta de mudanzas, pickup y camión (coberturas)
    vehicle(0, -6, 0.12, 82, "#d8a22a", "bus")
    vehicle(-4, -64, 0.12, 100, "#e8e4d8", "truck")
    vehicle(5, 34, 0.12, -70, "#5a6a3a", "pickup")
    vehicle(-6, 82, 0.12, 20, "#6a8aa0", "van")
    for (x, y) in ((-6, 18), (6, -30), (-2, -86), (4, 4)):
        cone(x, y, 0.12)
    sandbags(-8, -36, 0.12, 6, 90, 3)
    sandbags(8, 52, 0.12, 6, 90, 3)
    # maniquíes de prueba (decorado de barrio de ensayo)
    for (x, y, yaw, pose) in ((-20, -18, 90, 0), (-14, -2, 70, 1), (20, 30, -90, 1), (15, 16, -110, 0), (-40, 40, 180, 0),
                              (40, -20, 0, 1), (-70, 0, 45, 0), (72, 10, -45, 1), (2, 62, 0, 0), (-4, -40, 180, 1)):
        mannequin(x, y, 0.6 if abs(x) > 12 else 0.12, yaw, rnd.choice(["#d8c8a8", "#c8b898", "#e0d0b4"]), pose)
    # farolas y postes
    for yy in (-90, -50, -10, 30):
        street_lamp(-15, yy, 0.6, 0, 15, light=(yy in (-50, 30)))
        street_lamp(15, yy + 20, 0.6, 180, 15, light=(yy in (-90, -10)))
    prev = None
    for yy in range(-100, 101, 40):
        power_pole(-100, yy, 0, 22)
        if prev is not None:
            wires((-100 - 3, prev, 21), (-100 - 3, yy, 21), 1.5, 4)
            wires((-100 + 3, prev, 21), (-100 + 3, yy, 21), 1.5, 4)
        prev = yy
    # torre de observación y búnker de mando al final de la calle (sur), con altura
    push(0, -100, 0)
    box(-10, -8, 0, 10, 8, 0.5, "#8a857c", "Concrete", name="BunkerPad")
    facade(-8, -6, 8, -6, 0.5, 9, 1.6, wins=[(3, 10, 5.2, 7.6)], color="#9a958a", mat="Concrete", frame="#3a3a3a", fmat="Metal", mullion=False)
    facade(8, -6, 8, 6, 0.5, 9, 1.6, color="#9a958a", mat="Concrete", frame="#3a3a3a", fmat="Metal")
    facade(8, 6, -8, 6, 0.5, 9, 1.6, wins=[(3, 10, 5.2, 7.6)], doors=[(11, DOOR_W, DOOR_H)], color="#9a958a", mat="Concrete", frame="#3a3a3a", fmat="Metal", mullion=False)
    facade(-8, 6, -8, -6, 0.5, 9, 1.6, color="#9a958a", mat="Concrete", frame="#3a3a3a", fmat="Metal")
    box(-9, -7, 9.5, 9, 7, 11, "#8a857c", "Concrete", name="BunkerRoof")
    table(0, 0, 0.5, 6, 3, "#5a5a5a", 0)
    ceiling_light(0, 0, 9.3, "#f4fbff", 16, 0.7)
    pop()
    sign(0, -93.6, 7.2, 10, 1.6, "PUESTO DE OBSERVACIÓN 59", "#2a2a2a", "#e8c64a", yaw=180)
    # vallado perimetral y cartel de entrada
    chain_fence(-98, 98, 98, 98, 0, 10)
    chain_fence(-98, -112, -24, -112, 0, 10)
    chain_fence(24, -112, 98, -112, 0, 10)
    chain_fence(-98, -112, -98, 98, 0, 10)
    chain_fence(98, -112, 98, 98, 0, 10)
    push(-16, 92, 0)
    for s in (-5, 5):
        box(s - 0.3, -0.3, 0, s + 0.3, 0.3, 12, "#cfcfcf", "Metal", name="SignPost")
    sign(0, -0.2, 12, 14, 4, "BARRIO DE PRUEBAS 59", "#2a4a5a", "#f2ead6", yaw=180)
    pop()
    # fondo: montañas de arenisca, torres de tendido y árboles secos (fuera de juego)
    hills(0, 0, 260, 225, 30, rnd, "#a8754e", "Sandstone", 40, 80)
    for i in range(30):
        a = rnd.uniform(0, math.tau)
        px, py = math.cos(a) * rnd.uniform(130, 170), math.sin(a) * rnd.uniform(125, 160)
        if rnd.random() < 0.5:
            leafy_tree(px, py, 0, rnd.uniform(14, 20), "#7a7a42", rnd)
        else:
            bush(px, py, 0, rnd.uniform(4, 7), "#7a7a4a")
    for (x, y) in ((-150, 120), (150, 120), (160, -60), (-160, -80)):
        push(x, y, 0)
        for s in (-4, 4):
            beam((s, -4, 0), (0, 0, 40), 0.8, 0.8, "#7a7a78", "Metal", name="PylonLeg", collide=False)
            beam((s, 4, 0), (0, 0, 40), 0.8, 0.8, "#7a7a78", "Metal", name="PylonLeg", collide=False)
        deco("PylonArm", -10, -0.5, 34, 10, 0.5, 35, "#7a7a78", "Metal")
        pop()
    # apariciones
    for (x, y, z) in ((-80, -80, 0), (-80, 80, 0), (80, -80, 0), (80, 80, 0), (-60, -50, 0), (60, 50, 0), (-62, 30, 0), (62, -30, 0),
                      (-29, 6, 1.0), (-40, 66, 1.0), (40, 20, 1.0), (40, -48, 1.0), (-30, 4, 12.08), (40, 10, 12.08),
                      (-6, -80, 0.12), (6, 72, 0.12), (-22, -80, 0.6), (22, 84, 0.6), (-5, -103.5, 0.5), (-86, 0, 0), (86, 0, 0)):
        spawn(x, y, z)
    cover_from_json("Prueba59")
    bounds(-96, -110, -10, 96, 96, 80)
    return {"Prueba59": {"KillY": -10}}
