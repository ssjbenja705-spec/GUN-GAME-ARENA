--!strict
-- AvatarService: crea una copia estática del avatar de cada jugador (sin scripts) para la escena
-- cinematográfica del menú. Se guarda en ReplicatedStorage.GunGame.Avatars.<UserId>; cada cliente
-- la clona solo para sí mismo.

local Players = game:GetService("Players")
local Root = game:GetService("ReplicatedStorage"):WaitForChild("GunGame")

local AvatarService = {}

local function folder(): Folder
	local f = Root:FindFirstChild("Avatars")
	if not f then
		f = Instance.new("Folder")
		f.Name = "Avatars"
		f.Parent = Root
	end
	return f :: Folder
end

local function make(p: Player)
	local ok, model = pcall(function()
		return Players:CreateHumanoidModelFromUserId(p.UserId)
	end)
	if not ok or not model then
		warn("[GunGame] No se pudo crear el avatar del menú:", model)
		return
	end
	for _, d in (model :: Model):GetDescendants() do
		if d:IsA("Script") or d:IsA("LocalScript") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.Anchored = false
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
		end
	end
	local hum = (model :: Model):FindFirstChildOfClass("Humanoid")
	if hum then
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	end
	model.Name = tostring(p.UserId)
	if p.Parent then
		model.Parent = folder()
	end
end

function AvatarService.Init(_ctx: any) end

function AvatarService.Start()
	folder()
	Players.PlayerAdded:Connect(make)
	for _, p in Players:GetPlayers() do
		task.spawn(make, p)
	end
	Players.PlayerRemoving:Connect(function(p)
		local m = folder():FindFirstChild(tostring(p.UserId))
		if m then
			m:Destroy()
		end
	end)
end

return AvatarService
