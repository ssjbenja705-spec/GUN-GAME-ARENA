--!nocheck
-- gen_map_skin.luau (Lune): convierte assets/yacht/yacht_skin.json (assets/blender/build_yacht_skin.py)
-- en src/shared/MapSkinData.luau. Uso: lune run tools/gen_map_skin.luau
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local data = serde.decode("json", fs.readFile("assets/yacht/yacht_skin.json"))
local function v(t)
	return string.format("{ %.3f, %.3f, %.3f }", t[1], t[2], t[3])
end
local out = {
	"--!strict",
	"-- MapSkinData: GENERADO por tools/gen_map_skin.luau. No editar a mano.",
	"-- Piel detallada (mallas curvas de Blender) que se coloca sobre las piezas de colisión de un mapa.",
	"--   Hide: piezas del mapa que quedan invisibles (mantienen su colisión) porque la piel las sustituye.",
	"return {",
	"\tMareaNegra = {",
	'\t\tHide = { "Bow", "BowLow", "Stern", "HullStripe", "Canopy" },',
	"\t\tPieces = {",
}
for _, p in data do
	table.insert(out, string.format('\t\t\t{ Name = "%s", Center = %s, Size = %s, Color = %s, Material = "%s", Collide = %s, Transparency = %s },',
		p.name, v(p.center), v(p.size), v(p.color), p.material, tostring(p.collide), tostring(p.transparency)))
end
table.insert(out, "\t\t},\n\t},\n} :: { [string]: any }")
fs.writeFile("src/shared/MapSkinData.luau", table.concat(out, "\n") .. "\n")
print("[gen_map_skin] " .. #data .. " piezas")
