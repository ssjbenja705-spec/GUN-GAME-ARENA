--!strict
-- WeaponPackLoader: sustituye los modelos de arma básicos por los del paquete CC0 de Quaternius.
-- Las mallas se suben una vez a Roblox como un único modelo (build/blender/pack/GunGameWeaponsPack.fbx)
-- y su id se pone en GameConfig.WeaponPackAssetId. Al arrancar el servidor se carga ese modelo y
-- se montan las armas con WeaponPackData (posición, tamaño y color de cada pieza, boca del cañón,
-- apoyo de la mano y altura de la mira). Si algo falla, se conservan los modelos actuales.

local InsertService = game:GetService("InsertService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Root = ReplicatedStorage:WaitForChild("GunGame")
local Shared = Root:WaitForChild("Shared")
local GameConfig = require(Shared.GameConfig)
local PackData = require(Shared.WeaponPackData)
local ArsenalData = require(Shared.ArsenalPackData)

local Loader = {}

local function v3(t: { number }): Vector3
	return Vector3.new(t[1], t[2], t[3])
end

local function invisible(name: string, cf: CFrame, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = Vector3.new(0.2, 0.2, 0.2)
	p.Transparency = 1
	p.CFrame = cf
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CastShadow = false
	p.Parent = parent
	return p
end

local function build(id: string, data: any, meshes: { [string]: MeshPart }, turnMesh: boolean): Model?
	local m = Instance.new("Model")
	m.Name = id
	local grip = invisible("Grip", CFrame.identity, m)
	local turn = if turnMesh then CFrame.Angles(0, math.pi, 0) else CFrame.identity
	for _, piece in data.Pieces do
		local src = meshes[piece.Name]
		if not src then
			m:Destroy()
			return nil
		end
		local p = src:Clone()
		p.Name = "Body"
		p.Size = v3(piece.Size)
		p.CFrame = CFrame.new(v3(piece.Center)) * turn
		p.Color = Color3.new(piece.Color[1], piece.Color[2], piece.Color[3])
		p.Material = if piece.Metal then Enum.Material.Metal elseif piece.Wood then Enum.Material.Wood else Enum.Material.SmoothPlastic
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Massless = true
		p.CastShadow = false
		p:ClearAllChildren()
		p.Parent = m
	end
	invisible("Fore", CFrame.new(v3(data.Fore)), m)
	local muzzle = Instance.new("Attachment")
	muzzle.Name = "Muzzle"
	muzzle.Position = v3(data.Muzzle)
	muzzle.Parent = grip
	m.PrimaryPart = grip
	m:SetAttribute("SightY", data.SightY)
	m:SetAttribute("Pack", data.Source)
	return m
end

-- carga un paquete (modelo subido con mallas "<Id>__<n>") y sustituye los modelos de sus niveles
local function loadPack(assetId: number?, data: { [string]: any }, label: string, folder: Instance, turnMesh: boolean)
	if not assetId or assetId <= 0 then
		return
	end
	local ok, pack = pcall(function()
		return InsertService:LoadAsset(assetId)
	end)
	if not ok or not pack then
		warn("[GunGame] No se pudo cargar el paquete de armas", label, pack)
		return
	end
	local meshes: { [string]: MeshPart } = {}
	for _, d in pack:GetDescendants() do
		if d:IsA("MeshPart") then
			meshes[d.Name] = d
		end
	end
	local replaced = 0
	for id, def in data do
		local model = build(id, def, meshes, turnMesh)
		if model then
			local old = folder:FindFirstChild(id)
			if old then
				old:Destroy()
			end
			model.Parent = folder
			replaced += 1
		else
			warn("[GunGame] Faltan mallas para", id, "en", label, "(se mantiene el modelo anterior)")
		end
	end
	pack:Destroy()
	print(string.format("[GunGame] Armas del paquete %s cargadas: %d", label, replaced))
end

-- orden: Quaternius (todas) → Arsenal (15 niveles, más detalle) → armas reales con textura
function Loader.LoadAll(folder: Instance)
	loadPack(GameConfig.WeaponPackAssetId, PackData, "Quaternius", folder, GameConfig.WeaponPackMeshTurn)
	loadPack(GameConfig.ArsenalPackAssetId, ArsenalData, "Arsenal", folder, GameConfig.ArsenalMeshTurn)
	Loader.LoadReal(folder)
end

function Loader.Start()
	task.spawn(function()
		Loader.LoadAll(Root:WaitForChild("Assets"):WaitForChild("Weapons"))
	end)
end

local function decalImage(decalId: number?): string?
	if not decalId then
		return nil
	end
	local ok, model = pcall(function()
		return InsertService:LoadAsset(decalId)
	end)
	if not ok or not model then
		return nil
	end
	local d = model:FindFirstChildWhichIsA("Decal", true)
	local tex = d and d.Texture
	model:Destroy()
	return tex
end

-- Monta un arma real a partir de su malla. pbr=true añade SurfaceAppearance (solo desde Studio/plugin);
-- en el servidor se usa TextureID (mapa de color) porque SurfaceAppearance no se puede rellenar en vivo.
function Loader.BuildReal(id: string, def: any, mesh: MeshPart, images: { [string]: string }, pbr: boolean): Model
	local m = Instance.new("Model")
	m.Name = id
	local grip = invisible("Grip", CFrame.identity, m)
	local p = mesh:Clone()
	p:ClearAllChildren()
	p.Name = "Body"
	p.Size = v3(def.Size)
	p.CFrame = CFrame.new(v3(def.Offset)) * CFrame.Angles(math.rad(def.Rot[1]), math.rad(def.Rot[2]), math.rad(def.Rot[3]))
	p.Color = Color3.new(1, 1, 1)
	p.Material = Enum.Material.SmoothPlastic
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CastShadow = false
	if pbr then
		local sa = Instance.new("SurfaceAppearance")
		;(sa :: any).ColorMap = images.Color or ""
		;(sa :: any).NormalMap = images.Normal or ""
		;(sa :: any).MetalnessMap = images.Metal or ""
		;(sa :: any).RoughnessMap = images.Rough or ""
		sa.Parent = p
	else
		pcall(function()
			p.TextureID = images.Color or ""
		end)
	end
	p.Parent = m
	invisible("Fore", CFrame.new(v3(def.Fore)), m)
	local muzzle = Instance.new("Attachment")
	muzzle.Name = "Muzzle"
	muzzle.Position = v3(def.Muzzle)
	muzzle.Parent = grip
	m.PrimaryPart = grip
	m:SetAttribute("SightY", def.SightY)
	m:SetAttribute("Pack", def.Source)
	m:SetAttribute("Real", true)
	return m
end

-- Sustituye los niveles de RealWeaponsData. Si en Assets.RealWeaponsPBR hay una versión ya montada
-- con SurfaceAppearance (creada con tools/studio/build_real_weapons.luau), se usa esa.
function Loader.LoadReal(folder: Instance)
	local RealData = require(Shared:WaitForChild("RealWeaponsData")) :: any
	-- PBR (SurfaceAppearance) solo si se activa: en equipos sin ese sombreador la malla no se dibuja
	local prebuilt = if GameConfig.UseRealPBR then Root:WaitForChild("Assets"):FindFirstChild("RealWeaponsPBR") else nil
	local n = 0
	for id, def in RealData do
		local model: Model? = nil
		local pre = prebuilt and prebuilt:FindFirstChild(id)
		if pre and pre:IsA("Model") then
			model = pre:Clone()
		else
			local ok, asset = pcall(function()
				return InsertService:LoadAsset(def.Model)
			end)
			local mesh = ok and asset and asset:FindFirstChildWhichIsA("MeshPart", true)
			if mesh then
				local images = {}
				for k, decal in def.Maps do
					images[k] = decalImage(decal)
				end
				model = Loader.BuildReal(id, def, mesh :: MeshPart, images, false)
			else
				warn("[GunGame] No se pudo cargar el arma real", id, asset)
			end
			if ok and asset then
				asset:Destroy()
			end
		end
		if model then
			local old = folder:FindFirstChild(id)
			if old then
				old:Destroy()
			end
			model.Parent = folder
			n += 1
		end
	end
	print(string.format("[GunGame] Armas reales cargadas: %d", n))
end

function Loader.Init(_ctx: any) end

return Loader
