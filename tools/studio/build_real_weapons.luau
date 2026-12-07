-- build_real_weapons.luau — pegar en la barra de comandos de Roblox Studio (después de sincronizar el código).
-- Monta las armas reales de RealWeaponsData con SurfaceAppearance (color, normal, metal, rugosidad) y las
-- guarda en ReplicatedStorage.GunGame.Assets.RealWeaponsPBR. Al publicar, el servidor usa estas versiones.
local InsertService = game:GetService("InsertService")
local Root = game.ReplicatedStorage.GunGame
local Data = require(Root.Shared.RealWeaponsData)
local Loader = require(game.ServerScriptService.GunGameServer.WeaponPackLoader)
local assets = Root:FindFirstChild("Assets") or Instance.new("Folder")
assets.Name = "Assets"
assets.Parent = Root
local out = assets:FindFirstChild("RealWeaponsPBR")
if out then
	out:Destroy()
end
out = Instance.new("Folder")
out.Name = "RealWeaponsPBR"
local function image(decalId)
	if not decalId then
		return nil
	end
	local ok, m = pcall(function()
		return InsertService:LoadAsset(decalId)
	end)
	if not ok then
		warn("GGPBR calcomanía", decalId, m)
		return nil
	end
	local d = m:FindFirstChildWhichIsA("Decal", true)
	local t = d and d.Texture
	m:Destroy()
	return t
end
local n = 0
for id, def in Data do
	local ok, asset = pcall(function()
		return InsertService:LoadAsset(def.Model)
	end)
	local mesh = ok and asset:FindFirstChildWhichIsA("MeshPart", true)
	if mesh then
		local images = {}
		for k, decal in def.Maps do
			images[k] = image(decal)
		end
		Loader.BuildReal(id, def, mesh, images, true).Parent = out
		n += 1
	else
		warn("GGPBR no se pudo cargar", id, asset)
	end
	if ok and asset then
		asset:Destroy()
	end
end
out.Parent = assets
print("GGPBR ok " .. n .. " armas reales con PBR")
