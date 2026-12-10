--!nolint
-- setup_materials.luau — se ejecuta UNA VEZ en la barra de comandos de Studio (modo edición) después de
-- importar build/blender/props/GGMaterials.glb y GGProps.glb con el importador 3D.
--   * Mueve los modelos importados a ServerStorage (GGMaterials, GGProps) y simplifica su colisión.
--   * Crea en MaterialService una MaterialVariant "GG_<clave>" por material PBR (texturas ya subidas por
--     el importador) y sustituye con ellas los materiales base que usan los mapas.
-- Es idempotente: si se ejecuta otra vez, actualiza las variantes en lugar de duplicarlas.
local MaterialService = game:GetService("MaterialService")
local ServerStorage = game:GetService("ServerStorage")

-- el importador 3D llama "Scene" a cada modelo glTF: se reconocen por su contenido y se renombran
for _, m in workspace:GetChildren() do
	if m:IsA("Model") and m.Name == "Scene" then
		if m:FindFirstChild("Hand_O", true) then
			m.Name = "GGHands"
		elseif m:FindFirstChild("TankCar_O", true) then
			m.Name = "GGProps"
		elseif m:FindFirstChild("Mat_ladrillo", true) then
			m.Name = "GGMaterials"
		end
	end
end

local function adopt(name: string)
	if ServerStorage:FindFirstChild(name) then
		return ServerStorage[name]
	end
	local m = workspace:FindFirstChild(name)
	if m then
		m.Parent = ServerStorage
	end
	return m
end

local props = adopt("GGProps")
local mats = adopt("GGMaterials")
if props then
	for _, d in props:GetDescendants() do
		if d:IsA("MeshPart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			pcall(function()
				d.CollisionFidelity = Enum.CollisionFidelity.Box
			end)
		end
	end
end

-- manos: ReplicatedStorage.GunGame.Assets.GGHands (las usa WeaponController en cada cliente)
local hands = workspace:FindFirstChild("GGHands")
local assets = game:GetService("ReplicatedStorage"):FindFirstChild("GunGame")
assets = assets and assets:FindFirstChild("Assets")
if hands and assets then
	local old = assets:FindFirstChild("GGHands")
	if old and old ~= hands then
		old:Destroy()
	end
	for _, d in hands:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.CastShadow = false
		end
	end
	hands.Parent = assets
end
local handsOk = assets ~= nil and assets:FindFirstChild("GGHands") ~= nil

-- material base de Roblox → (clave de la biblioteca, studs por repetición)
local MAP = {
	Concrete = { "cemento_envejecido", 10 },
	Pavement = { "hormigon", 12 },
	Brick = { "ladrillo", 8 },
	CorrodedMetal = { "metal_oxidado", 8 },
	Metal = { "metal_pintado", 8 },
	DiamondPlate = { "chapa_industrial", 6 },
	WoodPlanks = { "madera", 8 },
	Wood = { "madera_suelo", 8 },
	Asphalt = { "asfalto", 16 },
	Pebble = { "grava", 10 },
	Ground = { "tierra", 14 },
	Plaster = { "yeso", 10 },
	Slate = { "piedra", 12 },
}

local count, overrides = 0, 0
if mats then
	local byKey = {}
	for _, d in mats:GetDescendants() do
		local key = d:IsA("MeshPart") and string.match(d.Name, "^Mat_(.+)$")
		if key then
			byKey[key] = d:FindFirstChildOfClass("SurfaceAppearance")
		end
	end
	for base, spec in MAP do
		local sa = byKey[spec[1]]
		if sa then
			local name = "GG_" .. spec[1]
			local mv = MaterialService:FindFirstChild(name) or Instance.new("MaterialVariant")
			mv.Name = name
			mv.BaseMaterial = Enum.Material[base]
			mv.ColorMap = sa.ColorMap
			mv.NormalMap = sa.NormalMap
			mv.RoughnessMap = sa.RoughnessMap
			mv.StudsPerTile = spec[2]
			pcall(function()
				mv.MaterialPattern = Enum.MaterialPattern.Organic
			end)
			mv.Parent = MaterialService
			MaterialService:SetBaseMaterialOverride(Enum.Material[base], name)
			count += 1
			overrides += 1
		else
			warn("[GGMAT] falta el material importado", spec[1])
		end
	end
end
print(string.format("[GGMAT] ok props=%s manos=%s materiales=%d sustituciones=%d", tostring(props ~= nil), tostring(handsOk), count, overrides))
