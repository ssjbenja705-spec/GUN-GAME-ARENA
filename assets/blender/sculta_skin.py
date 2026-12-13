# sculta_skin.py — piel exterior de los edificios modelada con Sculta (geometría real, sin texturas).
# Los generadores de mapas (Blender) registran cada edificio con sus medidas y huecos EXACTOS; aquí se
# escribe un .sp de Sculta con una piel por edificio:
#   <K>_Paint   revoco con relieve (huecos recortados) y hastiales   → color del edificio, Plaster
#   <K>_Trim    recercados, alféizares, dinteles con clave, impostas, cornisa, portadas → Concrete claro
#   <K>_Stone   zócalo y esquinas de sillería                                       → piedra
#   <K>_Shutter contraventanas abiertas con lamas                                    → madera pintada
#   <K>_Roof    tejado de hiladas de teja con cumbrera                               → ClayRoofTiles
#   <K>_Iron    canalones y bajantes                                                 → metal oscuro
#   <K>_O/_X/_U cubitos de referencia (prismas de lados distintos: el importador fusiona mallas iguales)
# En Roblox, MapService coloca la piel sobre el marcador del edificio y oculta los recercados planos y el
# tejado de cuñas (que conservan la colisión). Los muros originales siguen siendo la colisión y el interior.
# Coordenadas locales del edificio: origen en (x0, y0, z0), X a lo largo de W, Y a lo largo de D, Z arriba.
import math

SKINS = []

def add(kind, W, D, floors, H, openings, roof, rise=0.0, over=1.2):
    """openings[(lado, planta)] = (ventanas [(a, w, zb, zt)], puertas [(a, w, alto)]) — igual que facade()."""
    SKINS.append(dict(kind=kind, W=W, D=D, floors=floors, H=H, openings=openings, roof=roof, rise=rise, over=over))

def _f(v):
    return ("%.3f" % v).rstrip("0").rstrip(".")

class _Acc:
    """Acumula cajas por tamaño para emitir add(box(...), at=[...]) por lotes (CSG rápido)."""
    def __init__(self):
        self.groups = {}
    def box(self, x0, y0, z0, x1, y1, z1, rot=None):
        sx, sy, sz = abs(x1 - x0), abs(y1 - y0), abs(z1 - z0)
        if sx < 0.02 or sy < 0.02 or sz < 0.02:
            return
        key = (round(sx, 3), round(sy, 3), round(sz, 3), rot)
        self.groups.setdefault(key, []).append(((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2))
    def emit(self, tag):
        """tag = caja diminuta única (posición y tamaño) que hace la malla irrepetible."""
        out = "box(%s, %s, %s, at=(%s, %s, %s))" % tuple(_f(v) for v in tag)
        for (sx, sy, sz, rot), pts in self.groups.items():
            r = ", rot=(%s, 0, 0)" % _f(rot) if rot is not None else ""
            at = ", ".join("(%s, %s, %s)" % (_f(a), _f(b), _f(c)) for (a, b, c) in pts)
            out += "\n  | add(box(%s, %s, %s%s), at=[%s])" % (_f(sx), _f(sy), _f(sz), r, at)
        return out

def _side_box(acc, side, W, D, u0, u1, z0, z1, o0, o1, rot=None):
    """Caja sobre la cara `side` del edificio: u a lo largo del muro (como facade), o hacia fuera desde el eje del muro."""
    if side == "S":
        acc.box(u0, -o1, z0, u1, -o0, z1, rot)
    elif side == "N":
        acc.box(W - u1, D + o0, z0, W - u0, D + o1, z1, rot)
    elif side == "E":
        acc.box(W + o0, u0, z0, W + o1, u1, z1, rot)
    else:  # W
        acc.box(-o1, D - u1, z0, -o0, D - u0, z1, rot)

SIDES = ("S", "E", "N", "W")

def _skin(sp, uid):
    W, D, floors, H = sp["W"], sp["D"], sp["floors"], sp["H"]
    K = sp["kind"]
    L = {"S": W, "N": W, "E": D, "W": D}
    top = 1.0 + floors * H
    paint, trim, stone, shut, roof, iron = _Acc(), _Acc(), _Acc(), _Acc(), _Acc(), _Acc()
    lines = []
    # ---------------------------------------------------------------- revoco con huecos recortados
    slabs = []
    for side in SIDES:
        ext = 0.8 if side in "SN" else 0.5
        a = _Acc()
        _side_box(a, side, W, D, -ext, L[side] + ext, 1.0, top, 0.5, 0.8)
        (key, pts), = a.groups.items()
        slab = "box(%s, %s, %s, at=(%s, %s, %s))" % tuple(_f(v) for v in key[:3] + pts[0])
        cuts = _Acc()
        for f in range(floors):
            zf = 1.0 + f * H
            wins, doors = sp["openings"].get((side, f), ([], []))
            for (u, w, zb, zt) in wins:
                _side_box(cuts, side, W, D, u, u + w, zf + zb, zf + zt, 0.3, 1.0)
            for (u, w, ht) in doors:
                _side_box(cuts, side, W, D, u, u + w, zf - 0.05, zf + ht, 0.3, 1.0)
        for (sx, sy, sz, _r), pts2 in cuts.groups.items():
            at = ", ".join("(%s, %s, %s)" % (_f(p), _f(q), _f(r)) for (p, q, r) in pts2)
            slab += " | cut(box(%s, %s, %s), at=[%s])" % (_f(sx), _f(sy), _f(sz), at)
        slabs.append(slab)
    # ---------------------------------------------------------------- huecos: recercados, alféizares, contraventanas
    for side in SIDES:
        Ls = L[side]
        for f in range(floors):
            zf = 1.0 + f * H
            wins, doors = sp["openings"].get((side, f), ([], []))
            spans = sorted([(u, u + w) for (u, w, zb, zt) in wins] + [(u, u + w) for (u, w, ht) in doors])
            for (u, w, zb, zt) in wins:
                z0, z1 = zf + zb, zf + zt
                _side_box(trim, side, W, D, u - 0.45, u, z0 - 0.1, z1 + 0.05, 0.75, 1.05)          # jambas
                _side_box(trim, side, W, D, u + w, u + w + 0.45, z0 - 0.1, z1 + 0.05, 0.75, 1.05)
                _side_box(trim, side, W, D, u - 0.7, u + w + 0.7, z0 - 0.4, z0, 0.5, 1.35)        # alféizar
                _side_box(trim, side, W, D, u - 0.6, u + w + 0.6, z1 + 0.05, z1 + 0.7, 0.75, 1.15)  # dintel
                _side_box(trim, side, W, D, u + w / 2 - 0.35, u + w / 2 + 0.35, z1 - 0.15, z1 + 0.9, 0.75, 1.3)  # clave
                # contraventanas abiertas: no invaden huecos vecinos ni esquinas
                left = max([e for (s, e) in spans if e <= u] + [-0.5])
                right = min([s for (s, e) in spans if s >= u + w] + [Ls + 0.5])
                sw = w / 2
                for (a0, a1) in ((u - 0.5 - sw, u - 0.5), (u + w + 0.5, u + w + 0.5 + sw)):
                    if a0 < left + 0.3 or a1 > right - 0.3:
                        continue
                    _side_box(shut, side, W, D, a0, a1, z0, z1, 0.8, 0.95)
                    for k in range(1, 7):
                        zz = z0 + (z1 - z0) * k / 7
                        _side_box(shut, side, W, D, a0 + 0.1, a1 - 0.1, zz - 0.06, zz + 0.06, 0.95, 1.02)
            for (u, w, ht) in doors:
                z0 = zf
                _side_box(trim, side, W, D, u - 0.7, u, z0, z0 + ht + 0.2, 0.75, 1.15)            # pilastras
                _side_box(trim, side, W, D, u + w, u + w + 0.7, z0, z0 + ht + 0.2, 0.75, 1.15)
                _side_box(trim, side, W, D, u - 1.0, u + w + 1.0, z0 + ht + 0.2, z0 + ht + 1.0, 0.75, 1.35)  # friso
                _side_box(trim, side, W, D, u - 1.3, u + w + 1.3, z0 + ht + 1.0, z0 + ht + 1.3, 0.75, 1.7)   # cornisa de portada
            # imposta entre plantas (bajo el suelo de la planta superior)
            if f >= 1:
                _side_box(trim, side, W, D, -1.0, Ls + 1.0, zf - 0.7, zf - 0.1, 0.75, 1.1)
        # zócalo de piedra, partido en las puertas de planta baja
        wins0, doors0 = sp["openings"].get((side, 0), ([], []))
        cur = -1.0
        for (u, w, ht) in sorted(doors0):
            _side_box(stone, side, W, D, cur, u - 0.7, 1.0, 2.3, 0.75, 1.15)
            cur = u + w + 0.7
        _side_box(stone, side, W, D, cur, Ls + 1.0, 1.0, 2.3, 0.75, 1.15)
        # esquinas de sillería (hiladas alternas largas y cortas)
        z, k = 2.3, 0
        while z + 1.1 <= top - 1.0:
            ln = 1.9 if k % 2 == 0 else 1.1
            _side_box(stone, side, W, D, -1.0, -1.0 + ln, z, z + 1.0, 0.75, 1.0)
            _side_box(stone, side, W, D, Ls + 1.0 - ln, Ls + 1.0, z, z + 1.0, 0.75, 1.0)
            z += 1.15
            k += 1
        # cornisa moldurada de coronación
        _side_box(trim, side, W, D, -1.0, Ls + 1.0, top - 1.2, top - 0.75, 0.75, 1.15)
        _side_box(trim, side, W, D, -1.15, Ls + 1.15, top - 0.75, top - 0.35, 0.75, 1.45)
        _side_box(trim, side, W, D, -1.3, Ls + 1.3, top - 0.35, top, 0.75, 1.75)
    # ---------------------------------------------------------------- tejado a dos aguas (cumbrera a lo largo de X)
    gables = []
    if sp["roof"] == "gable":
        rise, over = sp["rise"], sp["over"]
        half = D / 2 + over
        r = rise * half / (D / 2)
        zb = top - (r - rise)
        ridge_z = top + rise
        ang = math.degrees(math.atan2(rise, D / 2))
        slope = math.hypot(half, r)
        n = max(3, int(slope / 0.9))
        step = slope / n
        X0, X1 = -over, W + over
        for side_sgn in (1, -1):  # 1: faldón sur (sube hacia +Y), -1: faldón norte
            for k in range(n):
                t = (k + 0.5) * step
                yy = -over + t * math.cos(math.radians(ang)) if side_sgn == 1 else D + over - t * math.cos(math.radians(ang))
                zz = zb + t * math.sin(math.radians(ang)) + 0.25
                roof.box(X0, yy - step * 0.62, zz - 0.17, X1, yy + step * 0.62, zz + 0.17, rot=ang * side_sgn + 4 * side_sgn)
        # cumbrera
        roof.box(X0 - 0.1, D / 2 - 0.55, ridge_z + 0.05, X1 + 0.1, D / 2 + 0.55, ridge_z + 0.75)
        # hastiales (triángulos del color del edificio) por fuera de los muros este y oeste
        for x in (-0.8, W + 0.5):
            gables.append("extrude2d([(%s, %s), (%s, %s), (%s, %s)], 0, 0.3) | rot(90, 0, 90) | move(%s, 0, 0)" % (
                _f(0), _f(top), _f(D), _f(top), _f(D / 2), _f(ridge_z), _f(x)))
        # canalones y bajantes
        for yy in (-over - 0.45, D + over + 0.45):
            iron.box(X0, yy - 0.25, zb - 0.55, X1, yy + 0.25, zb - 0.1)
            for xx in (X0 + 0.4, X1 - 0.4):
                iron.box(xx - 0.18, yy - 0.18, 0.3, xx + 0.18, yy + 0.18, zb - 0.3)
    # ---------------------------------------------------------------- emitir
    tg = lambda i: (0.04, 0.04, 0.04 + 0.002 * uid + 0.0005 * i, 0.3, 0.3, 1.2 + 0.01 * i)
    body = "box(%s, %s, %s, at=(%s, %s, %s))" % tuple(_f(v) for v in tg(0))
    for s in slabs + gables:
        body += "\n  | add(%s)" % s
    lines.append("%s_Paint = %s" % (K, body))
    for i, (suf, acc) in enumerate((("Trim", trim), ("Stone", stone), ("Shutter", shut), ("Roof", roof), ("Iron", iron)), start=1):
        if acc.groups:
            lines.append("%s_%s = %s" % (K, suf, acc.emit(tg(i))))
    s0 = 20 + uid * 3
    lines.append("%s_O = cyl(0.06, 0.1, segs=%d, at=(0, 0, 0))" % (K, s0))
    lines.append("%s_X = cyl(0.06, 0.1, segs=%d, at=(1, 0, 0))" % (K, s0 + 1))
    lines.append("%s_U = cyl(0.06, 0.1, segs=%d, at=(0, 0, 1))" % (K, s0 + 2))
    return "\n".join(lines)

def write(path, title="Pieles de edificios"):
    out = ["# %s — GENERADO por assets/blender/sculta_skin.py (no editar a mano)." % title,
           "# Sculta: Z arriba, `at` = centro de cada pieza. 1 unidad = 1 stud."]
    for i, sp in enumerate(SKINS):
        out.append("# ---- %s (%g x %g, %d plantas)" % (sp["kind"], sp["W"], sp["D"], sp["floors"]))
        out.append(_skin(sp, i))
    with open(path, "w", encoding="utf-8") as f:
        f.write("\n".join(out) + "\n")
    return len(SKINS)
