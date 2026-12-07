--!strict
-- BotManager: bots que rellenan las partidas cuando faltan jugadores.
--  * Cada bot es un "proxy" con la misma forma que un Player (UserId negativo, DisplayName, Character,
--    LoadCharacter...), así Progresión, Aparición, Combate y Clasificación los tratan igual que a un jugador.
--  * Disparan por el MISMO camino validado que los jugadores (Combat.ServerFire → onFire), con
--    cadencia, munición, recarga y alcance reales del arma de su nivel.
--  * IA a 10 Hz: busca al rival visible más cercano (campo de visión + línea de visión), espera su
--    tiempo de reacción, apunta con error según la dificultad, se mueve lateralmente al combatir y
--    usa PathfindingService para ir hacia los rivales cuando no ve a nadie.
--  * Los personajes viven en workspace.GGBots con el atributo GGUserId (el cliente los encuentra ahí).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local PathfindingService = game:GetService("PathfindingService")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("GunGame"):WaitForChild("Shared")
local GameConfig = require(Shared.GameConfig)
local WeaponConfig = require(Shared.WeaponConfig)

local Bots = {}
local ctx: any

-- Dificultades (tiempo de reacción en segundos, probabilidad de acertar cada disparo, prob. de cabeza)
local DIFF = {
	Facil = { Reaction = 1.0, Accuracy = 0.35, Head = 0.08, Fov = 0.2, Strafe = 0.5 },
	Normal = { Reaction = 0.6, Accuracy = 0.55, Head = 0.18, Fov = 0.05, Strafe = 0.8 },
	Dificil = { Reaction = 0.35, Accuracy = 0.7, Head = 0.28, Fov = -0.15, Strafe = 1 },
	Experto = { Reaction = 0.22, Accuracy = 0.82, Head = 0.4, Fov = -0.35, Strafe = 1 },
}
Bots.Difficulties = DIFF

local NAMES = { "Halcón", "Cobra", "Lince", "Tormenta", "Sombra", "Fénix", "Coyote", "Raptor", "Titán", "Vórtice", "Jaguar", "Centella", "Granito", "Brasa" }
-- Aspecto: avatares típicos de Roblox con objetos gratuitos del catálogo oficial.
-- Pelo: Pal Hair ("pelo tocino") 63690008 · Brown Charmer Hair 376548738 · Lavender Updo 451220849
-- Ropa por defecto: Green Jersey 382538059 · Black Jeans with Sneakers 382538503 · Jean Shorts 382537806
-- Si algún id falla al crear el avatar, se usa el siguiente aspecto (al final, el "noob" clásico sin objetos).
local CLASSIC_SKIN = Color3.fromRGB(234, 184, 146)
local LOOKS = {
	{ Name = "Tocino", Hair = "63690008", Shirt = 382538059, Pants = 382538503 },
	{ Name = "Tocina", Hair = "451220849", Shirt = 382538059, Pants = 382537806 },
	{ Name = "Charmer", Hair = "376548738", Shirt = 382538059, Pants = 382538503 },
	{ Name = "TocinoShorts", Hair = "63690008", Shirt = 382538059, Pants = 382537806 },
	-- noob clásico: cabeza y brazos amarillos, torso azul, piernas verdes, sin ropa
	{ Name = "Noob", Noob = true },
}
local SKIN = { Color3.fromRGB(234, 184, 146), Color3.fromRGB(204, 142, 105), Color3.fromRGB(160, 110, 80), Color3.fromRGB(110, 75, 55), Color3.fromRGB(245, 205, 170) }
-- animaciones R15 estándar de Roblox (se usan si el rig no trae las suyas)
local DEFAULT_ANIMS = {
	idle = "rbxassetid://507766666",
	walk = "rbxassetid://507777826",
	run = "rbxassetid://507767714",
	jump = "rbxassetid://507765000",
	fall = "rbxassetid://507767968",
}

type Brain = {
	Diff: any,
	Tracks: { [string]: AnimationTrack },
	Cur: string?,
	Align: AlignOrientation?,
	Target: any?,
	SeenAt: number,
	NextShot: number,
	BurstLeft: number,
	StrafeDir: number,
	StrafeUntil: number,
	Path: { PathWaypoint }?,
	PathIdx: number,
	PathGoal: Vector3?,
	PathAt: number,
	Pathing: boolean,
	StuckPos: Vector3?,
	StuckAt: number,
	LastHurtFrom: Vector3?,
	LastHurtAt: number,
	Seq: number,
}

local bots: { any } = {}
local brains: { [any]: Brain } = {}
local byChar: { [Model]: any } = {}
local animIds: { [string]: string } = table.clone(DEFAULT_ANIMS)
local nextId = 0
local rng = Random.new()

local function folder(): Folder
	local f = workspace:FindFirstChild("GGBots")
	if not f then
		f = Instance.new("Folder")
		f.Name = "GGBots"
		f.Parent = workspace
	end
	return f :: Folder
end

local function describe(look: any): HumanoidDescription
	local d = Instance.new("HumanoidDescription")
	if look.Noob then
		local yellow, blue, green = Color3.fromRGB(245, 205, 48), Color3.fromRGB(13, 105, 172), Color3.fromRGB(75, 151, 75)
		d.HeadColor, d.LeftArmColor, d.RightArmColor = yellow, yellow, yellow
		d.TorsoColor = blue
		d.LeftLegColor, d.RightLegColor = green, green
	else
		d.HeadColor, d.LeftArmColor, d.RightArmColor, d.TorsoColor, d.LeftLegColor, d.RightLegColor = CLASSIC_SKIN, CLASSIC_SKIN, CLASSIC_SKIN, CLASSIC_SKIN, CLASSIC_SKIN, CLASSIC_SKIN
		d.HairAccessory = look.Hair
		d.Shirt = look.Shirt
		d.Pants = look.Pants
	end
	return d
end

-- Un rig R15 por aspecto, creado una vez y clonado en cada aparición
local templates: { [number]: Model | false } = {}
local function buildTemplate(i: number): Model?
	local look = LOOKS[i]
	local ok, model = pcall(function()
		return Players:CreateHumanoidModelFromDescription(describe(look), Enum.HumanoidRigType.R15)
	end)
	if not ok or not model then
		warn("[GunGame] Aspecto de bot no disponible:", look.Name, model)
		return nil
	end
	local m = model :: Model
	m:SetAttribute("GGNoob", look.Noob == true)
	print(string.format("[GunGame] Aspecto de bot listo: %s (pelo=%s camisa=%s pantalón=%s)", look.Name, tostring(m:FindFirstChildOfClass("Accessory") ~= nil), tostring(m:FindFirstChildOfClass("Shirt") ~= nil), tostring(m:FindFirstChildOfClass("Pants") ~= nil)))
	local animate = m:FindFirstChild("Animate")
	if animate then
		for _, sv in animate:GetChildren() do
			local a = sv:FindFirstChildOfClass("Animation")
			if a and DEFAULT_ANIMS[sv.Name] and a.AnimationId ~= "" then
				animIds[sv.Name] = a.AnimationId
			end
		end
	end
	for _, d in m:GetDescendants() do
		-- sin scripts ni capas de ropa (WrapTarget/WrapLayer llenan el registro de avisos y no se usan)
		if d:IsA("Script") or d:IsA("LocalScript") or d:IsA("WrapTarget") or d:IsA("WrapLayer") then
			d:Destroy()
		end
	end
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			-- los accesorios (pelo) no deben bloquear disparos ni empujar
			if d.Parent and d.Parent:IsA("Accessory") then
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
				d.Massless = true
			end
		end
	end
	return m
end

-- Devuelve el rig del aspecto pedido; si no se pudo crear, el siguiente que funcione
local function getTemplate(i: number?): Model?
	local start = i or 1
	for k = 0, #LOOKS - 1 do
		local idx = ((start - 1 + k) % #LOOKS) + 1
		local t = templates[idx]
		if t == nil then
			t = buildTemplate(idx) or false
			templates[idx] = t
		end
		if t then
			return t :: Model
		end
	end
	return nil
end

-- Prepara todos los aspectos (en segundo plano al arrancar el servidor)
local function warmTemplates()
	for i = 1, #LOOKS do
		getTemplate(i)
	end
end

local function brainOf(bot: any): Brain
	local b = brains[bot]
	if not b then
		b = {
			Diff = DIFF[GameConfig.Bots.Difficulty] or DIFF.Normal,
			Tracks = {},
			Cur = nil,
			Align = nil,
			Target = nil,
			SeenAt = 0,
			NextShot = 0,
			BurstLeft = 0,
			StrafeDir = 1,
			StrafeUntil = 0,
			Path = nil,
			PathIdx = 1,
			PathGoal = nil,
			PathAt = 0,
			Pathing = false,
			StuckPos = nil,
			StuckAt = 0,
			LastHurtFrom = nil,
			LastHurtAt = 0,
			Seq = 0,
		}
		brains[bot] = b
	end
	return b
end

-- Métodos con la misma firma que Player
local BotMethods = {}
BotMethods.__index = BotMethods

function BotMethods.LoadCharacter(self: any)
	local old = self.Character
	if old then
		byChar[old] = nil
		old:Destroy()
		self.Character = nil
	end
	local base = getTemplate(self.Look)
	if not base then
		error("sin rig de bot")
	end
	local char = (base :: Model):Clone()
	char.Name = self.Name
	char:SetAttribute("GGUserId", self.UserId)
	char:SetAttribute("GGBot", true)
	local hum = char:FindFirstChildOfClass("Humanoid") :: Humanoid
	hum.DisplayName = self.DisplayName
	-- tono de piel variado (el noob clásico conserva sus colores)
	local bc = char:FindFirstChildOfClass("BodyColors")
	if bc and not char:GetAttribute("GGNoob") then
		local skin = self.Skin
		bc.HeadColor3, bc.LeftArmColor3, bc.RightArmColor3 = skin, skin, skin
		bc.TorsoColor3, bc.LeftLegColor3, bc.RightLegColor3 = skin, skin, skin
	end
	local hrp = char:FindFirstChild("HumanoidRootPart") :: BasePart
	local att = Instance.new("Attachment")
	att.Name = "GGBotAim"
	att.Parent = hrp
	local align = Instance.new("AlignOrientation")
	align.Mode = Enum.OrientationAlignmentMode.OneAttachment
	align.Attachment0 = att
	align.MaxTorque = 1e6
	align.Responsiveness = 40
	align.Enabled = false
	align.Parent = hrp
	char.Parent = folder()
	pcall(function()
		hrp:SetNetworkOwner(nil) -- el servidor mueve a los bots
	end)
	local b = brainOf(self)
	b.Align = align
	b.Tracks = {}
	b.Cur = nil
	b.Target = nil
	b.Path = nil
	b.BurstLeft = 0
	local animator = hum:FindFirstChildOfClass("Animator") or Instance.new("Animator", hum)
	for name, id in animIds do
		local a = Instance.new("Animation")
		a.AnimationId = id
		local ok, track = pcall(function()
			return (animator :: Animator):LoadAnimation(a)
		end)
		if ok and track then
			b.Tracks[name] = track
		end
	end
	byChar[char] = self
	self.Character = char
end

function BotMethods.Kick(_self: any, _msg: string?) end
function BotMethods.GetAttribute(self: any, k: string): any
	return self._attrs[k]
end
function BotMethods.SetAttribute(self: any, k: string, v: any)
	self._attrs[k] = v
end

local function newBot(i: number): any
	nextId += 1
	local name = NAMES[((nextId - 1) % #NAMES) + 1]
	local bot = setmetatable({
		IsBot = true,
		UserId = -1000 - nextId,
		Name = "Bot" .. nextId,
		DisplayName = name .. " [BOT]",
		Parent = Players,
		Character = nil,
		Skin = SKIN[rng:NextInteger(1, #SKIN)],
		Look = ((i - 1) % #LOOKS) + 1,
		_attrs = {},
	}, BotMethods)
	return bot
end

-- Crea bots hasta llegar a GameConfig.Bots.FillTo participantes (máximo MaxPlayers)
function Bots.Fill(realCount: number): { any }
	Bots.Clear()
	local cfg = GameConfig.Bots
	if not cfg.Enabled then
		return {}
	end
	local want = math.clamp(cfg.FillTo, 0, GameConfig.MaxPlayers) - realCount
	if want <= 0 then
		return {}
	end
	if not getTemplate() then
		return {}
	end
	local out = {}
	for i = 1, want do
		local b = newBot(i)
		table.insert(bots, b)
		table.insert(out, b)
	end
	return out
end

-- Quita los personajes (fin de partida) pero conserva los bots para la pantalla de resultados
function Bots.Despawn()
	for _, b in bots do
		if b.Character then
			byChar[b.Character] = nil
			b.Character:Destroy()
			b.Character = nil
		end
	end
end

function Bots.Clear()
	Bots.Despawn()
	for _, b in bots do
		b.Parent = nil
	end
	bots, brains, byChar = {}, {}, {}
end

function Bots.FromCharacter(model: Instance?): any?
	return if model then byChar[model :: any] else nil
end

function Bots.ByUserId(id: number): any?
	for _, b in bots do
		if b.UserId == id then
			return b
		end
	end
	return nil
end

function Bots.Characters(): { Model }
	local out = {}
	for _, b in bots do
		if b.Character then
			table.insert(out, b.Character)
		end
	end
	return out
end

function Bots.List(): { any }
	return bots
end

function Bots.IsBot(p: any): boolean
	return type(p) == "table" and p.IsBot == true
end

-- Acontecimientos que el servidor manda "al cliente" del bot (los usa la IA)
function Bots.OnEvent(bot: any, data: any)
	if data.k == "Hurt" and typeof(data.from) == "Vector3" then
		local b = brainOf(bot)
		b.LastHurtFrom = data.from
		b.LastHurtAt = os.clock()
	end
end

---------------------------------------------------------------- IA

local function alive(p: any): (Model?, Humanoid?, BasePart?)
	local char = p.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not char or not hum or not hrp or hum.Health <= 0 then
		return nil
	end
	return char, hum, hrp
end

-- Rayo que atraviesa decoración sin colisión. Devuelve el primer impacto sólido o de personaje.
local function cast(origin: Vector3, dir: Vector3, exclude: { Instance }): RaycastResult?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.IgnoreWater = true
	local list = table.clone(exclude)
	local fx = workspace:FindFirstChild("EffectsContainer")
	if fx then
		table.insert(list, fx)
	end
	local from = origin
	local left = dir
	for _ = 1, 4 do
		params.FilterDescendantsInstances = list
		local r = workspace:Raycast(from, left, params)
		if not r then
			return nil
		end
		local model = r.Instance:FindFirstAncestorOfClass("Model")
		local isChar = model ~= nil and model:FindFirstChildOfClass("Humanoid") ~= nil
		if r.Instance.CanCollide or isChar then
			return r
		end
		table.insert(list, r.Instance)
		local travelled = (r.Position - from).Magnitude
		from = r.Position
		left = left.Unit * math.max(left.Magnitude - travelled, 0.1)
	end
	return nil
end

local function canSee(eye: Vector3, myChar: Model, targetChar: Model, point: Vector3): boolean
	local r = cast(eye, point - eye, { myChar })
	return r == nil or r.Instance:IsDescendantOf(targetChar)
end

local function setAnim(b: Brain, name: string, speed: number)
	local t = b.Tracks[name]
	if not t then
		return
	end
	if b.Cur ~= name then
		local old = b.Cur and b.Tracks[b.Cur]
		if old then
			old:Stop(0.2)
		end
		t:Play(0.2)
		b.Cur = name
	end
	t:AdjustSpeed(speed)
end

local function animate(b: Brain, hum: Humanoid, hrp: BasePart)
	local v = hrp.AssemblyLinearVelocity
	local speed = Vector3.new(v.X, 0, v.Z).Magnitude
	local st = hum:GetState()
	if st == Enum.HumanoidStateType.Freefall then
		setAnim(b, "fall", 1)
	elseif st == Enum.HumanoidStateType.Jumping then
		setAnim(b, "jump", 1)
	elseif speed > 18 then
		setAnim(b, "run", speed / 20)
	elseif speed > 0.8 then
		setAnim(b, "walk", math.max(speed / 14.5, 0.4))
	else
		setAnim(b, "idle", 1)
	end
end

-- Elige objetivo: rival vivo con línea de visión, dentro del campo de visión (o muy cerca / que nos dispara)
local function pickTarget(bot: any, b: Brain, char: Model, hrp: BasePart, eye: Vector3, range: number): (any?, Vector3?)
	local look = hrp.CFrame.LookVector
	local cands = {}
	for op in ctx.Progression.Participants() do
		if op ~= bot then
			local ochar, _, ohrp = alive(op)
			if ochar and ohrp and not ochar:FindFirstChild("SpawnProtection") then
				local d = (ohrp.Position - hrp.Position).Magnitude
				if d <= range then
					table.insert(cands, { p = op, char = ochar, hrp = ohrp, d = d, score = if Bots.IsBot(op) then d * 1.6 else d })
				end
			end
		end
	end
	table.sort(cands, function(a, c)
		return a.score < c.score -- los jugadores reales tienen prioridad sobre otros bots
	end)
	local hurt = os.clock() - b.LastHurtAt < 2
	for i = 1, math.min(#cands, 4) do
		local c = cands[i]
		local to = c.hrp.Position - hrp.Position
		local flat = Vector3.new(to.X, 0, to.Z)
		local inFov = flat.Magnitude < 1 or look:Dot(flat.Unit) > b.Diff.Fov
		local noticed = inFov or c.d < 14 or (hurt and b.LastHurtFrom and (b.LastHurtFrom - c.hrp.Position).Magnitude < 12) or c.p == b.Target
		if noticed then
			local head = c.char:FindFirstChild("Head") :: BasePart?
			local aimPt = if head then head.Position else c.hrp.Position
			if canSee(eye, char, c.char, aimPt) or canSee(eye, char, c.char, c.hrp.Position) then
				return c.p, c.hrp.Position
			end
		end
	end
	return nil
end

local function nearestEnemyPos(bot: any, from: Vector3): Vector3?
	local best, bestD = nil, math.huge
	for op in ctx.Progression.Participants() do
		if op ~= bot then
			local _, _, ohrp = alive(op)
			if ohrp then
				local d = (ohrp.Position - from).Magnitude
				if d < bestD then
					best, bestD = ohrp.Position, d
				end
			end
		end
	end
	return best
end

local function requestPath(b: Brain, from: Vector3, goal: Vector3)
	if b.Pathing then
		return
	end
	b.Pathing = true
	b.PathAt = os.clock()
	task.spawn(function()
		local path = PathfindingService:CreatePath({ AgentRadius = 2, AgentHeight = 5.5, AgentCanJump = true, WaypointSpacing = 6 })
		local ok = pcall(function()
			path:ComputeAsync(from, goal)
		end)
		if ok and path.Status == Enum.PathStatus.Success then
			b.Path = path:GetWaypoints()
			b.PathIdx = 2
		else
			b.Path = nil
		end
		b.PathGoal = goal
		b.Pathing = false
	end)
end

-- Dirección con error de puntería según la dificultad
local function aimDir(b: Brain, origin: Vector3, point: Vector3): Vector3
	local base = CFrame.lookAt(origin, point)
	local acc = b.Diff.Accuracy * (if Bots.IsBot(b.Target) then GameConfig.Bots.VsBotAccuracy else 1)
	local err = if rng:NextNumber() < acc then rng:NextNumber() * 0.5 else 1.8 + rng:NextNumber() * 4
	local a = rng:NextNumber() * math.pi * 2
	local r = math.rad(err)
	return (base * CFrame.Angles(math.sin(a) * r, math.cos(a) * r, 0)).LookVector
end

local function spreadDir(dir: Vector3, deg: number): Vector3
	if deg <= 0 then
		return dir
	end
	local base = CFrame.lookAt(Vector3.zero, dir)
	local r = math.rad(deg) * math.sqrt(rng:NextNumber())
	local a = rng:NextNumber() * math.pi * 2
	return (base * CFrame.Angles(math.sin(a) * r, math.cos(a) * r, 0)).LookVector
end

local function shoot(bot: any, b: Brain, char: Model, eye: Vector3, target: any, def: any)
	local tchar = target.Character :: Model
	local thrp = tchar:FindFirstChild("HumanoidRootPart") :: BasePart
	local head = tchar:FindFirstChild("Head") :: BasePart?
	local torso = (tchar:FindFirstChild("UpperTorso") or thrp) :: BasePart
	local point = if head and rng:NextNumber() < b.Diff.Head then head.Position else torso.Position
	if def.Mode == "projectile" then
		-- adelanto y compensación de la caída del proyectil
		local speed = def.ProjectileSpeed or 120
		local t = (point - eye).Magnitude / speed
		point += thrp.AssemblyLinearVelocity * t * 0.6
		point += Vector3.new(0, 0.5 * (def.ProjectileGravity or 0) * t * t, 0)
	end
	local dir = aimDir(b, eye, point)
	local origin = eye + dir * 0.5
	local dirs = {}
	local count = if def.Mode == "pellet" then def.Pellets or 1 else 1
	for i = 1, count do
		dirs[i] = if def.Mode == "pellet" then spreadDir(dir, def.Spread * 0.8) else dir
	end
	local hits = {}
	if def.Mode ~= "projectile" and def.Mode ~= "final" and def.Mode ~= "knives" then
		for i, d in dirs do
			local r = cast(origin, d * def.Range, { char })
			if r then
				local m = r.Instance:FindFirstAncestorOfClass("Model")
				if m and m:FindFirstChildOfClass("Humanoid") then
					table.insert(hits, { i = i, p = r.Instance, x = r.Position })
				end
			end
		end
	end
	Bots.Fire(bot, b, origin, dirs, hits)
end

function Bots.Fire(bot: any, b: Brain, origin: Vector3, dirs: { Vector3 }, hits: { any })
	ctx.Combat.ServerFire(bot, origin, dirs, hits)
end

local function think(bot: any, b: Brain, now: number)
	local char, hum, hrp = alive(bot)
	if not char or not hum or not hrp then
		return
	end
	animate(b, hum, hrp)
	if not ctx.Match.IsLive() or hrp.Anchored then
		return
	end
	local level = ctx.Progression.Level(bot)
	local def = WeaponConfig.Get(level)
	local head = char:FindFirstChild("Head") :: BasePart?
	local eye = if head then head.Position else hrp.Position + Vector3.new(0, 1.5, 0)
	local melee = def.Mode == "final" or def.Mode == "knives"
	local sight = math.min(def.Range, 260)
	if melee then
		sight = 160
	end
	local target, tpos = pickTarget(bot, b, char, hrp, eye, sight)
	if target ~= b.Target then
		b.Target = target
		b.SeenAt = now
		b.BurstLeft = 0
	end
	local ammo, mag = ctx.Combat.Ammo(bot)
	local reloading = ctx.Combat.IsReloading(bot)
	if not reloading and def.Reload > 0 and (ammo <= 0 or (not target and ammo < mag * 0.4)) then
		ctx.Combat.ServerAction(bot, "Reload")
	end

	local moveTo: Vector3? = nil
	local speed = GameConfig.WalkSpeed * (def.MoveMult or 1)
	if target and tpos then
		local to = tpos - hrp.Position
		local flat = Vector3.new(to.X, 0, to.Z)
		local dist = flat.Magnitude
		local fwd = if dist > 0.1 then flat.Unit else hrp.CFrame.LookVector
		-- mirar al objetivo
		hum.AutoRotate = false
		if b.Align then
			b.Align.CFrame = CFrame.lookAt(Vector3.zero, fwd)
			b.Align.Enabled = true
		end
		-- distancia ideal según el arma
		local ideal = if melee then 2 elseif def.Range < 90 then 9 elseif def.Range >= 450 then 60 else 28
		if now > b.StrafeUntil then
			b.StrafeDir = if rng:NextNumber() < 0.5 then -1 else 1
			b.StrafeUntil = now + 0.5 + rng:NextNumber() * 1.1
		end
		local right = fwd:Cross(Vector3.yAxis)
		local approach = math.clamp((dist - ideal) / 10, -1, 1)
		local strafe = if melee then 0.25 else b.Diff.Strafe
		local mv = fwd * approach + right * b.StrafeDir * strafe
		if mv.Magnitude > 0.05 then
			moveTo = hrp.Position + mv.Unit * 6
		end
		if melee then
			speed = GameConfig.SprintSpeed
		end
		-- disparar tras el tiempo de reacción
		if now - b.SeenAt >= b.Diff.Reaction and now >= b.NextShot and not reloading then
			if melee then
				if (tpos - eye).Magnitude <= def.Range then
					shoot(bot, b, char, eye, target, def)
					b.NextShot = now + WeaponConfig.Interval(def) * 1.05
				end
			elseif ammo > 0 then
				shoot(bot, b, char, eye, target, def)
				if def.Mode == "burst" then
					if b.BurstLeft <= 0 then
						b.BurstLeft = (def.Burst or 3) - 1
					else
						b.BurstLeft -= 1
					end
					b.NextShot = now + (if b.BurstLeft > 0 then 1 / (def.BurstRate or 12) else WeaponConfig.Interval(def) * 1.05)
				else
					-- semiautomáticas: pausa humana extra entre disparos
					local extra = if def.Mode == "semi" or def.Mode == "charge" then 0.12 + rng:NextNumber() * 0.25 else 0
					b.NextShot = now + WeaponConfig.Interval(def) * 1.05 + extra
				end
			elseif dist < GameConfig.MeleeRange - 0.5 then
				-- sin balas y pegado al rival: golpe cuerpo a cuerpo
				ctx.Combat.ServerAction(bot, "Melee", fwd)
				b.NextShot = now + GameConfig.MeleeCooldown
			end
		end
		b.Path = nil
	else
		hum.AutoRotate = true
		if b.Align then
			b.Align.Enabled = false
		end
		speed = GameConfig.SprintSpeed
		local goal = nearestEnemyPos(bot, hrp.Position)
		if not goal then
			local spawns = ctx.Map.Spawns()
			if #spawns > 0 then
				goal = spawns[rng:NextInteger(1, #spawns)].Position
			end
		end
		if goal then
			local stale = not b.Path or not b.PathGoal or (b.PathGoal - goal).Magnitude > 20 or now - b.PathAt > 4
			if stale and now - b.PathAt > 1.2 then
				requestPath(b, hrp.Position, goal)
			end
			local wps = b.Path
			if wps and wps[b.PathIdx] then
				local wp = wps[b.PathIdx]
				local flat = Vector3.new(wp.Position.X - hrp.Position.X, 0, wp.Position.Z - hrp.Position.Z)
				if flat.Magnitude < 3 then
					b.PathIdx += 1
					wp = wps[b.PathIdx] or wp
				end
				if wp.Action == Enum.PathWaypointAction.Jump then
					hum.Jump = true
				end
				moveTo = wp.Position
			else
				moveTo = goal
			end
		end
	end
	hum.WalkSpeed = speed
	if moveTo then
		hum:MoveTo(moveTo)
		-- atascado: saltar y recalcular
		if not b.StuckPos or (hrp.Position - b.StuckPos).Magnitude > 2 then
			b.StuckPos = hrp.Position
			b.StuckAt = now
		elseif now - b.StuckAt > 1.2 then
			hum.Jump = true
			b.Path = nil
			b.PathAt = 0
			b.StrafeDir = -b.StrafeDir
			b.StuckAt = now
		end
	else
		hum:MoveTo(hrp.Position)
	end
end

function Bots.Init(c: any)
	ctx = c
end

function Bots.Start()
	task.spawn(warmTemplates) -- prepara los aspectos antes de la primera partida
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.1 or #bots == 0 then
			return
		end
		acc = 0
		local now = os.clock()
		for _, bot in bots do
			local ok, err = pcall(think, bot, brainOf(bot), now)
			if not ok then
				warn("[GunGame] Bot:", err)
			end
		end
	end)
end

return Bots
