-- botview.luau — muestra los bots en fila para revisar su aspecto (barra de comandos, modo edición).
-- Usa una COPIA del módulo (la barra de comandos guarda en caché los require).
-- Borrar con: workspace.GGBotView:Destroy() ; workspace.GGBots:Destroy()
-- la barra de comandos puede tener en caché un GameConfig anterior sin la sección Bots
local GC = require(game.ReplicatedStorage.GunGame.Shared.GameConfig)
GC.Bots = GC.Bots or { Enabled = true, FillTo = 6, Difficulty = "Normal", QueueWait = 20, VsBotAccuracy = 0.55 }
local src = game.ServerScriptService.GunGameServer.BotManager
local copy = src:Clone()
copy.Parent = src.Parent
local Bots = require(copy)
copy:Destroy()
local list = Bots.Fill(0)
local base = CFrame.new(6000, 500, 0)
local floor = Instance.new("Part")
floor.Name = "GGBotView"
floor.Anchored = true
floor.Size = Vector3.new(40, 1, 12)
floor.CFrame = base * CFrame.new(0, -3.6, 0)
floor.Color = Color3.fromRGB(90, 90, 90)
floor.Parent = workspace
for i, b in list do
	b:LoadCharacter()
	local c = b.Character
	c:PivotTo(base * CFrame.new((i - 3) * 4.5, 0, 0))
	for _, d in c:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
		end
	end
end
workspace.CurrentCamera.CFrame = CFrame.lookAt((base * CFrame.new(0, 1.5, -16)).Position, (base * CFrame.new(0, 0.5, 0)).Position)
print("GGBOTVIEW", #list)
