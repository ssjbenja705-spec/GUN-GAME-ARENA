--!strict
-- SpawnManager: reapariciones inteligentes. Puntúa cada punto del mapa según la distancia a los
-- rivales, si algún rival lo está mirando con línea de visión, si está ocupado y si se usó hace poco.
-- Aplica protección breve (ForceField) que termina por tiempo o al disparar.

local Players = game:GetService("Players")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("GunGame"):WaitForChild("Shared")
local GameConfig = require(Shared.GameConfig)

local SpawnManager = {}
local ctx: any

local lastUsed: { [BasePart]: number } = {}
local lastSpawnOf: { [Player]: BasePart } = {}
local spawning: { [Player]: boolean } = {}

local function enemyRoots(except: Player): { BasePart }
	local out = {}
	for p in ctx.Progression.Participants() do
		if p ~= except then
			local char = p.Character
			local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			if hrp and hum and hum.Health > 0 then
				table.insert(out, hrp)
			end
		end
	end
	return out
end

local function losClear(a: Vector3, b: Vector3): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	local map = ctx.Map.Active()
	if not map then
		return true
	end
	params.FilterDescendantsInstances = { map }
	return workspace:Raycast(a, b - a, params) == nil
end

local function occupied(sp: BasePart): boolean
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local map = ctx.Map.Active()
	params.FilterDescendantsInstances = if map then { (map :: any).Spawns } else {}
	local parts = workspace:GetPartBoundsInBox(sp.CFrame * CFrame.new(0, 3.2, 0), Vector3.new(2.6, 4.6, 2.6), params)
	for _, part in parts do
		if part.CanCollide or part.Parent and part.Parent:FindFirstChildOfClass("Humanoid") then
			return true
		end
	end
	return false
end

function SpawnManager.Choose(p: Player): BasePart?
	local list = ctx.Map.Spawns()
	if #list == 0 then
		return nil
	end
	local enemies = enemyRoots(p)
	local now = os.clock()
	local scored = {}
	for _, sp in list do
		local pos = sp.Position + Vector3.new(0, 3, 0)
		local score = 0
		local minD = 200
		for _, e in enemies do
			local d = (e.Position - pos).Magnitude
			minD = math.min(minD, d)
			if d < 140 then
				local look = e.CFrame.LookVector
				local dir = (pos - e.Position).Unit
				if look:Dot(dir) > 0.45 and losClear(e.Position + Vector3.new(0, 1.5, 0), pos) then
					score -= 90 -- aparecería delante de un rival que lo está viendo
				end
			end
		end
		score += math.min(minD, 120)
		if minD < 18 then
			score -= 150
		end
		local used = lastUsed[sp]
		if used and now - used < 8 then
			score -= 70
		end
		if lastSpawnOf[p] == sp then
			score -= 40
		end
		if occupied(sp) then
			score -= 400
		end
		table.insert(scored, { sp = sp, score = score + math.random() * 10 })
	end
	table.sort(scored, function(a, b)
		return a.score > b.score
	end)
	local pickN = math.min(3, #scored)
	local chosen = scored[math.random(1, pickN)].sp
	lastUsed[chosen] = now
	lastSpawnOf[p] = chosen
	return chosen
end

function SpawnManager.Spawn(p: Player)
	if spawning[p] or not p.Parent or not ctx.Progression.IsParticipant(p) then
		return
	end
	spawning[p] = true
	local sp = SpawnManager.Choose(p)
	local ok, err = pcall(function()
		p:LoadCharacter()
	end)
	spawning[p] = nil
	if not ok then
		warn("[GunGame] LoadCharacter falló:", err)
		return
	end
	local char = p.Character
	if not char or not sp then
		return
	end
	local hum = char:WaitForChild("Humanoid", 5) :: Humanoid?
	local hrp = char:WaitForChild("HumanoidRootPart", 5) :: BasePart?
	if not hum or not hrp then
		return
	end
	hum.BreakJointsOnDeath = false
	hum.UseJumpPower = false
	hum.JumpHeight = GameConfig.JumpHeight
	hum.WalkSpeed = GameConfig.WalkSpeed
	hum.MaxHealth = GameConfig.MaxHealth
	hum.Health = GameConfig.MaxHealth
	-- mirar hacia el centro del mapa
	local map = ctx.Map.Active()
	local center = if map then (map :: any).Bounds.Position else sp.Position
	local pos = sp.Position + Vector3.new(0, 3, 0)
	local look = Vector3.new(center.X, pos.Y, center.Z)
	local cf = if (look - pos).Magnitude > 1 then CFrame.lookAt(pos, look) else CFrame.new(pos) * sp.CFrame.Rotation
	ctx.AntiExploit.Teleported(p)
	char:PivotTo(cf)
	ctx.Progression.NoteSpawn(p)
	ctx.Funnel.Spawned(p)
	-- durante la presentación los participantes esperan inmóviles en su punto
	if ctx.Match.Phase() == "Intro" then
		hrp.Anchored = true
	end
	local ff = Instance.new("ForceField")
	ff.Name = "SpawnProtection"
	ff.Visible = true
	ff.Parent = char
	task.delay(GameConfig.SpawnProtection, function()
		if ff.Parent then
			ff:Destroy()
		end
	end)
	ctx.Combat.OnSpawned(p, char)
	ctx.Announcement.Event(p, { k = "Spawned", protect = GameConfig.SpawnProtection })
end

function SpawnManager.EndProtection(p: Player)
	local char = p.Character
	local ff = char and char:FindFirstChild("SpawnProtection")
	if ff then
		ff:Destroy()
	end
end

function SpawnManager.Respawn(p: Player)
	task.delay(math.max(0.5, GameConfig.RespawnDelay - ctx.Progression.TakeQuickRespawn(p)), function()
		if p.Parent and ctx.Match.IsLive() and ctx.Progression.IsParticipant(p) then
			SpawnManager.Spawn(p)
		end
	end)
end

function SpawnManager.Reset()
	lastUsed = {}
	lastSpawnOf = {}
end

function SpawnManager.Init(c: any)
	ctx = c
	Players.PlayerRemoving:Connect(function(p)
		lastSpawnOf[p] = nil
		spawning[p] = nil
	end)
end

return SpawnManager
