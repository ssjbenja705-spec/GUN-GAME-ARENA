-- p.luau — vista previa de armas (barra de comandos, vista Servidor durante Play):
-- coloca en fila los modelos de Assets.Weapons lejos del mapa y mueve la cámara de Studio hacia ellos.
local f = game.ReplicatedStorage.GunGame.Assets.Weapons
local old = workspace:FindFirstChild("GGPrev")
if old then
	old:Destroy()
end
local m = Instance.new("Model")
m.Name = "GGPrev"
m.Parent = workspace
local ids = { "Martillo", "Tornado", "Vibora", "Lince", "Colibri", "Prisma", "Centinela", "Trueno", "Pulsar", "Mamba", "Halcon", "Zumbido", "Petardo", "Tridente", "Cobalto", "Chispa", "Avispa", "Rafaga", "Cuchillos" }
for i, n in ids do
	local w = f:FindFirstChild(n)
	if w then
		w = w:Clone()
		w.Parent = m
		local k = i - 1
		w:PivotTo(CFrame.new(5000 + (k % 5) * 5, 500 - math.floor(k / 5) * 2.4, 0) * CFrame.Angles(0, -math.pi / 2, 0))
	end
end
local light = Instance.new("Part")
light.Anchored, light.Transparency, light.Size, light.Position = true, 1, Vector3.one, Vector3.new(5010, 505, 12)
Instance.new("PointLight", light).Range = 40
light.Parent = m
workspace.CurrentCamera.CFrame = CFrame.lookAt(Vector3.new(5010, 497, 17), Vector3.new(5010, 497, 0))
print("GGPREV", #m:GetChildren() - 1)
