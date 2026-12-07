-- vm.luau — comprobación de orientación en primera persona (barra de comandos, modo edición).
-- Monta TODAS las armas como en el juego (paquetes + armas reales) en una carpeta temporal y coloca
-- cada una en la pose de cadera del modelo de vista respecto a una "cámara virtual" que mira hacia -Z.
-- La cámara de Studio mira de lado (desde +X): un arma bien orientada apunta a la DERECHA, con la
-- empuñadura abajo y la bola roja (boca del cañón) en el extremo derecho. Borrar con: workspace.GGVM:Destroy()
local Loader = require(game.ServerScriptService.GunGameServer.WeaponPackLoader)
local WeaponConfig = require(game.ReplicatedStorage.GunGame.Shared.WeaponConfig)
local tmp = game.ReplicatedStorage.GunGame.Assets.Weapons:Clone()
Loader.LoadAll(tmp)
local old = workspace:FindFirstChild("GGVM")
if old then
	old:Destroy()
end
local m = Instance.new("Model")
m.Name = "GGVM"
m.Parent = workspace
local hip = CFrame.new(0.85, -0.8, -2.1)
for lvl = 1, WeaponConfig.Count() do
	local id = WeaponConfig.Get(lvl).Id
	local w = tmp:FindFirstChild(id)
	if w then
		w = w:Clone()
		w.Parent = m
		local k = lvl - 1
		local cam = CFrame.new(6000, 500 - math.floor(k / 5) * 2.6, -(k % 5) * 6)
		w:PivotTo(cam * hip)
		local att = w:FindFirstChild("Muzzle", true)
		local ball = Instance.new("Part")
		ball.Shape = Enum.PartType.Ball
		ball.Size = Vector3.new(0.25, 0.25, 0.25)
		ball.Anchored = true
		ball.Material = Enum.Material.Neon
		ball.Color = Color3.new(1, 0, 0)
		ball.Position = if att then att.WorldPosition else (cam * hip).Position
		ball.Parent = m
		local bb = Instance.new("BillboardGui")
		bb.Size = UDim2.fromOffset(90, 18)
		bb.StudsOffsetWorldSpace = Vector3.new(0, 0.9, 0)
		bb.AlwaysOnTop = true
		bb.Adornee = w.PrimaryPart
		local t = Instance.new("TextLabel")
		t.Size = UDim2.fromScale(1, 1)
		t.BackgroundTransparency = 1
		t.TextColor3 = Color3.new(1, 1, 0)
		t.TextScaled = true
		t.Text = lvl .. " " .. id
		t.Parent = bb
		bb.Parent = m
	end
end
tmp:Destroy()
local light = Instance.new("Part")
light.Anchored, light.Transparency, light.Size, light.Position = true, 1, Vector3.one, Vector3.new(6012, 497, -12)
Instance.new("PointLight", light).Range = 60
light.Parent = m
workspace.CurrentCamera.CFrame = CFrame.lookAt(Vector3.new(6030, 495.5, -12), Vector3.new(6000, 495.5, -12))
print("GGVM", #m:GetChildren())
