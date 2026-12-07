--!strict
-- MenuAssets: convierte las calcomanías del fondo (Tierra de noche de la NASA y halo de atmósfera)
-- en ids de imagen utilizables y los publica como atributos de ReplicatedStorage.GunGame:
--   EarthTexture, EarthGlow  (p. ej. "rbxassetid://123")
-- InsertService:LoadAsset funciona con recursos de la misma cuenta que publica el juego.

local InsertService = game:GetService("InsertService")
local Root = game:GetService("ReplicatedStorage"):WaitForChild("GunGame")
local GameConfig = require(Root:WaitForChild("Shared"):WaitForChild("GameConfig"))

local MenuAssets = {}

local function resolve(decalId: number): string?
	if not decalId or decalId <= 0 then
		return nil
	end
	local ok, model = pcall(function()
		return InsertService:LoadAsset(decalId)
	end)
	if not ok or not model then
		warn("[GunGame] No se pudo cargar la imagen del fondo", decalId, model)
		return nil
	end
	local decal = model:FindFirstChildWhichIsA("Decal", true)
	local tex = decal and decal.Texture
	model:Destroy()
	return tex
end

function MenuAssets.Init(_ctx: any) end

function MenuAssets.Start()
	task.spawn(function()
		local earth = resolve(GameConfig.MenuEarthDecal)
		local glow = resolve(GameConfig.MenuGlowDecal)
		if earth then
			Root:SetAttribute("EarthTexture", earth)
		end
		-- fotogramas renderizados de la Tierra (en orden); se publican como lista separada por comas
		local list = {}
		for _, id in GameConfig.MenuEarthFrames or {} do
			local t = resolve(id)
			if t then
				table.insert(list, t)
			end
		end
		if #list > 0 then
			Root:SetAttribute("EarthFrames", table.concat(list, ","))
		end
		local icons = resolve(GameConfig.TouchIconsDecal)
		if icons then
			Root:SetAttribute("TouchIcons", icons)
		end
		if glow then
			Root:SetAttribute("EarthGlow", glow)
		end
	end)
end

return MenuAssets
