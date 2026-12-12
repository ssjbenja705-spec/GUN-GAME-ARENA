--!nocheck
-- build_assets.luau (Lune): convierte lo exportado por Blender en modelos de Roblox.
--   build/blender/maps.json    → build/Maps.rbxm, build/MapPreviews.rbxm, build/Lobby.rbxm
--   build/blender/weapons.json → build/Weapons.rbxm
-- Uso: lune run tools/build_assets.luau

local fs = require("@lune/fs")
local serde = require("@lune/serde")
local roblox = require("@lune/roblox")
local Instance, Vector3, CFrame, Color3, Enum = roblox.Instance, roblox.Vector3, roblox.CFrame, roblox.Color3, roblox.Enum

local function makePart(e)
	local cls = if e.s == "Wedge" then "WedgePart" else "Part"
	local p = Instance.new(cls)
	p.Name = e.n
	if e.s == "Cylinder" then
		p.Shape = Enum.PartType.Cylinder
	elseif e.s == "Ball" then
		p.Shape = Enum.PartType.Ball
	end
	local z = e.z
	local size = Vector3.new(math.max(z[1], 0.05), math.max(z[2], 0.05), math.max(z[3], 0.05))
	if e.s == "Ball" then
		local d = math.max(z[1], z[2], z[3])
		size = Vector3.new(d, d, d)
	end
	p.Size = size
	local r = e.r
	p.CFrame = CFrame.new(e.p[1], e.p[2], e.p[3], r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8], r[9])
	p.Color = Color3.new(e.c[1], e.c[2], e.c[3])
	local ok = pcall(function()
		p.Material = Enum.Material[e.m]
	end)
	if not ok then
		error("Material inválido en Blender: " .. tostring(e.m))
	end
	p.Transparency = e.t or 0
	p.Reflectance = e.rf or 0
	p.Anchored = true
	p.CanCollide = e.cc
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if not e.cc and (e.t or 0) >= 0.99 then
		p.CanQuery = false
		p.CanTouch = false
	end
	if e.light then
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		local l = Instance.new("PointLight")
		l.Range = e.lrange or 16
		l.Brightness = e.lbright or 1
		l.Color = Color3.new(e.c[1], e.c[2], e.c[3])
		l.Shadows = false
		l.Parent = p
	end
	if e.sign then
		local sg = Instance.new("SurfaceGui")
		sg.Face = Enum.NormalId.Back
		sg.PixelsPerStud = 40
		sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		if e.signglow then
			sg.LightInfluence = 0
			sg.Brightness = 2
		end
		local t = Instance.new("TextLabel")
		t.BackgroundTransparency = 1
		t.Size = roblox.UDim2.fromScale(1, 1)
		t.Text = e.sign
		t.TextScaled = true
		t.FontFace = roblox.Font.fromEnum(Enum.Font.GothamBlack)
		local h = (e.signcolor or "#ffffff"):gsub("#", "")
		t.TextColor3 = Color3.fromRGB(tonumber(h:sub(1, 2), 16), tonumber(h:sub(3, 4), 16), tonumber(h:sub(5, 6), 16))
		t.Parent = sg
		sg.Parent = p
	end
	return p
end

local function folder(name, parent)
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

local mapsData = serde.decode("json", fs.readFile("build/blender/maps.json"))
local weaponsData = serde.decode("json", fs.readFile("build/blender/weapons.json"))

---------------------------------------------------------------- mapas
local mapsRoot = folder("Maps")
local previews = folder("MapPreviews")
local report = {}
for _, id in { "MareaNegra", "Prueba59", "Frontera", "Mirador" } do
	local data = mapsData[id]
	assert(data, "Falta el mapa " .. id .. " en maps.json")
	local m = Instance.new("Model")
	m.Name = id
	local folders = {}
	for _, n in { "Geometry", "Spawns", "Lights", "Water" } do
		folders[n] = folder(n, m)
	end
	local pm = Instance.new("Model")
	pm.Name = id
	local spawns, partsN = 0, 0
	for _, e in data.parts do
		local p = makePart(e)
		partsN += 1
		if e.f == "Bounds" then
			p.Name = "Bounds"
			p.Parent = m
		elseif e.f == "Spawns" then
			p.Name = "Spawn"
			spawns += 1
			p.Parent = folders.Spawns
		else
			p.Parent = folders[e.f] or folders.Geometry
			if e.f == "Water" then
				p.CanQuery = false
				p.CanTouch = false
			end
			-- vista previa ligera: solo piezas grandes y visibles
			local big = math.max(e.z[1], e.z[2], e.z[3])
			if e.f ~= "Lights" and big >= 4 and big < 300 and (e.t or 0) < 0.9 then
				local q = Instance.new(if e.s == "Wedge" then "WedgePart" else "Part")
				if e.s ~= "Wedge" then
					q.Shape = p.Shape
				end
				q.Size = p.Size
				q.CFrame = p.CFrame
				q.Color = p.Color
				q.Material = p.Material
				q.Transparency = p.Transparency
				q.Anchored = true
				q.Parent = pm
			end
		end
	end
	for k, v in data.attrs or {} do
		m:SetAttribute(k, v)
	end
	assert(m:FindFirstChild("Bounds"), id .. ": falta Bounds")
	assert(spawns >= 8, id .. ": pocos puntos de aparición (" .. spawns .. ")")
	m:SetAttribute("PartCount", #m:GetDescendants())
	m.Parent = mapsRoot
	pm.Parent = previews
	table.insert(report, string.format("%s: %d piezas, %d apariciones, vista previa %d", id, partsN, spawns, #pm:GetChildren()))
end
fs.writeFile("build/Maps.rbxm", roblox.serializeModel({ mapsRoot }))
fs.writeFile("build/MapPreviews.rbxm", roblox.serializeModel({ previews }))

---------------------------------------------------------------- armas
local weaponsRoot = folder("Weapons")
local weaponModels = {}
for id, data in weaponsData do
	local m = Instance.new("Model")
	m.Name = id
	local grip
	local muzzle
	for _, e in data.parts do
		local p = makePart(e)
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Massless = true
		p.CastShadow = false
		if e.f == "Attach" then
			muzzle = p
		else
			p.Parent = m
			if p.Name == "Grip" then
				grip = p
			end
		end
	end
	assert(grip, id .. ": falta Grip")
	assert(muzzle, id .. ": falta Muzzle")
	local att = Instance.new("Attachment")
	att.Name = "Muzzle"
	att.CFrame = grip.CFrame:Inverse() * muzzle.CFrame
	att.Parent = grip
	m.PrimaryPart = grip
	for k, v in data.attrs or {} do
		m:SetAttribute(k, v)
	end
	m.Parent = weaponsRoot
	weaponModels[id] = m
end
fs.writeFile("build/Weapons.rbxm", roblox.serializeModel({ weaponsRoot }))
table.insert(report, "Armas: " .. #weaponsRoot:GetChildren())

---------------------------------------------------------------- escenario del menú
local lobby = Instance.new("Model")
lobby.Name = "LobbyPresentation"
local lg = folder("Geometry", lobby)
local displays = {}
for _, e in mapsData.Lobby.parts do
	local p = makePart(e)
	if e.f == "Focus" then
		p.Transparency = 1
		p.CanCollide = false
		p.CanQuery = false
		if p.Name:sub(1, 7) == "Display" then
			table.insert(displays, p)
		end
	end
	p.Parent = if e.f == "Focus" then lobby else lg
end
-- equipamiento real expuesto en los pedestales (ampliado ×2.4)
local featured = { "Centinela", "Halcon", "Cuchillos" }
table.sort(displays, function(a, b)
	return a.Name < b.Name
end)
for i, d in displays do
	local src = weaponModels[featured[i]]
	if src then
		local scale = 2.4
		local gripCF = src.PrimaryPart.CFrame
		local base = d.CFrame * CFrame.Angles(0, math.rad(25 + i * 40), 0)
		local mm = Instance.new("Model")
		mm.Name = "Display_" .. featured[i]
		for _, p in src:GetChildren() do
			if p:IsA("BasePart") then
				local q = p:Clone()
				q:ClearAllChildren()
				local rel = gripCF:Inverse() * p.CFrame
				q.Size = p.Size * scale
				q.CFrame = base * CFrame.new(rel.Position * scale) * rel.Rotation
				q.Anchored = true
				q.Parent = mm
			end
		end
		mm.Parent = lobby
	end
end
fs.writeFile("build/Lobby.rbxm", roblox.serializeModel({ lobby }))

for _, line in report do
	print("[build_assets] " .. line)
end
print("[build_assets] OK")
