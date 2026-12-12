--!nocheck
-- Auditoría de mapas (Lune): reconstruye cada MapData con MapBuilder y lista problemas.
-- Uso: lune run tools/audit_maps.luau   (sale con código 1 si hay errores graves)
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local process = require("@lune/process")

local benv = setmetatable({ Instance = roblox.Instance, Vector3 = roblox.Vector3, CFrame = roblox.CFrame, Color3 = roblox.Color3, Enum = roblox.Enum, UDim2 = roblox.UDim2 }, { __index = _G })
local MapBuilder = luau.load(luau.compile(fs.readFile("src/server/MapBuilder.luau")), { environment = benv, debugName = "MapBuilder" })()

local function axisAligned(cf)
	local r = cf.RightVector
	local u = cf.UpVector
	local function ok(v)
		local a = { math.abs(v.X), math.abs(v.Y), math.abs(v.Z) }
		table.sort(a)
		return a[3] > 0.9999
	end
	return ok(r) and ok(u)
end

local function aabb(p)
	local s, c = p.Size, p.CFrame
	
	local hx = math.abs(c.RightVector.X) * s.X + math.abs(c.UpVector.X) * s.Y + math.abs(c.LookVector.X) * s.Z
	local hy = math.abs(c.RightVector.Y) * s.X + math.abs(c.UpVector.Y) * s.Y + math.abs(c.LookVector.Y) * s.Z
	local hz = math.abs(c.RightVector.Z) * s.X + math.abs(c.UpVector.Z) * s.Y + math.abs(c.LookVector.Z) * s.Z
	local pos = c.Position
	return { pos.X - hx / 2, pos.Y - hy / 2, pos.Z - hz / 2 }, { pos.X + hx / 2, pos.Y + hy / 2, pos.Z + hz / 2 }
end

local FIX = table.find(process.args, "--fix") ~= nil
local fixesPath = "src/server/MapFixes.luau"
local current = {}
if fs.isFile(fixesPath) then
	current = luau.load(luau.compile(fs.readFile(fixesPath)))()
end
local newFixes = {}
local totalBad = 0
local report = {}
local function out(s)
	print(s)
	table.insert(report, s)
end

for _, entry in fs.readDir("src/server") do
	local id = string.match(entry, "^MapData_(.+)%.luau$")
	if id then
		local data = luau.load(luau.compile(fs.readFile("src/server/" .. entry)))()
		if data.More then
			local all = { data.Parts }
			for i = 2, data.More + 1 do
				table.insert(all, (luau.load(luau.compile(fs.readFile("src/server/MapPart_" .. id .. "_" .. i .. ".luau")))()))
			end
			data.Parts = table.concat(all, "\n")
		end
		data.Audit = true
		data.Inflate = current[id]
		local m = MapBuilder.Build(data)
		local fixSet = {} -- índice -> escalones
		for v in string.gmatch(current[id] or "", "%d+") do
			fixSet[tonumber(v)] = (fixSet[tonumber(v)] or 0) + 1
		end
		local added = {}
		local belowNames = {}
		local killY = m:GetAttribute("KillY") or -50
		local parts = {}
		for _, d in m:GetDescendants() do
			if d:IsA("BasePart") then
				table.insert(parts, d)
			end
		end
		local unanchored, below, decoQuery, zf = 0, 0, 0, 0
		local zfList = {}
		-- caras coplanares solapadas entre piezas visibles alineadas a ejes
		local buckets = {}
		for i, p in parts do
			if not p.Anchored then
				unanchored += 1
			end
			local lo, hi = aabb(p)
			if hi[2] < killY then
				below += 1
				belowNames[p.Name] = (belowNames[p.Name] or 0) + 1
			end
			if not p.CanCollide and p.CanQuery and p.Transparency < 0.99 then
				decoQuery += 1
			end
			if p.Transparency < 0.5 and axisAligned(p.CFrame) and p.Parent and p.Parent.Name ~= "Spawns" and p.Name ~= "Bounds" then
				for ax = 1, 3 do
					for side = 0, 1 do
						local v = if side == 0 then lo[ax] else hi[ax]
						local key = ax .. ":" .. math.floor(v * 200 + 0.5)
						local b = buckets[key]
						if not b then
							b = {}
							buckets[key] = b
						end
						table.insert(b, { i = i, lo = lo, hi = hi, side = side })
					end
				end
			end
		end
		local seen = {}
		for key, b in buckets do
			local ax = tonumber(string.sub(key, 1, 1))
			local o1, o2 = (ax % 3) + 1, ((ax + 1) % 3) + 1
			for a = 1, #b do
				for c = a + 1, #b do
					local A, B = b[a], b[c]
					-- misma dirección de cara = dos superficies que se pintan una encima de otra
					if A.i ~= B.i and A.side == B.side then
						local w1 = math.min(A.hi[o1], B.hi[o1]) - math.max(A.lo[o1], B.lo[o1])
						local w2 = math.min(A.hi[o2], B.hi[o2]) - math.max(A.lo[o2], B.lo[o2])
						if w1 > 0.05 and w2 > 0.05 then
							local pk = math.min(A.i, B.i) .. "-" .. math.max(A.i, B.i) .. ":" .. ax
							if not seen[pk] then
								seen[pk] = true
								local pa, pb = parts[A.i], parts[B.i]
								if pa.Color ~= pb.Color or pa.Material ~= pb.Material then
									local va = pa.Size.X * pa.Size.Y * pa.Size.Z
									local vb = pb.Size.X * pb.Size.Y * pb.Size.Z
									local small = if va <= vb then pa else pb
									added[small:GetAttribute("GGi")] = true
									zf += 1
									if #zfList < 8 then
										local pos = pa.CFrame.Position
										table.insert(zfList, string.format("    %s / %s en (%.0f, %.0f, %.0f)", pa.Name, pb.Name, pos.X, pos.Y, pos.Z))
									end
								end
							end
						end
					end
				end
			end
		end
		out(string.format("%s: %d piezas · sin anclar %d · bajo KillY %d · decoración consultable %d · caras coplanares de distinto color %d", id, #parts, unanchored, below, decoQuery, zf))
		for _, l in zfList do
			out(l)
		end
		if below > 0 then
			local t = {}
			for k, v in belowNames do
				table.insert(t, k .. "×" .. v)
			end
			out("    bajo KillY: " .. table.concat(t, ", "))
		end
		for k in added do
			fixSet[k] = (fixSet[k] or 0) + 1
		end
		local idx = {}
		for k, c in fixSet do
			for _ = 1, math.min(c, 4) do
				table.insert(idx, k)
			end
		end
		table.sort(idx)
		newFixes[id] = table.concat(idx, ",")
		totalBad += unanchored
	end
end
if FIX then
	local lines = { "--!strict", "-- MapFixes: GENERADO por tools/audit_maps.luau --fix. Piezas (índice de línea de MapData) que", "-- crecen 0,02 studs para no parpadear contra otra cara del mismo plano.", "return {" }
	local ids = {}
	for id in newFixes do
		table.insert(ids, id)
	end
	table.sort(ids)
	for _, id in ids do
		table.insert(lines, string.format("\t%s = \"%s\",", id, newFixes[id]))
	end
	table.insert(lines, "}")
	fs.writeFile(fixesPath, table.concat(lines, "\n") .. "\n")
	print("MapFixes.luau escrito")
end
fs.writeFile("docs/auditoria_mapas.txt", table.concat(report, "\n") .. "\n")
if totalBad > 0 then
	process.exit(1)
end
