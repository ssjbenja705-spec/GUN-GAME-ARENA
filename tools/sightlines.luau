--!nocheck
-- Líneas de visión (Lune): para cada mapa, desde una rejilla de puntos a la altura de los ojos lanza
-- 16 rayos horizontales contra las piezas sólidas y opacas alineadas a ejes y mide hasta dónde se ve
-- (límite: la caja Bounds). Solo usa piezas alineadas como obstáculo, así que la cifra es un máximo:
-- si aquí da <= 120, en el juego también. Uso: lune run tools/sightlines.luau [IdMapa]
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local process = require("@lune/process")

local benv = setmetatable({ Instance = roblox.Instance, Vector3 = roblox.Vector3, CFrame = roblox.CFrame, Color3 = roblox.Color3, Enum = roblox.Enum, UDim2 = roblox.UDim2 }, { __index = _G })
local MapBuilder = luau.load(luau.compile(fs.readFile("src/server/MapBuilder.luau")), { environment = benv, debugName = "MapBuilder" })()
local only = process.args[1]

local function axisAligned(cf)
	local function ok(v)
		local a = { math.abs(v.X), math.abs(v.Y), math.abs(v.Z) }
		table.sort(a)
		return a[3] > 0.9999
	end
	return ok(cf.RightVector) and ok(cf.UpVector)
end
local function aabb(p)
	local s, c = p.Size, p.CFrame
	local hx = math.abs(c.RightVector.X) * s.X + math.abs(c.UpVector.X) * s.Y + math.abs(c.LookVector.X) * s.Z
	local hy = math.abs(c.RightVector.Y) * s.X + math.abs(c.UpVector.Y) * s.Y + math.abs(c.LookVector.Y) * s.Z
	local hz = math.abs(c.RightVector.Z) * s.X + math.abs(c.UpVector.Z) * s.Y + math.abs(c.LookVector.Z) * s.Z
	local q = c.Position
	return { q.X - hx / 2, q.Y - hy / 2, q.Z - hz / 2, q.X + hx / 2, q.Y + hy / 2, q.Z + hz / 2 }
end

for _, entry in fs.readDir("src/server") do
	local id = string.match(entry, "^MapData_(.+)%.luau$")
	if id and (not only or only == id) then
		local data = luau.load(luau.compile(fs.readFile("src/server/" .. entry)))()
		if data.More then
			local all = { data.Parts }
			for i = 2, data.More + 1 do
				table.insert(all, (luau.load(luau.compile(fs.readFile("src/server/MapPart_" .. id .. "_" .. i .. ".luau")))()))
			end
			data.Parts = table.concat(all, "\n")
		end
		local m = MapBuilder.Build(data)
		local B = aabb(m.Bounds)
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
		local function ground(x, z, top)
			local best = nil
			for _, b in floors do
				if x >= b[1] and x <= b[4] and z >= b[3] and z <= b[6] and b[5] <= top and (not best or b[5] > best) and (b[5] - b[2]) < 40 then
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
		local step = 8
		local ky = m:GetAttribute("KillY") or -50
		local worst, worstAt, over, total = 0, nil, 0, 0
		local hot = {}
		local rows = {}
		local x = B[1] + step / 2
		while x < B[4] do
			local z = B[3] + step / 2
			while z < B[6] do
				local g = ground(x, z, 13)
				if g and g > ky then
					local o = { x = x, y = g + 5, z = z }
					-- descartar puntos dentro de un sólido
					local inside = false
					for _, b in floors do -- cualquier pieza con colisión (también las invisibles de borde)
						if o.x >= b[1] and o.x <= b[4] and o.y - 3 > b[2] and o.y - 3 < b[5] and o.z >= b[3] and o.z <= b[6] then
							inside = true
							break
						end
					end
					if not inside then
						for k = 0, 15 do
							local a = k * math.pi / 8
							local d = { x = math.cos(a), y = 0, z = math.sin(a) }
							-- distancia hasta salir de Bounds
							local tx = if d.x > 1e-9 then (B[4] - o.x) / d.x elseif d.x < -1e-9 then (B[1] - o.x) / d.x else math.huge
							local tz = if d.z > 1e-9 then (B[6] - o.z) / d.z elseif d.z < -1e-9 then (B[3] - o.z) / d.z else math.huge
							local t = cast(o, d, math.min(tx, tz))
							-- la vista útil termina en el último punto pisable (con suelo por encima de KillY)
							local seen, sAt = 0, 4
							while sAt <= t do
								local gx = ground(o.x + d.x * sAt, o.z + d.z * sAt, o.y + 2)
								if gx and gx > ky then
									seen = sAt
								end
								sAt += 4
							end
							t = seen
							total += 1
							if t > 120 then
								over += 1
								if k % 4 == 0 then
									local key2 = if k % 8 == 0 then string.format("fila z=%.0f (eje X)", o.z) else string.format("columna x=%.0f (eje Z)", o.x)
									rows[key2] = rows[key2] or { 0, math.huge, -math.huge }
									local r = rows[key2]
									r[1] += 1
									local along = if k % 8 == 0 then o.x else o.z
									r[2] = math.min(r[2], along)
									r[3] = math.max(r[3], along)
								end
								local key = string.format("x%.0f z%.0f dir%d len%.0f", math.floor(o.x / 24) * 24, math.floor(o.z / 24) * 24, k * 22.5, math.floor(t / 20) * 20)
								hot[key] = (hot[key] or 0) + 1
							end
							if t > worst then
								worst, worstAt = t, string.format("(%.0f, %.0f, %.0f) dir %d°", o.x, o.y, o.z, k * 22.5)
							end
						end
					end
				end
				z += step
			end
			x += step
		end
		if process.env.GG_ROWS then
			local rl = {}
			for k2, v in rows do
				table.insert(rl, { k2, v })
			end
			table.sort(rl, function(a, b)
				return a[2][1] > b[2][1]
			end)
			for i2 = 1, math.min(14, #rl) do
				print(string.format("    %s: %d rayos, desde %.0f a %.0f", rl[i2][1], rl[i2][2][1], rl[i2][2][2], rl[i2][2][3]))
			end
			hot = {}
		end
		local hl = {}
		for k2, v in hot do
			table.insert(hl, { k2, v })
		end
		table.sort(hl, function(a, b)
			return a[2] > b[2]
		end)
		for i2 = 1, math.min(25, #hl) do
			print("   ", hl[i2][1], hl[i2][2])
		end
		print(string.format("%s: Bounds %.0f×%.0f studs · rayos %d · >120 studs: %d (%.1f %%) · máximo %.0f en %s", id, B[4] - B[1], B[6] - B[3], total, over, 100 * over / math.max(total, 1), worst, tostring(worstAt)))
	end
end
