# build_weapons.py — 20 equipamientos ficticios de estilo arcade, cada uno con silueta propia.
# Convención: empuñadura en el origen, el cañón apunta a +Y de Blender (= -Z/adelante en Roblox).
# Piezas especiales: "Grip" (pieza principal), "Fore" (mano de apoyo), "Muzzle" (carpeta Attach → Attachment).
# Uso: blender -b --factory-startup --python build_weapons.py -- <carpeta_salida>
import sys, os, json, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
from gglib import *

OUT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else os.path.dirname(os.path.abspath(__file__))
os.makedirs(OUT, exist_ok=True)
reset()

DARK, GUN, STEEL, POLY = "#23262b", "#3a3f47", "#8a9099", "#2b2b2b"
SIGHT = {}

def gun(wid, accent, L=1.6, H=0.42, Wd=0.3, body=GUN, barrel=(0.6, 0.16, 1), mag="box", stock=0.0, scope=None,
        coils=0, drum=False, shroud=False, pump=False, fins=False, handle=False, bulky=False, tube=False):
    c = "W_" + wid
    p = lambda name, kind, pos, size, col, mat="SmoothPlastic", rot=(0, 0, 0), **kw: part(name, kind, pos, size, col, mat, rot=rot, folder=c, **kw)
    # empuñadura (pieza principal)
    p("Grip", "Block", (0, 0, 0), (Wd * 0.9, 0.38, 0.85), POLY, "SmoothPlastic", rot=(-14, 0, 0))
    zr = 0.42 + H / 2
    y0, y1 = -0.35, -0.35 + L
    p("Receiver", "Block", (0, (y0 + y1) / 2, zr), (Wd, L, H), body, "Metal")
    p("Rail", "Block", (0, (y0 + y1) / 2, zr + H / 2 + 0.03), (Wd * 0.5, L * 0.8, 0.06), DARK, "Metal")
    p("Stripe", "Block", (Wd / 2 + 0.01, (y0 + y1) / 2, zr), (0.02, L * 0.7, H * 0.25), accent, "Neon", collide=False)
    p("Stripe", "Block", (-Wd / 2 - 0.01, (y0 + y1) / 2, zr), (0.02, L * 0.7, H * 0.25), accent, "Neon", collide=False)
    p("Guard", "Block", (0, 0.32, 0.2), (Wd * 0.4, 0.5, 0.06), DARK, "Metal")
    blen, bd, bn = barrel
    bz = zr + H * 0.12
    for i in range(bn):
        off = (i - (bn - 1) / 2) * bd * 1.15
        if tube:
            p("Barrel", "Cylinder", (off, y1 + blen / 2, bz), (blen, bd, bd), STEEL, "Metal", rot=(0, 0, 90))
        else:
            p("Barrel", "Cylinder", (off, y1 + blen / 2, bz), (blen, bd, bd), DARK, "Metal", rot=(0, 0, 90))
    if shroud:
        p("Shroud", "Block", (0, y1 + blen * 0.35, bz), (bd * 2.2, blen * 0.7, bd * 2.2), body, "Metal")
        for k in range(3):
            p("Vent", "Block", (0, y1 + blen * (0.1 + 0.2 * k), bz + bd * 1.11), (bd * 1.6, 0.06, 0.02), accent, "Neon", collide=False)
    if pump:
        p("Pump", "Block", (0, y1 + blen * 0.3, bz - bd * 1.1), (bd * 2, blen * 0.45, bd * 1.2), "#5a3c22", "Wood")
    fore_y = y1 - 0.25 if not pump else y1 + blen * 0.3
    p("Fore", "Block", (0, fore_y, zr - H / 2 - 0.12), (Wd * 0.8, 0.45, 0.24), POLY, "SmoothPlastic")
    if mag == "box":
        p("Mag", "Block", (0, 0.55, zr - H / 2 - 0.35), (Wd * 0.7, 0.32, 0.75), DARK, "Metal", rot=(12, 0, 0))
    elif mag == "long":
        p("Mag", "Block", (0, 0.6, zr - H / 2 - 0.5), (Wd * 0.65, 0.28, 1.05), DARK, "Metal", rot=(18, 0, 0))
    elif mag == "side":
        p("Mag", "Block", (Wd / 2 + 0.3, 0.5, zr), (0.5, 0.28, 0.2), DARK, "Metal")
    elif mag == "cell":
        p("Cell", "Cylinder", (0, 0.45, zr - H / 2 - 0.22), (0.5, 0.36, 0.36), accent, "Neon", rot=(0, 90, 0), collide=False)
    if drum:
        p("Drum", "Cylinder", (0, 0.6, zr - H / 2 - 0.35), (0.35, 0.8, 0.8), DARK, "Metal")
    if stock > 0:
        p("Stock", "Block", (0, y0 - stock / 2, zr - 0.08), (Wd * 0.75, stock, H * 0.9), body, "Metal")
        p("Butt", "Block", (0, y0 - stock, zr - 0.12), (Wd * 0.85, 0.12, H * 1.4), POLY, "Rubber")
    top = zr + H / 2
    sight = top + 0.12
    if scope:
        sl, sd = scope
        p("Scope", "Cylinder", (0, (y0 + y1) / 2 + 0.1, top + sd / 2 + 0.1), (sl, sd, sd), DARK, "Metal", rot=(0, 0, 90))
        p("Lens", "Cylinder", (0, (y0 + y1) / 2 + 0.1 + sl / 2, top + sd / 2 + 0.1), (0.03, sd * 0.85, sd * 0.85), accent, "Neon", rot=(0, 0, 90), collide=False)
        sight = top + sd / 2 + 0.1
    else:
        p("SightRear", "Block", (0, y0 + 0.15, top + 0.07), (0.16, 0.06, 0.14), DARK, "Metal")
        p("SightFront", "Block", (0, y1 - 0.08, top + 0.07), (0.05, 0.05, 0.14), accent, "Neon", collide=False)
    for k in range(coils):
        p("Coil", "Cylinder", (0, y1 + blen * (0.2 + 0.6 * k / max(1, coils - 1)), bz), (0.08, bd * 2.6, bd * 2.6), accent, "Neon", rot=(0, 0, 90), collide=False)
    if fins:
        for s in (-1, 1):
            p("Fin", "Block", (s * (Wd / 2 + 0.08), y1 - 0.3, zr + H / 2), (0.05, 0.6, 0.35), accent, "Metal", rot=(0, 0, s * 8))
    if handle:
        p("Handle", "Block", (0, (y0 + y1) / 2, top + 0.28), (0.12, L * 0.45, 0.1), DARK, "Metal")
        p("HandlePost", "Block", (0, (y0 + y1) / 2 - L * 0.2, top + 0.15), (0.1, 0.08, 0.25), DARK, "Metal")
        p("HandlePost", "Block", (0, (y0 + y1) / 2 + L * 0.2, top + 0.15), (0.1, 0.08, 0.25), DARK, "Metal")
        sight = top + 0.42
    if bulky:
        p("Housing", "Block", (0, (y0 + y1) / 2 + 0.2, zr), (Wd * 1.5, L * 0.5, H * 1.3), body, "Metal")
    p("Muzzle", "Block", (0, y1 + blen + 0.05, bz), (0.1, 0.1, 0.1), accent, "Neon", collide=False, transp=1.0, folder_override="Attach")
    SIGHT[wid] = round(sight, 3)

def gauntlet(wid, accent):
    c = "W_" + wid
    p = lambda name, kind, pos, size, col, mat="SmoothPlastic", rot=(0, 0, 0), **kw: part(name, kind, pos, size, col, mat, rot=rot, folder=c, **kw)
    p("Grip", "Block", (0, 0, 0), (0.42, 0.5, 0.7), "#2b2b2b", "Fabric")
    p("Plate", "Block", (0, 0.35, 0.15), (0.75, 0.9, 0.85), "#d4af37", "Metal")
    p("Knuckles", "Block", (0, 0.85, 0.15), (0.8, 0.25, 0.55), "#e9c46a", "Metal")
    for k in range(3):
        p("Ring", "Cylinder", (0, -0.1 - k * 0.25, 0.15), (0.08, 0.95, 0.95), accent, "Neon", rot=(0, 0, 90), collide=False)
    p("Core", "Ball", (0, 1.05, 0.15), (0.45, 0.45, 0.45), "#fff3b0", "Neon", collide=False)
    p("Vent", "Block", (0.42, 0.35, 0.35), (0.06, 0.6, 0.15), accent, "Neon", collide=False)
    p("Vent", "Block", (-0.42, 0.35, 0.35), (0.06, 0.6, 0.15), accent, "Neon", collide=False)
    p("Muzzle", "Block", (0, 1.3, 0.15), (0.1, 0.1, 0.1), accent, "Neon", collide=False, transp=1.0, folder_override="Attach")
    SIGHT[wid] = 0.55

def knife(wid, accent):
    """Cuchillo táctico original (se usa dos veces: una por mano). Hoja hacia +Y."""
    c = "W_" + wid
    p = lambda name, kind, pos, size, col, mat="SmoothPlastic", rot=(0, 0, 0), **kw: part(name, kind, pos, size, col, mat, rot=rot, folder=c, **kw)
    p("Grip", "Block", (0, 0, 0), (0.2, 0.55, 0.26), "#1e1f22", "Rubber")
    for k in range(4):
        p("GripRib", "Block", (0, -0.2 + k * 0.13, 0), (0.22, 0.04, 0.28), "#2c2d31", "Rubber")
    p("Pommel", "Block", (0, -0.31, 0), (0.22, 0.08, 0.24), "#55585e", "Metal")
    p("Guard", "Block", (0, 0.31, 0.02), (0.26, 0.07, 0.42), "#55585e", "Metal")
    p("Blade", "Block", (0, 0.68, 0.04), (0.05, 0.66, 0.2), "#b9bfc6", "Metal", refl=0.15)
    p("BladeSpine", "Block", (0, 0.66, 0.15), (0.06, 0.6, 0.04), "#7d848c", "Metal")
    p("BladeTip", "Wedge", (0, 1.09, 0.04), (0.05, 0.18, 0.2), "#b9bfc6", "Metal", rot=(0, 0, 180))
    p("Edge", "Block", (0.03, 0.66, -0.05), (0.01, 0.6, 0.02), accent, "Neon", collide=False)
    p("Muzzle", "Block", (0, 1.15, 0.04), (0.05, 0.05, 0.05), accent, "Neon", collide=False, transp=1.0, folder_override="Attach")
    SIGHT[wid] = 0.3

W = [
    ("Chispa", "#ffc440", dict(L=0.95, H=0.36, barrel=(0.25, 0.13, 1), mag="none")),
    ("Avispa", "#ffde00", dict(L=1.2, H=0.42, barrel=(0.35, 0.14, 1), mag="long", stock=0.5, shroud=True)),
    ("Rafaga", "#5ac8ff", dict(L=1.9, H=0.42, barrel=(0.8, 0.14, 1), stock=0.9, fins=True)),
    ("Martillo", "#ff6e3c", dict(L=1.7, H=0.46, barrel=(1.2, 0.2, 1), mag="none", stock=1.0, pump=True, tube=True)),
    ("Tornado", "#46a0ff", dict(L=2.0, H=0.45, barrel=(0.9, 0.15, 1), stock=1.0, shroud=True)),
    ("Lince", "#78ffaa", dict(L=2.2, H=0.4, barrel=(1.3, 0.13, 1), stock=1.1, scope=(0.9, 0.22))),
    ("Colibri", "#ff78c8", dict(L=0.85, H=0.4, barrel=(0.3, 0.12, 1), mag="long", fins=True)),
    ("Prisma", "#c85aff", dict(L=1.9, H=0.5, Wd=0.4, barrel=(1.1, 0.18, 1), mag="cell", stock=0.8, coils=4, bulky=True)),
    ("Bisonte", "#c88c46", dict(L=1.4, H=0.4, barrel=(1.4, 0.18, 2), mag="none", stock=1.0, tube=True)),
    ("Trueno", "#ffaa28", dict(L=2.3, H=0.55, Wd=0.42, barrel=(1.2, 0.2, 1), mag="none", drum=True, stock=0.9, handle=True, shroud=True)),
    ("Pulsar", "#00ffa0", dict(L=1.6, H=0.5, Wd=0.45, barrel=(0.7, 0.3, 1), mag="cell", coils=3, bulky=True)),
    ("Halcon", "#50ffe6", dict(L=2.4, H=0.4, barrel=(1.9, 0.14, 1), stock=1.3, scope=(1.2, 0.3), mag="box")),
    ("Zumbido", "#aaff3c", dict(L=1.3, H=0.48, barrel=(0.4, 0.14, 1), mag="side", stock=0.6, handle=True)),
    ("Petardo", "#ff5050", dict(L=1.4, H=0.5, Wd=0.4, barrel=(1.0, 0.5, 1), mag="none", stock=0.7, tube=True, fins=True)),
    ("Tridente", "#3c78ff", dict(L=1.8, H=0.46, barrel=(0.9, 0.11, 3), stock=0.9)),
    ("Nebula", "#ff3cdc", dict(L=1.5, H=0.5, Wd=0.45, barrel=(0.6, 0.34, 1), mag="cell", coils=2, bulky=True, fins=True)),
    ("Cobalto", "#506edc", dict(L=1.0, H=0.4, barrel=(0.7, 0.17, 1), mag="side", drum=False)),
    ("Arpon", "#00dcff", dict(L=2.4, H=0.44, barrel=(2.0, 0.16, 2), mag="cell", stock=1.2, coils=5, scope=(0.8, 0.24))),
    ("Bengala", "#ff8c00", dict(L=1.05, H=0.42, barrel=(0.45, 0.2, 1), mag="box", fins=True, tube=True)),
    ("Vibora", "#78dc78", dict(L=1.0, H=0.38, barrel=(0.32, 0.14, 1), mag="box", shroud=False)),
    ("Mamba", "#ff5aa0", dict(L=1.35, H=0.44, barrel=(0.45, 0.15, 1), mag="long", stock=0.55, fins=True, shroud=True)),
    ("Centinela", "#c8c85a", dict(L=2.3, H=0.46, Wd=0.34, barrel=(1.0, 0.16, 1), mag="box", stock=1.05, scope=(0.6, 0.2), handle=False)),
    ("Rompeolas", "#5ac8ff", dict(L=1.9, H=0.48, Wd=0.36, barrel=(1.1, 0.22, 1), mag="box", stock=0.95, tube=True, shroud=True)),
]

# parche: permitir carpeta "Attach" sin perder la colección del arma
_orig_part = part
def part(name, kind, pos, size, color="#808080", mat="SmoothPlastic", rot=(0, 0, 0), folder="Geometry", folder_override=None, **kw):
    ob = _orig_part(name, kind, pos, size, color, mat, rot=rot, folder=folder, **kw)
    if folder_override:
        ob["gg_folder"] = folder_override
    return ob

import gglib
gglib.part = part
for wid, accent, kw in W:
    gun(wid, accent, **kw)
gauntlet("PulsoFinal", "#ffd75a")
knife("Cuchillos", "#ffd75a")

groups = {wid: ["W_" + wid] for wid, _, _ in W}
groups["PulsoFinal"] = ["W_PulsoFinal"]
groups["Cuchillos"] = ["W_Cuchillos"]
attrs = {k: {"SightY": v} for k, v in SIGHT.items()}
n = export_json(os.path.join(OUT, "weapons.json"), groups, attrs)
# vista general de la colección para documentación
for i, c in enumerate(bpy.data.collections):
    for ob in c.objects:
        ob.location.x += (i % 5) * 4
        ob.location.z += (i // 5) * 3
render_preview(os.path.join(OUT, "preview_weapons.png"), (8, 0, 4.5), 22, 6)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "weapons.blend"))
print(f"[GG] armas: {len(groups)} modelos, {n} piezas")
