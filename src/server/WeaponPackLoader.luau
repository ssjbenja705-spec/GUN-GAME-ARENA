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

local function build(id: string, data: any, meshes: { [string]: MeshPart }): Model?
	local m = Instance.new("Model")
	m.Name = id
	local grip = invisible("Grip", CFrame.identity, m)
	local turn = if GameConfig.WeaponPackMeshTurn then CFrame.Angles(0, math.pi, 0) else CFrame.identity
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

function Loader.Start()
	local assetId = GameConfig.WeaponPackAssetId
	if not assetId or assetId <= 0 then
		return
	end
	task.spawn(function()
		local ok, pack = pcall(function()
			return InsertService:LoadAsset(assetId)
		end)
		if not ok or not pack then
			warn("[GunGame] No se pudo cargar el paquete de armas:", pack)
			return
		end
		local meshes: { [string]: MeshPart } = {}
		for _, d in pack:GetDescendants() do
			if d:IsA("MeshPart") then
				meshes[d.Name] = d
			end
		end
		local folder = Root:WaitForChild("Assets"):WaitForChild("Weapons")
		local replaced = 0
		for id, data in PackData do
			local model = build(id, data, meshes)
			if model then
				local old = folder:FindFirstChild(id)
				if old then
					old:Destroy()
				end
				model.Parent = folder
				replaced += 1
			else
				warn("[GunGame] Faltan mallas para", id, "(se mantiene el modelo básico)")
			end
		end
		pack:Destroy()
		print(string.format("[GunGame] Armas del paquete cargadas: %d", replaced))
	end)
end

function Loader.Init(_ctx: any) end

return Loader
