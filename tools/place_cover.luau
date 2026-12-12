--!nocheck
-- place_cover.luau (Lune): propone dónde poner cobertura para cortar las líneas de visión largas (> 120 studs).
-- Mismo muestreo que tools/sightlines.luau. Elige con un algoritmo voraz pilas de cajas de 9,2 × 4,6 × 9 studs
-- sobre suelo plano, con 7 studs libres alrededor (pasillos >= 7 a cada lado) y lejos de las apariciones.
-- Escribe assets/blender/cover/<Id>.json, que lee detail.cover_from_json al construir el mapa en Blender.
-- Uso: lune run tools/place_cover.luau <Id> [máx. piezas]
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local process = require("@lune/process")
local serde = require("@lune/serde")

local benv = setmetatable({ Instance = roblox.Instance, Vector3 = roblox.Vector3, CFrame = roblox.CFrame, Color3 = roblox.Color3, Enum = roblox.Enum, UDim2 = roblox.UDim2 }, { __index = _G })
local MapBuilder = luau.load(luau.compile(fs.readFile("src/server/MapBuilder.luau")), { environment = benv, debugName = "MapBuilder" })()
local id = assert(process.args[1], "falta el Id del mapa")
local MAXN = tonumber(process.args[2]) or 16
local LONG, CAP, MARGIN, HGT = 120, 13, 6, 9
local FW, FD = 9.2, 4.6

local function aabb(p)
	local s, c = p.Size, p.CFrame
	local hx = math.abs(c.RightVector.X) * s.X + math.abs(c.UpVector.X) * s.Y + math.abs(c.LookVector.X) * s.Z
	local hy = math.abs(c.RightVector.Y) * s.X + math.abs(c.UpVector.Y) * s.Y + math.abs(c.LookVector.Y) * s.Z
	local hz = math.abs(c.RightVector.Z) * s.X + math.abs(c.UpVector.Z) * s.Y + math.abs(c.LookVector.Z) * s.Z
	local q = c.Position
	return { q.X - hx / 2, q.Y - hy / 2, q.Z - hz / 2, q.X + hx / 2, q.Y + hy / 2, q.Z + hz / 2 }
end
local function axisAligned(cf)
	local function ok(v)
		local a = { math.abs(v.X), math.abs(v.Y), math.abs(v.Z) }
		table.sort(a)
		return a[3] > 0.9999
	end
	return ok(cf.RightVector) and ok(cf.UpVector)
end

local data = luau.load(luau.compile(fs.readFile("src/server/MapData_" .. id .. ".luau")))()
if data.More then
	local all = { data.Parts }
	for i = 2, data.More + 1 do
		table.insert(all, (luau.load(luau.compile(fs.readFile("src/server/MapPart_" .. id .. "_" .. i .. ".luau")))()))
	end
	data.Parts = table.concat(all, "\n")
end
local m = MapBuilder.Build(data)
local B = aabb(m.Bounds)
local ky = m:GetAttribute("KillY") or -50
local solids, floors = {}, {}
for _, p in m.Geometry:GetDescendants() do
	if p:IsA("BasePart") and p.CanCollide then
		local b = aabb(p)
		table.insert(floors, b)
		if p.Transparency < 0.5 and axisAligned(p.CFrame) and (b[5] - b[2]) > 2 then
			table.insert(solids, b)
		end
	end
end
local spawns = {}
for _, s in m.Spawns:GetChildren() do
	if s:IsA("BasePart") then
		table.insert(spawns, s.CFrame.Position)
	end
end
local function ground(x, z, top)
	local best = nil
	for _, b in floors do
		if x >= b[1] and x <= b[4] and z >= b[3] and z <= b[6] and b[5] <= top and (b[5] - b[2]) < 40 and (not best or b[5] > best) then
			best = b[5]
		end
	end
	return best
end
local function cast(o, d, maxT)
	local tmin = maxT
	for _, b in solids do
		local t0, t1 = 0, tmin
		local okk = true
		for ax = 1, 3 do
			local oc = if ax == 1 then o.x elseif ax == 2 then o.y else o.z
			local dc = if ax == 1 then d.x elseif ax == 2 then d.y else d.z
			local lo, hi = b[ax], b[ax + 3]
			if math.abs(dc) < 1e-9 then
				if oc < lo or oc > hi then
					okk = false
					break
				end
			else
				local ta, tb = (lo - oc) / dc, (hi - oc) / dc
				if ta > tb then
					ta, tb = tb, ta
				end
				if ta > t0 then t0 = ta end
				if tb < t1 then t1 = tb end
				if t0 > t1 then
					okk = false
					break
				end
			end
		end
		if okk and t0 < tmin and t0 > 0.05 then
			tmin = t0
		end
	end
	return tmin
end

-- 1) rayos largos
local rays = {}
local step = 8
local x = B[1] + step / 2
while x < B[4] do
	local z = B[3] + step / 2
	while z < B[6] do
		local g = ground(x, z, CAP)
		if g and g > ky then
			local o = { x = x, y = g + 5, z = z }
			local inside = false
			for _, b in floors do
				if o.x >= b[1] and o.x <= b[4] and o.y - 3 > b[2] and o.y - 3 < b[5] and o.z >= b[3] and o.z <= b[6] then
					inside = true
					break
				end
			end
			if not inside then
				for k = 0, 15 do
					local a = k * math.pi / 8
					local d = { x = math.cos(a), y = 0, z = math.sin(a) }
					local tx = if d.x > 1e-9 then (B[4] - o.x) / d.x elseif d.x < -1e-9 then (B[1] - o.x) / d.x else math.huge
					local tz = if d.z > 1e-9 then (B[6] - o.z) / d.z elseif d.z < -1e-9 then (B[3] - o.z) / d.z else math.huge
					local t = cast(o, d, math.min(tx, tz))
					local seen, sAt = 0, 4
					while sAt <= t do
						local gx = ground(o.x + d.x * sAt, o.z + d.z * sAt, o.y + 2)
						if gx and gx > ky then
							seen = sAt
						end
						sAt += 4
					end
					if seen > LONG then
						table.insert(rays, { o = o, d = d, t = seen })
					end
				end
			end
		end
		z += step
	end
	x += step
end
print(string.format("%s: %d rayos largos", id, #rays))

-- 2) candidatos válidos
local function overlaps(b, x0, y0, z0, x1, y1, z1)
	return b[1] < x1 and b[4] > x0 and b[2] < y1 and b[5] > y0 and b[3] < z1 and b[6] > z0
end
local cands = {}
local cx = B[1] + 12
while cx < B[4] - 12 do
	local cz = B[3] + 12
	while cz < B[6] - 12 do
		local g = ground(cx, cz, CAP)
		if g and g > ky then
			for yaw = 0, 90, 90 do
				local hx, hz = (if yaw == 0 then FW else FD) / 2, (if yaw == 0 then FD else FW) / 2
				local ok = true
				for _, s in spawns do
					if math.abs(s.X - cx) < hx + 12 and math.abs(s.Z - cz) < hz + 12 then
						ok = false
						break
					end
				end
				local X0, X1, Z0, Z1 = cx - hx - MARGIN, cx + hx + MARGIN, cz - hz - MARGIN, cz + hz + MARGIN
				if ok then
					for _, b in floors do
						if overlaps(b, X0, g + 0.3, Z0, X1, g + HGT + 2, Z1) then
							ok = false
							break
						end
					end
				end
				if ok then -- suelo plano y continuo bajo todo el área
					local sx = X0
					while ok and sx <= X1 do
						local sz = Z0
						while sz <= Z1 do
							local gg = ground(sx, sz, g + 0.5)
							if not gg or math.abs(gg - g) > 1.0 then
								ok = false
								break
							end
							sz += 3
						end
						sx += 3
					end
				end
				if ok then
					local box = { cx - hx, g, cz - hz, cx + hx, g + HGT, cz + hz }
					local hits = {}
					for i, r in rays do
						if r.o.y > g + 0.5 and r.o.y < g + HGT then
							-- intersección 2D del rayo con la huella
							local t0, t1 = 0, r.t
							local okk = true
							for _, ax in { { "x", 1 }, { "z", 3 } } do
								local oc, dc = r.o[ax[1]], r.d[ax[1]]
								local lo, hi = box[ax[2]], box[ax[2] + 3]
								if math.abs(dc) < 1e-9 then
									if oc < lo or oc > hi then
										okk = false
										break
									end
								else
									local ta, tb = (lo - oc) / dc, (hi - oc) / dc
									if ta > tb then
										ta, tb = tb, ta
									end
									t0, t1 = math.max(t0, ta), math.min(t1, tb)
									if t0 > t1 then
										okk = false
										break
									end
								end
							end
							if okk and t0 > 6 and t0 < r.t - 6 then
								table.insert(hits, i)
							end
						end
					end
					if #hits > 0 then
						table.insert(cands, { x = cx, z = cz, g = g, yaw = yaw, area = { X0, Z0, X1, Z1 }, hits = hits })
					end
				end
			end
		end
		cz += 4
	end
	cx += 4
end
print(string.format("%s: %d candidatos válidos", id, #cands))

-- 3) voraz
local done, picked = {}, {}
for _ = 1, MAXN do
	local best, bestN = nil, 0
	for _, c in cands do
		if not c.used then
			local n = 0
			for _, i in c.hits do
				if not done[i] then
					n += 1
				end
			end
			if n > bestN then
				best, bestN = c, n
			end
		end
	end
	if not best or bestN < 6 then
		break
	end
	for _, i in best.hits do
		done[i] = true
	end
	table.insert(picked, { x = best.x, z = best.z, g = best.g, yaw = best.yaw })
	print(string.format("  cobertura en (%.0f, %.1f, %.0f) giro %d: corta %d rayos", best.x, best.g, best.z, best.yaw, bestN))
	-- separación: nada a menos de 2·MARGIN de otra pieza
	for _, c in cands do
		local a, b = c.area, best.area
		if a[1] < b[3] + MARGIN and a[3] > b[1] - MARGIN and a[2] < b[4] + MARGIN and a[4] > b[2] - MARGIN then
			c.used = true
		end
	end
end
local cut = 0
for _ in done do
	cut += 1
end
print(string.format("%s: %d piezas, cortan %d de %d rayos largos", id, #picked, cut, #rays))
fs.writeDir("assets/blender/cover")
local path = "assets/blender/cover/" .. id .. ".json"
local all = if fs.isFile(path) then serde.decode("json", fs.readFile(path)) else {}
for _, c in picked do -- se añaden a las ya construidas (el mapa medido ya las incluye)
	table.insert(all, c)
end
fs.writeFile(path, serde.encode("json", all, true))
