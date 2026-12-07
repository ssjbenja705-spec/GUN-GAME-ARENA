--!nocheck
-- gen_pack_data.luau (Lune): convierte build/blender/pack/pack_weapons.json en
-- src/shared/WeaponPackData.luau (metadatos de las armas del paquete CC0 de Quaternius).
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local data = serde.decode("json", fs.readFile("build/blender/pack/pack_weapons.json"))
local function v(t)
	return string.format("{ %.4f, %.4f, %.4f }", t[1], t[2], t[3])
end
local ids = {}
for id in data do
	table.insert(ids, id)
end
table.sort(ids)
local out = {
	"--!strict",
	"-- WeaponPackData: GENERADO por tools/gen_pack_data.luau. No editar a mano.",
	"-- Armas del \"Ultimate Gun Pack\" de Quaternius (licencia CC0, dominio público).",
	"-- Coordenadas en studs relativas a la empuñadura; el cañón apunta a -Z.",
	"return {",
}
for _, id in ids do
	local w = data[id]
	table.insert(out, string.format('\t%s = { Source = "%s", Muzzle = %s, Fore = %s, SightY = %.4f, Pieces = {', id, w.source, v(w.muzzle), v(w.fore), w.sightY))
	for _, p in w.pieces do
		table.insert(out, string.format('\t\t{ Name = "%s", Center = %s, Size = %s, Color = %s, Metal = %s, Wood = %s },', p.name, v(p.center), v(p.size), v(p.color), tostring(p.metal), tostring(p.wood)))
	end
	table.insert(out, "\t} },")
end
table.insert(out, "} :: { [string]: any }")
fs.writeFile("src/shared/WeaponPackData.luau", table.concat(out, "\n") .. "\n")
print("[gen_pack_data] " .. #ids .. " armas")
