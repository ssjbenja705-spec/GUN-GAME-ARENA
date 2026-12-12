--!nocheck
-- gen_map_data.luau (Lune): convierte un mapa de build/blender/maps.json en un módulo de datos
-- compacto (src/server/MapData_<Id>.luau) que MapBuilder reconstruye en el servidor.
-- Comprueba además que la reconstrucción coincide pieza a pieza con lo exportado por Blender.
-- Uso: lune run tools/gen_map_data.luau [Id ...]   (por defecto: MareaNegra)

local fs = require("@lune/fs")
local serde = require("@lune/serde")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local process = require("@lune/process")

local ids = if #process.args > 0 then process.args else { "MareaNegra", "Prueba59", "Frontera", "Mirador" }
local maps = serde.decode("json", fs.readFile("build/blender/maps.json"))

local function fmt(v: number, d: number): string
	local s = string.format("%." .. d .. "f", v)
	s = s:gsub("(%..-)0+$", "%1"):gsub("%.$", "")
	if s == "-0" then
		s = "0"
	end
	return s
end

local SHAPE = { Block = "B", Wedge = "W", Cylinder = "C", Ball = "S" }
local FOLDER = { Geometry = "G", Spawns = "S", Lights = "L", Water = "W", Bounds = "B" }

-- ángulos XYZ (CFrame.fromEulerAnglesXYZ) desde la matriz fila a fila r = {r11..r33}
local function euler(r)
	-- atan2 en vez de asin: precisa también cerca de ±90° (p. ej. cajas giradas 90° en planta)
	local cy = math.sqrt(r[1] * r[1] + r[2] * r[2])
	local ry = math.atan2(r[3], cy)
	local rx, rz
	if cy > 1e-6 then
		rx = math.atan2(-r[6], r[9])
		rz = math.atan2(-r[2], r[1])
	else
		rx = math.atan2(r[8], r[5])
		rz = 0
	end
	return rx, ry, rz
end

-- cargar MapBuilder con los tipos de Roblox de Lune
local builderSrc = fs.readFile("src/server/MapBuilder.luau")
local env = setmetatable({
	Instance = roblox.Instance,
	Vector3 = roblox.Vector3,
	CFrame = roblox.CFrame,
	Color3 = roblox.Color3,
	Enum = roblox.Enum,
	UDim2 = roblox.UDim2,
}, { __index = _G })
local MapBuilder = luau.load(luau.compile(builderSrc), { environment = env, debugName = "MapBuilder" })()

for _, id in ids do
	local data = maps[id]
	assert(data, "Falta el mapa " .. id .. " en maps.json")
	local names, nameIdx = {}, {}
	local colors, colorIdx = {}, {}
	local mats, matIdx = {}, {}
	local function idx(list, map, key, value)
		if not map[key] then
			table.insert(list, value)
			map[key] = #list
		end
		return map[key]
	end
	local lines = {}
	for _, e in data.parts do
		local shape = assert(SHAPE[e.s], "forma desconocida " .. tostring(e.s))
		local folder = FOLDER[e.f] or "G"
		local ni = idx(names, nameIdx, e.n, e.n)
		local ck = fmt(e.c[1], 3) .. "," .. fmt(e.c[2], 3) .. "," .. fmt(e.c[3], 3)
		local ci = idx(colors, colorIdx, ck, { tonumber(fmt(e.c[1], 3)), tonumber(fmt(e.c[2], 3)), tonumber(fmt(e.c[3], 3)) })
		local mi = idx(mats, matIdx, e.m, e.m)
		local z = e.z
		local sx, sy, sz = math.max(z[1], 0.05), math.max(z[2], 0.05), math.max(z[3], 0.05)
		if e.s == "Ball" then
			local d = math.max(z[1], z[2], z[3])
			sx, sy, sz = d, d, d
		end
		local r = e.r
		local rot = ""
		local identity = math.abs(r[1] - 1) < 1e-6 and math.abs(r[5] - 1) < 1e-6 and math.abs(r[9] - 1) < 1e-6
		if not identity then
			local rx, ry, rz = euler(r)
			rot = fmt(rx, 6) .. "," .. fmt(ry, 6) .. "," .. fmt(rz, 6)
		end
		local extra = ""
		if e.light then
			extra = "L" .. fmt(e.lrange or 16, 2) .. "," .. fmt(e.lbright or 1, 2)
		end
		-- letrero: "T<texto>~<color>~<brillo>" (el texto no puede llevar ; ~ ni saltos de línea)
		local signTxt = ""
		if e.sign then
			assert(not string.find(e.sign, "[;~\n]"), "letrero con caracteres no válidos: " .. e.sign)
			signTxt = "T" .. e.sign .. "~" .. (e.signcolor or "#ffffff") .. "~" .. (if e.signglow then "1" else "0")
		end
		local propTxt = ""
		if e.propmark then
			propTxt = "M" .. tostring(e.prop) .. ":" .. e.propmark
		elseif e.prop then
			propTxt = "P" .. tostring(e.prop)
		end
		table.insert(lines, table.concat({
			shape, folder, tostring(ni),
			fmt(e.p[1], 3) .. "," .. fmt(e.p[2], 3) .. "," .. fmt(e.p[3], 3),
			fmt(sx, 3) .. "," .. fmt(sy, 3) .. "," .. fmt(sz, 3),
			rot, tostring(ci), tostring(mi),
			fmt(e.t or 0, 3), if e.cc then "1" else "0", fmt(e.rf or 0, 3), extra, signTxt, propTxt,
		}, ";"))
	end
	local attrs = data.attrs or {}
	local out = {}
	table.insert(out, "--!strict")
	table.insert(out, "-- MapData_" .. id .. ": GENERADO por tools/gen_map_data.luau desde assets/blender/build_maps.py. No editar a mano.")
	table.insert(out, "-- " .. #lines .. " piezas. Formato descrito en MapBuilder.luau.")
	table.insert(out, "return {")
	table.insert(out, '\tId = "' .. id .. '",')
	local attrParts = {}
	local keys = {}
	for k in attrs do
		table.insert(keys, k)
	end
	table.sort(keys)
	for _, k in keys do
		local v = attrs[k]
		if type(v) == "string" then
			table.insert(attrParts, k .. ' = "' .. v .. '"')
		else
			table.insert(attrParts, k .. " = " .. tostring(v))
		end
	end
	table.insert(out, "\tAttrs = { " .. table.concat(attrParts, ", ") .. " },")
	local q = {}
	for _, n in names do
		table.insert(q, '"' .. n .. '"')
	end
	table.insert(out, "\tNames = { " .. table.concat(q, ", ") .. " },")
	q = {}
	for _, m in mats do
		table.insert(q, '"' .. m .. '"')
	end
	table.insert(out, "\tMaterials = { " .. table.concat(q, ", ") .. " },")
	q = {}
	for _, c in colors do
		table.insert(q, "{ " .. fmt(c[1], 3) .. ", " .. fmt(c[2], 3) .. ", " .. fmt(c[3], 3) .. " }")
	end
	table.insert(out, "\tColors = { " .. table.concat(q, ", ") .. " },")
	-- Roblox limita Script.Source a 200 000 caracteres: las piezas se reparten en fragmentos.
	-- El primero va en este módulo; el resto en MapPart_<Id>_<n> (cada uno devuelve un string).
	local LIMIT = 170000
	local chunks, cur, curLen = {}, {}, 0
	for _, ln in lines do
		if curLen + #ln + 1 > LIMIT and #cur > 0 then
			table.insert(chunks, table.concat(cur, "\n"))
			cur, curLen = {}, 0
		end
		table.insert(cur, ln)
		curLen += #ln + 1
	end
	table.insert(chunks, table.concat(cur, "\n"))
	if #chunks > 1 then
		table.insert(out, "\tMore = " .. (#chunks - 1) .. ", -- fragmentos extra: MapPart_" .. id .. "_2 … _" .. #chunks)
	end
	table.insert(out, "\tParts = [==[")
	table.insert(out, chunks[1])
	table.insert(out, "]==],")
	table.insert(out, "} :: any")
	local src = table.concat(out, "\n") .. "\n"
	local extraSrc = {}
	for i = 2, #chunks do
		extraSrc[i] = "--!strict\n-- MapPart_" .. id .. "_" .. i .. ": fragmento " .. i .. "/" .. #chunks .. " de MapData_" .. id .. " (GENERADO, no editar).\nreturn [==[\n" .. chunks[i] .. "\n]==]\n"
		assert(#extraSrc[i] < 199000, "fragmento demasiado grande")
	end
	assert(#src < 199000, "módulo principal demasiado grande")

	-- verificación: reconstruir y comparar con el JSON pieza a pieza
	local mod = luau.load(luau.compile(src), { debugName = "MapData_" .. id })()
	if mod.More then
		local all = { mod.Parts }
		for i = 2, mod.More + 1 do
			table.insert(all, (luau.load(luau.compile(extraSrc[i]))()))
		end
		mod.Parts = table.concat(all, "\n")
	end
	local built = MapBuilder.Build(mod)
	local list = {}
	for _, d in built:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(list, d)
		end
	end
	assert(#list == #data.parts, string.format("%s: %d piezas reconstruidas de %d", id, #list, #data.parts))
	-- emparejar por orden de creación: GetDescendants recorre por carpetas, así que comparamos por carpeta
	local byFolder = {}
	for _, e in data.parts do
		local f = if e.f == "Bounds" then "Bounds" elseif FOLDER[e.f] then e.f else "Geometry"
		byFolder[f] = byFolder[f] or {}
		table.insert(byFolder[f], e)
	end
	local maxPos, maxRot, worst = 0, 0, ""
	for f, es in byFolder do
		local parts = if f == "Bounds" then { built:FindFirstChild("Bounds") } else built:FindFirstChild(f):GetChildren()
		assert(#parts == #es, f .. ": cantidad distinta")
		for i, e in es do
			local p = parts[i]
			local r = e.r
			local ref = roblox.CFrame.new(e.p[1], e.p[2], e.p[3], r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8], r[9])
			maxPos = math.max(maxPos, (p.CFrame.Position - ref.Position).Magnitude)
			for _, axis in { "RightVector", "UpVector", "LookVector" } do
				local err = (p.CFrame[axis] - ref[axis]).Magnitude
				if err > maxRot then
					maxRot, worst = err, e.n .. " " .. table.concat(e.r, ",")
				end
			end
		end
	end
	assert(maxPos < 0.01 and maxRot < 1e-3, string.format("%s: error de reconstrucción pos %.4f rot %.5f (%s)", id, maxPos, maxRot, worst))
	for _, entry in fs.readDir("src/server") do
		if string.match(entry, "^MapPart_" .. id .. "_%d+%.luau$") then
			fs.removeFile("src/server/" .. entry)
		end
	end
	fs.writeFile("src/server/MapData_" .. id .. ".luau", src)
	for i = 2, #chunks do
		fs.writeFile("src/server/MapPart_" .. id .. "_" .. i .. ".luau", extraSrc[i])
	end
	print(string.format("[gen_map_data] %s: %d piezas, %d colores, %d materiales, %d KB (error máx. pos %.4f, giro %.5f)",
		id, #lines, #colors, #mats, math.floor(#src / 1024), maxPos, maxRot))
end
