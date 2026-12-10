# fetch_polyhaven.py — descarga la biblioteca de materiales PBR (CC0) de Poly Haven.
#   python tools/fetch_polyhaven.py            (1k y 2k: color, normal OpenGL, rugosidad)
# Para cada material de la lista se prueba el primer recurso que existe en la API; si ninguno existe,
# se elige el más descargado de la categoría. Escribe assets/materials/polyhaven/LICENCIAS.md con el
# autor y el enlace de cada recurso. Poly Haven publica todos sus recursos bajo CC0
# (https://polyhaven.com/license); el script además comprueba que el recurso sea de tipo textura.
import json, os, sys, urllib.request

API = "https://api.polyhaven.com"
UA = {"User-Agent": "GunGameArena-AssetFetch/1.0"}
OUT = os.path.join("assets", "materials", "polyhaven")
RES = ("1k", "2k")
MAPS = {"Diffuse": "color", "nor_gl": "normal", "Rough": "rough"}

# clave del proyecto → (uso en los mapas, candidatos por orden, categoría de reserva)
LIB = {
    "cemento_envejecido": ("paredes de cemento, andenes", ["concrete_wall_008", "concrete_wall_006", "concrete_wall_004"], "concrete"),
    "hormigon": ("suelos de hormigón, muelles", ["concrete_floor_02", "concrete_floor_worn_001", "concrete_pavement"], "concrete"),
    "ladrillo": ("edificios de ladrillo", ["red_brick_03", "brick_wall_006", "red_brick"], "brick"),
    "ladrillo_viejo": ("naves antiguas", ["old_bricks_02", "brick_wall_001", "dark_brick_wall"], "brick"),
    "metal_oxidado": ("vagones, depósitos, chapas", ["rusty_metal_02", "rusty_metal_03", "rust_coarse_01"], "metal"),
    "metal_pintado": ("puertas, persianas, contenedores", ["painted_metal_shutter", "green_metal_rust", "blue_metal_plate"], "metal"),
    "chapa_industrial": ("pasarelas, suelos de taller", ["metal_plate", "metal_plate_02", "diamond_plate"], "metal"),
    "madera": ("tablas, palés, interiores", ["wood_planks", "old_planks_02", "weathered_planks"], "wood"),
    "madera_suelo": ("suelos interiores", ["wood_floor", "laminate_floor_02", "wood_floor_deck"], "wood"),
    "asfalto": ("calles", ["asphalt_02", "asphalt_track", "asphalt_04"], "asphalt"),
    "piedra": ("rocas, muros de piedra", ["rock_wall_08", "castle_wall_slates", "rocks_ground_05"], "rock"),
    "grava": ("balasto de vías", ["gravel_floor_02", "gravel_floor", "aerial_rocks_02"], "rock"),
    "yeso": ("paredes interiores", ["painted_plaster_wall", "plastered_wall", "beige_wall_001"], "plaster"),
    "tierra": ("suelo exterior", ["brown_mud_leaves_01", "dirt_floor", "forest_ground_04"], "terrain"),
}

def get(url, tries=5):
    for k in range(tries):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=120) as r:
                return r.read()
        except Exception as e:
            if k == tries - 1:
                raise
            print("  reintento", k + 1, url.rsplit("/", 1)[-1], type(e).__name__)

def info(aid):
    try:
        d = json.loads(get(f"{API}/info/{aid}"))
        return d if d.get("type") == 1 else None
    except Exception:
        return None

def fallback(cat, used):
    d = json.loads(get(f"{API}/assets?t=textures&c={cat}"))
    for aid, a in sorted(d.items(), key=lambda kv: -kv[1].get("download_count", 0)):
        if aid not in used:
            return aid, a
    return None, None

os.makedirs(OUT, exist_ok=True)
rows, used = [], set()
for key, (uso, cands, cat) in LIB.items():
    aid, meta = None, None
    for c in cands:
        if c in used:
            continue
        meta = info(c)
        if meta:
            aid = c
            break
    if not aid:
        aid, meta = fallback(cat, used)
    if not aid:
        print("SIN RECURSO", key)
        continue
    used.add(aid)
    files = json.loads(get(f"{API}/files/{aid}"))
    d = os.path.join(OUT, key)
    os.makedirs(d, exist_ok=True)
    n = 0
    for src, tag in MAPS.items():
        for res in RES:
            f = files.get(src, {}).get(res, {}).get("jpg") or files.get(src, {}).get(res, {}).get("png")
            if not f:
                continue
            ext = f["url"].rsplit(".", 1)[-1]
            path = os.path.join(d, f"{key}_{tag}_{res}.{ext}")
            if not os.path.exists(path) or os.path.getsize(path) != f.get("size", -1):
                data = get(f["url"])
                with open(path, "wb") as fh:
                    fh.write(data)
            n += 1
    authors = ", ".join(meta.get("authors", {}).keys())
    rows.append((key, uso, aid, meta.get("name", aid), authors, n))
    print(f"[POLYHAVEN] {key}: {aid} ({authors}) {n} archivos")

with open(os.path.join(OUT, "LICENCIAS.md"), "w", encoding="utf-8") as fh:
    fh.write("# Materiales de Poly Haven\n\nLicencia: **CC0 1.0** (dominio público) — https://polyhaven.com/license\n"
             "Descargados con `tools/fetch_polyhaven.py` desde la API oficial. Mapas: color, normal (OpenGL, el formato de Roblox), rugosidad; 1k y 2k.\n\n"
             "| Clave | Uso | Recurso | Autor(es) | Archivos |\n|---|---|---|---|---|\n")
    for key, uso, aid, name, authors, n in rows:
        fh.write(f"| {key} | {uso} | [{name}](https://polyhaven.com/a/{aid}) | {authors} | {n} |\n")
print("[POLYHAVEN] OK", len(rows), "materiales")
