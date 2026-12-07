-- vmcheck.luau — mide con rayos si cada arma apunta hacia delante (barra de comandos, modo edición).
-- Monta todas las armas como en el juego, coloca cada una sola en el origen de su "mano" (delante = -Z)
-- y mide la altura de la malla a lo largo del arma. La parte trasera (culata / empuñadura) es más alta
-- que la punta del cañón; si la punta medida en -Z es más alta que la de +Z, el arma está al revés.
-- Escribe una línea "VMCHK <nivel> <id> front=.. rear=.. muzzleZ=.. zmin=.. zmax=.. -> OK/REVES" por arma.
local Loader = require(game.ServerScriptService.GunGameServer.WeaponPackLoader)
local WeaponConfig = require(game.ReplicatedStorage.GunGame.Shared.WeaponConfig)
local tmp = game.ReplicatedStorage.GunGame.Assets.Weapons:Clone()
Loader.LoadAll(tmp)
local origin = CFrame.new(7000, 800, 0)
for lvl = 1, WeaponConfig.Count() do
	local id = WeaponConfig.Get(lvl).Id
	local src = tmp:FindFirstChild(id)
	if not src then
		print("VMCHK", lvl, id, "SIN MODELO")
		continue
	end
	local w = src:Clone()
	w.Parent = workspace
	w:PivotTo(origin)
	local parts = {}
	for _, d in w:GetDescendants() do
		if d:IsA("BasePart") then
			d.CanQuery = d.Name == "Body"
			if d.Name == "Body" then
				table.insert(parts, d)
			end
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = parts
	local prof = {}
	local zmin, zmax = math.huge, -math.huge
	for i = -120, 120 do
		local z = i * 0.04
		local best = 0
		for _, x in { -0.06, 0, 0.06 } do
			local p = origin * Vector3.new(x, 0, z)
			local down = workspace:Raycast(p + Vector3.new(0, 4, 0), Vector3.new(0, -8, 0), params)
			local up = workspace:Raycast(p - Vector3.new(0, 4, 0), Vector3.new(0, 8, 0), params)
			if down and up then
				best = math.max(best, down.Position.Y - up.Position.Y)
			end
		end
		if best > 0.01 then
			prof[i] = best
			zmin = math.min(zmin, z)
			zmax = math.max(zmax, z)
		end
	end
	local function avg(a: number, b: number): number
		local s, n = 0, 0
		for i = -120, 120 do
			local z = i * 0.04
			if prof[i] and z >= a and z <= b then
				s += prof[i]
				n += 1
			end
		end
		return if n > 0 then s / n else 0
	end
	local span = zmax - zmin
	local front = avg(zmin, zmin + 0.15 * span)
	local rear = avg(zmax - 0.15 * span, zmax)
	local att = w:FindFirstChild("Muzzle", true) :: Attachment?
	local mz = if att then origin:PointToObjectSpace(att.WorldPosition).Z else 0
	local verdict = if span <= 0 then "SIN GEOMETRIA" elseif front > rear * 1.1 then "REVES" else "OK"
	print(string.format("VMCHK %d %s front=%.2f rear=%.2f muzzleZ=%.2f zmin=%.2f zmax=%.2f -> %s", lvl, id, front, rear, mz, zmin, zmax, verdict))
	w:Destroy()
end
tmp:Destroy()
print("VMCHK FIN")
