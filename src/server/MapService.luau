--!strict
-- MapService: carga/descarga del mapa activo, validación de elementos, iluminación propia
-- y límites del escenario. Solo existe un mapa cargado a la vez (ahorra memoria en móviles).
-- Estructura esperada (generada por tools/build_assets.luau desde Blender):
--   ServerStorage.Maps.<Id> (Model) { Geometry, Spawns (Parts "Spawn"), Bounds (Part), Lights?, Water? }

local ServerStorage = game:GetService("ServerStorage")
local Lighting = game:GetService("Lighting")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("GunGame"):WaitForChild("Shared")
local MapConfig = require(Shared.MapConfig)
local GameConfig = require(Shared.GameConfig)
local SkinData = require(Shared.MapSkinData)
local InsertService = game:GetService("InsertService")
local MapBuilder = require(script.Parent:WaitForChild("MapBuilder"))

local MapService = {}
local ctx: any

local active: Model? = nil
local activeId: string? = nil
local spawns: { BasePart } = {}
local boundsCF: CFrame = CFrame.new()
local boundsSize: Vector3 = Vector3.new(2048, 2048, 2048)
local killY = -50

local function container(): Instance
	return workspace:WaitForChild("ActiveMap")
end

------------------------------------------------------------------ piel detallada (mallas de Blender)
-- GameConfig.MapSkins[id] = modelo subido con las mallas; MapSkinData[id] = dónde va cada una y qué
-- piezas de colisión se ocultan. Las mallas se cargan una vez por servidor.
local skinCache: { [string]: { [string]: MeshPart } } = {}

local function skinMeshes(id: string): { [string]: MeshPart }?
	if skinCache[id] then
		return skinCache[id]
	end
	local assetId = (GameConfig.MapSkins :: any)[id]
	if not assetId or assetId <= 0 then
		return nil
	end
	local ok, model = pcall(function()
		return InsertService:LoadAsset(assetId)
	end)
	if not ok or not model then
		warn("[GunGame] No se pudo cargar la piel del mapa", id, model)
		return nil
	end
	local t: { [string]: MeshPart } = {}
	for _, d in model:GetDescendants() do
		if d:IsA("MeshPart") then
			t[d.Name] = d
		end
	end
	skinCache[id] = t
	return t
end

local function applySkin(id: string, m: Model)
	local data = SkinData[id]
	local meshes = data and skinMeshes(id)
	if not data or not meshes then
		return
	end
	-- piezas de la piel que el mapa reconstruido ya no usa (p. ej. cantos de cubiertas antiguas)
	local skip: { [string]: boolean } = {}
	for name in string.gmatch((m:GetAttribute("SkinSkip") :: string?) or "", "[^,]+") do
		skip[name] = true
	end
	local folder = Instance.new("Folder")
	folder.Name = "Skin"
	local n = 0
	for _, p in data.Pieces do
		local src = not skip[p.Name] and meshes[p.Name]
		if src then
			local mp = src:Clone()
			mp.Size = Vector3.new(p.Size[1], p.Size[2], p.Size[3])
			-- el importador FBX de Roblox deja la malla girada 180° (proa↔popa); las piezas son simétricas
			-- respecto a la crujía, así que basta con girarlas sobre el eje vertical
			mp.CFrame = CFrame.new(p.Center[1], p.Center[2], p.Center[3]) * CFrame.Angles(0, math.pi, 0)
			mp.Color = Color3.new(p.Color[1], p.Color[2], p.Color[3])
			mp.Material = (Enum.Material :: any)[p.Material] or Enum.Material.SmoothPlastic
			mp.Transparency = p.Transparency
			mp.Anchored = true
			mp.CanCollide = p.Collide
			mp.CanQuery = p.Collide
			mp.CanTouch = false
			mp:ClearAllChildren()
			mp.Parent = folder
			n += 1
		end
	end
	local hide = {}
	for _, name in data.Hide do
		hide[name] = true
	end
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") and hide[d.Name] then
			d.Transparency = 1
		end
	end
	folder.Parent = m
	print(string.format("[GunGame] Piel del mapa %s: %d mallas", id, n))
end

------------------------------------------------------------------ objetos detallados (GGProps)
-- ServerStorage.GGProps = modelo importado de build/blender/props/GGProps.glb con el importador 3D.
-- Cada tipo de objeto <Tipo> trae mallas <Tipo>_Main/_Paint/_Glass/_Neon y tres cubitos de referencia
-- <Tipo>_O/_X/_U (origen, +X y arriba del objeto en Blender) que dan su orientación y escala reales tras
-- la importación. En el mapa, cada objeto es un grupo de piezas con el atributo GGProp = n y un marcador
-- (GGPropKind) con su posición, giro, escala y color de pintura. Las mallas se colocan sobre el marcador;
-- las piezas de bloques se vuelven invisibles pero conservan la colisión y los impactos.
type PropTemplate = { Frame: CFrame, Unit: number, Meshes: { { Part: BasePart, Rel: CFrame, Suffix: string } } }
local propTemplates: { [string]: PropTemplate }? = nil
local scanProps: (root: Instance) -> { [string]: PropTemplate }

local function loadPropTemplates(): { [string]: PropTemplate }
	if propTemplates then
		return propTemplates
	end
	local t: { [string]: PropTemplate } = {}
	propTemplates = t
	-- GGProps (Blender, texturas horneadas) y GGPropsSculta (geometría real hecha con Sculta, sin
	-- texturas). Si un tipo existe en los dos, gana la versión de Sculta entera (no se mezclan piezas).
	for _, rootName in { "GGProps", "GGPropsSculta" } do
		local root = ServerStorage:FindFirstChild(rootName)
		if root then
			for kind, tpl in scanProps(root) do
				t[kind] = tpl
			end
		end
	end
	return t
end

-- piezas de Sculta: el sufijo dice el material (no traen SurfaceAppearance)
local SUFFIX_LOOK: { [string]: { Enum.Material | Color3 } } = {
	Iron = { Enum.Material.Metal, Color3.fromRGB(38, 40, 44) },
	Brass = { Enum.Material.Metal, Color3.fromRGB(176, 136, 66) },
	Wood = { Enum.Material.WoodPlanks, Color3.fromRGB(128, 90, 56) },
	Steel = { Enum.Material.DiamondPlate, Color3.fromRGB(78, 80, 84) },
	Produce = { Enum.Material.SmoothPlastic, Color3.fromRGB(232, 128, 44) },
	-- pieles de edificios (assets/blender/sculta_skin.py)
	Trim = { Enum.Material.Concrete, Color3.fromRGB(238, 230, 214) },
	Stone = { Enum.Material.Cobblestone, Color3.fromRGB(150, 138, 120) },
	Shutter = { Enum.Material.WoodPlanks, Color3.fromRGB(63, 106, 74) },
	Roof = { Enum.Material.ClayRoofTiles, Color3.fromRGB(160, 78, 52) },
}
local SUFFIXES = { "Main", "Paint", "Glass", "Neon", "Iron", "Brass", "Wood", "Steel", "Produce", "Trim", "Stone", "Shutter", "Roof" }

scanProps = function(root: Instance): { [string]: PropTemplate }
	local t: { [string]: PropTemplate } = {}
	local byName: { [string]: BasePart } = {}
	for _, d in root:GetDescendants() do
		if d:IsA("BasePart") then
			byName[d.Name] = d
		end
	end
	for name, o in byName do
		local kind = string.match(name, "^(.+)_O$")
		local x, u = kind and byName[kind .. "_X"], kind and byName[kind .. "_U"]
		if kind and x and u then
			local dx, du = x.Position - o.Position, u.Position - o.Position
			local frame = CFrame.fromMatrix(o.Position, dx.Unit, du.Unit)
			local tpl: PropTemplate = { Frame = frame, Unit = dx.Magnitude, Meshes = {} }
			for _, suffix in SUFFIXES do
				local mp = byName[kind .. "_" .. suffix]
				if mp then
					table.insert(tpl.Meshes, { Part = mp, Rel = frame:ToObjectSpace(mp.CFrame), Suffix = suffix })
				end
			end
			if #tpl.Meshes > 0 then
				t[kind] = tpl
			end
		end
	end
	return t
end

local function applyProps(m: Model): number
	local templates = loadPropTemplates()
	if next(templates) == nil then
		return 0
	end
	local markers: { [number]: BasePart } = {}
	local groups: { [number]: { BasePart } } = {}
	for _, d in m:GetDescendants() do
		local n = d:IsA("BasePart") and d:GetAttribute("GGProp")
		if type(n) == "number" then
			if d:GetAttribute("GGPropKind") then
				markers[n] = d :: BasePart
			else
				groups[n] = groups[n] or {}
				table.insert(groups[n], d :: BasePart)
			end
		end
	end
	local folder = Instance.new("Folder")
	folder.Name = "Props"
	local placed = 0
	for n, mk in markers do
		local tpl = templates[mk:GetAttribute("GGPropKind") :: string]
		if tpl then
			local S = mk.Size
			for _, e in tpl.Meshes do
				local rel = e.Rel
				local p = rel.Position / tpl.Unit
				local c = e.Part:Clone()
				c:ClearAllChildren()
				for _, ch in e.Part:GetChildren() do
					if ch:IsA("SurfaceAppearance") then
						local sa = ch:Clone()
						sa.AlphaMode = Enum.AlphaMode.Overlay
						sa.Parent = c
					end
				end
				-- tamaño: cada eje local de la malla se escala según la escala del marcador en esa dirección
				local function axisScale(v: Vector3): number
					local w = rel:VectorToWorldSpace(v)
					return Vector3.new(w.X * S.X, w.Y * S.Y, w.Z * S.Z).Magnitude
				end
				local sz = e.Part.Size / tpl.Unit
				c.Size = Vector3.new(sz.X * axisScale(Vector3.xAxis), sz.Y * axisScale(Vector3.yAxis), sz.Z * axisScale(Vector3.zAxis))
				c.CFrame = mk.CFrame * CFrame.new(p.X * S.X, p.Y * S.Y, p.Z * S.Z) * rel.Rotation
				c.Anchored = true
				c.CanCollide = false
				c.CanQuery = false
				c.CanTouch = false
				c.Transparency = 0
				if e.Suffix == "Paint" then
					c.Color = mk.Color
					-- la lona de los puestos es tela; el resto de pinturas (coches, barriles, contenedores) es metal
					local pk = mk:GetAttribute("GGPropKind") :: string
					c.Material = if pk == "MarketStall" then Enum.Material.Fabric
						elseif string.sub(pk, 1, 4) == "Skin" then Enum.Material.Plaster
						else Enum.Material.Metal
				elseif e.Suffix == "Glass" then
					c.Color = Color3.fromRGB(24, 32, 38)
					c.Material = Enum.Material.Glass
					c.Transparency = 0.25
					c.CastShadow = false
				elseif e.Suffix == "Neon" then
					c.Color = Color3.fromRGB(255, 240, 210)
					c.Material = Enum.Material.Neon
					c.CastShadow = false
				elseif SUFFIX_LOOK[e.Suffix] then
					local look = SUFFIX_LOOK[e.Suffix]
					c.Material = look[1] :: Enum.Material
					c.Color = look[2] :: Color3
				else
					c.Color = Color3.new(1, 1, 1)
				end
				c.Name = e.Part.Name
				c.Parent = folder
			end
			for _, bp in groups[n] or {} do
				bp.Transparency = 1
				bp.CastShadow = false
				for _, ch in bp:GetChildren() do
					if ch:IsA("Decal") or ch:IsA("Texture") or ch:IsA("SurfaceGui") then
						ch:Destroy()
					end
				end
			end
			placed += 1
		end
	end
	folder.Parent = m
	return placed
end

------------------------------------------------------------------ mapas desde módulos de datos
-- Los módulos MapData_<Id> (junto a este script) contienen la geometría exportada desde Blender.
-- Al arrancar se reconstruyen y sustituyen a la plantilla de ServerStorage.Maps y a la vista
-- previa del menú, para que el juego publicado use siempre la versión más reciente del mapa.
local templatesReady = false
local function ensureTemplates()
	if templatesReady then
		return
	end
	templatesReady = true
	local maps = ServerStorage:FindFirstChild("Maps")
	if not maps then
		maps = Instance.new("Folder")
		maps.Name = "Maps"
		maps.Parent = ServerStorage
	end
	local assets = game:GetService("ReplicatedStorage"):WaitForChild("GunGame"):FindFirstChild("Assets")
	for _, mod in script.Parent:GetChildren() do
		local id = mod:IsA("ModuleScript") and string.match(mod.Name, "^MapData_(.+)$")
		if id then
			local ok, res = pcall(function()
				local data = require(mod) :: any
				if data.More then
					-- geometría repartida en fragmentos MapPart_<Id>_<n> (límite de tamaño de los scripts)
					local all = { data.Parts }
					for i = 2, data.More + 1 do
						local part = script.Parent:FindFirstChild("MapPart_" .. id .. "_" .. i)
						assert(part and part:IsA("ModuleScript"), "falta MapPart_" .. id .. "_" .. i)
						table.insert(all, require(part) :: any)
					end
					data = table.clone(data)
					data.Parts = table.concat(all, "\n")
				end
				local fixes = script.Parent:FindFirstChild("MapFixes")
				if fixes and fixes:IsA("ModuleScript") then
					local inf = (require(fixes) :: any)[id]
					if inf then
						data = table.clone(data)
						data.Inflate = inf
					end
				end
				return MapBuilder.Build(data)
			end)
			if ok then
				local old = (maps :: Instance):FindFirstChild(id)
				if old then
					old:Destroy()
				end
				res.Parent = maps
				local previews = assets and assets:FindFirstChild("MapPreviews")
				if previews then
					local oldPreview = previews:FindFirstChild(id)
					if oldPreview then
						oldPreview:Destroy()
					end
					MapBuilder.Preview(res).Parent = previews
				end
				local okProps, nProps = pcall(applyProps, res)
				if not okProps then
					warn("[GunGame] Objetos detallados de " .. id .. ": " .. tostring(nProps))
					nProps = 0
				end
				print(string.format("[GunGame] Mapa %s reconstruido desde datos: %d piezas, %d objetos detallados", id, #res:GetDescendants(), nProps))
			else
				warn("[GunGame] No se pudo reconstruir el mapa " .. id .. ": " .. tostring(res))
			end
		end
	end
end

function MapService.Validate(id: string): (boolean, string?)
	ensureTemplates()
	local maps = ServerStorage:FindFirstChild("Maps")
	local m = maps and maps:FindFirstChild(id)
	if not m then
		return false, "Mapa inexistente: " .. id
	end
	local sp = m:FindFirstChild("Spawns")
	if not sp or #sp:GetChildren() < 8 then
		return false, "Mapa sin suficientes puntos de aparición: " .. id
	end
	if not m:FindFirstChild("Bounds") then
		return false, "Mapa sin límites: " .. id
	end
	return true
end

function MapService.Load(id: string): boolean
	MapService.Unload()
	local ok, err = MapService.Validate(id)
	if not ok then
		warn("[GunGame]", err)
		return false
	end
	local template = (ServerStorage :: any).Maps[id] :: Model
	local m = template:Clone()
	m.Name = id
	spawns = {}
	for _, s in (m :: any).Spawns:GetChildren() do
		if s:IsA("BasePart") then
			s.Transparency = 1
			s.CanCollide = false
			s.CanQuery = false
			s.CanTouch = false
			s.Anchored = true
			table.insert(spawns, s)
		end
	end
	local b = (m :: any).Bounds :: BasePart
	b.Transparency = 1
	b.CanCollide = false
	b.CanQuery = false
	b.CanTouch = false
	boundsCF, boundsSize = b.CFrame, b.Size
	killY = (m:GetAttribute("KillY") :: number?) or (b.Position.Y - b.Size.Y / 2)
	applySkin(id, m)
	-- gradación de color del mapa: rebaja los colores pastel/saturados hacia tonos reales y gastados
	local info = MapConfig.ById[id]
	local desat = info and (info :: any).Desat
	if desat and desat > 0 then
		for _, d in m:GetDescendants() do
			if d:IsA("BasePart") and d.Material ~= Enum.Material.Neon and d.Material ~= Enum.Material.Glass then
				local c = d.Color
				local l = 0.3 * c.R + 0.59 * c.G + 0.11 * c.B
				local grey = Color3.new(l, l, l * 0.98)
				d.Color = c:Lerp(grey, desat):Lerp(Color3.new(0, 0, 0), 0.08)
			end
		end
	end
	m.Parent = container()
	active = m
	activeId = id
	MapService.ApplyLighting(id)
	return true
end

local function effect(className: string, name: string): Instance
	local e = Lighting:FindFirstChild(name)
	if not e then
		e = Instance.new(className)
		e.Name = name
		e.Parent = Lighting
	end
	return e :: Instance
end

function MapService.ApplyLighting(id: string)
	local info = MapConfig.ById[id]
	if not info then
		return
	end
	local L = info.Lighting
	Lighting.ClockTime = L.ClockTime
	Lighting.Brightness = L.Brightness
	Lighting.Ambient = L.Ambient
	Lighting.OutdoorAmbient = L.OutdoorAmbient
	Lighting.FogColor = L.FogColor
	Lighting.FogEnd = L.FogEnd
	Lighting.ExposureCompensation = L.Exposure
	-- clave cálida y rebote frío: el contraste entre cara iluminada y cara en sombra no depende de las sombras
	-- (en móviles con calidad baja no hay sombras)
	Lighting.ColorShift_Top = L.KeyTint or Color3.new(0, 0, 0)
	Lighting.ColorShift_Bottom = L.Bounce or Color3.new(0, 0, 0)
	Lighting.GeographicLatitude = L.Latitude or 41.73
	pcall(function()
		(Lighting :: any).PrioritizeLightingQuality = false -- prioriza el rendimiento en equipos modestos
	end)
	local atmo = Lighting:FindFirstChildOfClass("Atmosphere") or Instance.new("Atmosphere")
	atmo.Density = math.min(L.Density, 0.35) -- atmósfera poco densa: los rivales lejanos se siguen viendo
	atmo.Haze = L.Haze
	atmo.Color = L.AtmoColor
	atmo.Decay = L.Decay or L.FogColor
	atmo.Glare = L.Glare or 0
	atmo.Offset = L.Offset or 0
	atmo.Parent = Lighting
	-- identidad visual del mapa: bloom moderado, corrección de color y reflejos ambientales
	local bloom = Lighting:FindFirstChild("GGBloom") :: BloomEffect? or Instance.new("BloomEffect")
	bloom.Name = "GGBloom"
	bloom.Intensity = L.Bloom or 0.3
	bloom.Threshold = 1.6
	bloom.Size = 24
	bloom.Parent = Lighting
	local grade = Lighting:FindFirstChild("GGMapGrade") :: ColorCorrectionEffect? or Instance.new("ColorCorrectionEffect")
	grade.Name = "GGMapGrade"
	grade.TintColor = L.Tint or Color3.new(1, 1, 1)
	grade.Contrast = L.Contrast or 0
	grade.Saturation = L.Saturation or 0
	grade.Brightness = 0
	grade.Parent = Lighting
	Lighting.EnvironmentSpecularScale = L.Specular or 0.4
	Lighting.EnvironmentDiffuseScale = L.DiffuseScale or 0.6
	Lighting.ShadowSoftness = 0.25
	-- rayos de sol moderados, nubes y profundidad lejana (cada cliente los apaga en calidad baja)
	local rays = effect("SunRaysEffect", "GGSunRays") :: SunRaysEffect
	rays.Intensity = L.SunRays or 0
	rays.Spread = 0.6
	rays.Enabled = (L.SunRays or 0) > 0
	local depth = effect("DepthOfFieldEffect", "GGDepth") :: DepthOfFieldEffect
	depth.FocusDistance = 220
	depth.InFocusRadius = 260
	depth.NearIntensity = 0
	depth.FarIntensity = L.Depth or 0
	depth.Enabled = (L.Depth or 0) > 0
	local clouds = workspace.Terrain:FindFirstChild("GGClouds") :: Clouds? or Instance.new("Clouds")
	clouds.Name = "GGClouds"
	if L.Clouds then
		clouds.Cover = L.Clouds.Cover
		clouds.Density = L.Clouds.Density
		clouds.Color = L.Clouds.Color
	end
	clouds.Enabled = L.Clouds ~= nil
	clouds.Parent = workspace.Terrain
	Lighting:SetAttribute("Particles", L.Particles)
	Lighting:SetAttribute("MapId", id)
end

function MapService.Unload()
	if active then
		active:Destroy()
	end
	for _, c in container():GetChildren() do
		c:Destroy()
	end
	local fx = workspace:FindFirstChild("EffectsContainer")
	if fx then
		fx:ClearAllChildren()
	end
	active, activeId, spawns = nil, nil, {}
	Lighting:SetAttribute("MapId", nil)
	Lighting:SetAttribute("Particles", nil)
	for _, n in { "GGSunRays", "GGDepth" } do
		local e = Lighting:FindFirstChild(n) :: PostEffect?
		if e then
			e.Enabled = false
		end
	end
	local clouds = workspace.Terrain:FindFirstChild("GGClouds") :: Clouds?
	if clouds then
		clouds.Enabled = false
	end
	-- Iluminación nocturna del escenario cinematográfico del menú
	Lighting.ClockTime = 20.5
	Lighting.Brightness = 1.2
	Lighting.Ambient = Color3.fromRGB(40, 45, 55)
	Lighting.OutdoorAmbient = Color3.fromRGB(50, 55, 70)
	Lighting.FogColor = Color3.fromRGB(15, 18, 24)
	Lighting.FogEnd = 600
	Lighting.ExposureCompensation = 0
	local grade = Lighting:FindFirstChild("GGMapGrade") :: ColorCorrectionEffect?
	if grade then
		grade.TintColor = Color3.fromRGB(235, 240, 255)
		grade.Contrast = 0.1
		grade.Saturation = -0.1
	end
	local bloom = Lighting:FindFirstChild("GGBloom") :: BloomEffect?
	if bloom then
		bloom.Intensity = 0.4
	end
	local atmo = Lighting:FindFirstChildOfClass("Atmosphere")
	if atmo then
		atmo.Density = 0.4
		atmo.Haze = 2
		atmo.Color = Color3.fromRGB(60, 70, 90)
		atmo.Decay = Color3.fromRGB(20, 22, 30)
		atmo.Glare = 0
		atmo.Offset = 0
	end
end

function MapService.Active(): (Model?, string?)
	return active, activeId
end

function MapService.Spawns(): { BasePart }
	return spawns
end

-- ¿La posición está dentro de los límites jugables?
function MapService.InBounds(pos: Vector3): boolean
	if pos.Y < killY then
		return false
	end
	local rel = boundsCF:PointToObjectSpace(pos)
	local h = boundsSize / 2
	return math.abs(rel.X) <= h.X and math.abs(rel.Z) <= h.Z and rel.Y <= h.Y + 60
end

function MapService.KillY(): number
	return killY
end

function MapService.Init(c: any)
	ctx = c
	task.defer(ensureTemplates)
end

return MapService
