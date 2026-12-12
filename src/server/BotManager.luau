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
local WeaponRig = require(Shared.WeaponRig)

local Bots = {}
local ctx: any

-- Dificultades. Puntería "humana": al ver a un rival el bot empieza desviado (Start, en grados) y va
-- corrigiendo con el tiempo (Settle = segundos para reducir el error a ~1/3) hasta un mínimo (Floor);
-- cada disparo suma temblor (Jitter) y retroceso acumulado (Recoil por disparo seguido). Los rivales
-- que se mueven y el propio movimiento del bot añaden error. Miss = desvío extra en studs (cuenta
-- sobre todo de cerca). Reaction = segundos antes de disparar.
-- Turn = giro máximo del cuerpo (rad/s): el bot no se da la vuelta al instante y solo dispara cuando
-- ya mira al rival (FaceDeg). Cover = probabilidad de buscar cobertura al recargar o con poca vida.
-- Ningún bot sabe dónde está un rival que no ha visto u oído: va a la última posición conocida o patrulla.
local DIFF = {
	Facil = { Reaction = 1.1, Start = 9, Settle = 1.3, Floor = 2.6, Jitter = 1.5, Recoil = 0.45, Miss = 1.6, Head = 0.05, Fov = 0.2, Strafe = 0.5, Turn = 4, FaceDeg = 12, Cover = 0.2 },
	Normal = { Reaction = 0.8, Start = 7.5, Settle = 1.0, Floor = 2.0, Jitter = 1.2, Recoil = 0.4, Miss = 1.2, Head = 0.1, Fov = 0.05, Strafe = 0.8, Turn = 6, FaceDeg = 15, Cover = 0.45 },
	Dificil = { Reaction = 0.5, Start = 5.5, Settle = 0.6, Floor = 1.0, Jitter = 0.7, Recoil = 0.25, Miss = 0.9, Head = 0.2, Fov = -0.15, Strafe = 1, Turn = 8, FaceDeg = 18, Cover = 0.7 },
	Experto = { Reaction = 0.35, Start = 4.5, Settle = 0.45, Floor = 0.7, Jitter = 0.5, Recoil = 0.2, Miss = 0.7, Head = 0.28, Fov = -0.35, Strafe = 1, Turn = 10, FaceDeg = 20, Cover = 0.85 },
}
Bots.Difficulties = DIFF

local NAMES = { "Halcón", "Cobra", "Lince", "Tormenta", "Sombra", "Fénix", "Coyote", "Raptor", "Titán", "Vórtice", "Jaguar", "Centella", "Granito", "Brasa" }
-- Aspecto: avatares típicos de Roblox con objetos gratuitos del catálogo oficial.
-- Pelo: Pal Hair ("pelo tocino") 63690008 · Brown Charmer Hair 376548738 · Lavender Updo 451220849
-- Ropa por defecto: Green Jersey 382538059 · Black Jeans with Sneakers 382538503 · Jean Shorts 382537806
-- Si algún id falla al crear el avatar, se usa el siguiente aspecto (al final, el "noob" clásico sin objetos).
-- Aspectos de jugador corriente (sin "noob"): combinan pelo, camiseta (prenda del catálogo o color
-- liso en el torso), pantalón y tono de piel, para que no haya dos bots iguales a simple vista.
local TEE = { Color3.fromRGB(35, 37, 42), Color3.fromRGB(32, 64, 128), Color3.fromRGB(128, 34, 38), Color3.fromRGB(72, 84, 60), Color3.fromRGB(225, 225, 228), Color3.fromRGB(196, 120, 40) }
local LOOKS = {
	{ Name = "Tocino", Hair = "63690008", Shirt = 382538059, Pants = 382538503, Skin = 1 },
	{ Name = "Tocina", Hair = "451220849", Shirt = 382538059, Pants = 382537806, Skin = 5 },
	{ Name = "Charmer", Hair = "376548738", Shirt = 382538059, Pants = 382538503, Skin = 3 },
	{ Name = "CamisetaNegra", Hair = "376548738", Tee = 1, Pants = 382538503, Skin = 2 },
	{ Name = "CamisetaAzul", Hair = "63690008", Tee = 2, Pants = 382537806, Skin = 4 },
	{ Name = "CamisetaRoja", Hair = "451220849", Tee = 3, Pants = 382538503, Skin = 1 },
	{ Name = "CamisetaOliva", Hair = "376548738", Tee = 4, Pants = 382538503, Skin = 5 },
	{ Name = "CamisetaBlanca", Hair = "63690008", Tee = 5, Pants = 382537806, Skin = 3 },
	{ Name = "CamisetaNaranja", Hair = "451220849", Tee = 6, Pants = 382538503, Skin = 2 },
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
	ReactAt: number,
	AimErr: Vector2,
	AimAt: number,
	Streak: number,
	PauseUntil: number,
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
	LastSeenPos: Vector3?,
	LastSeenAt: number,
	PatrolGoal: Vector3?,
	PatrolUntil: number,
	CoverPos: Vector3?,
	CoverAt: number,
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
	local skin = SKIN[look.Skin or 1]
	d.HeadColor, d.LeftArmColor, d.RightArmColor, d.TorsoColor, d.LeftLegColor, d.RightLegColor = skin, skin, skin, skin, skin, skin
	if look.Tee then
		d.TorsoColor = TEE[look.Tee]
	end
	d.HairAccessory = look.Hair or ""
	d.Shirt = look.Shirt or 0
	d.Pants = look.Pants or 0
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
			ReactAt = 0,
			AimErr = Vector2.zero,
			AimAt = 0,
			Streak = 0,
			PauseUntil = 0,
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
			LastSeenPos = nil,
			LastSeenAt = 0,
			PatrolGoal = nil,
			PatrolUntil = 0,
			CoverPos = nil,
			CoverAt = 0,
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
	local hrp = char:FindFirstChild("HumanoidRootPart") :: BasePart
	local att = Instance.new("Attachment")
	att.Name = "GGBotAim"
	att.Parent = hrp
	local align = Instance.new("AlignOrientation")
	align.Mode = Enum.OrientationAlignmentMode.OneAttachment
	align.Attachment0 = att
	align.MaxTorque = 1e6
	align.Responsiveness = 18
	align.Enabled = false
	align.Parent = hrp
	char.Parent = folder()
	pcall(function()
		hrp:SetNetworkOwner(nil) -- el servidor mueve a los bots
	end)
	local b = brainOf(self)
	align.MaxAngularVelocity = b.Diff.Turn or 6 -- giro limitado: tarda en encarar al rival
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

local lookOffset = rng:NextInteger(0, 8)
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
		Look = ((i - 1 + lookOffset) % #LOOKS) + 1,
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

-- Adónde ir sin rival a la vista, solo con lo que el bot sabe: última posición donde vio a alguien
-- (8 s), de dónde le dispararon (5 s) o un punto de patrulla al azar (aparición), sin «ver» a través
-- de las paredes. Sustituye al antiguo «ir al enemigo más cercano», que era información imposible.
local function knownGoal(b: Brain, from: Vector3, now: number): Vector3?
	if b.LastSeenPos and now - b.LastSeenAt < 8 and (b.LastSeenPos - from).Magnitude > 4 then
		return b.LastSeenPos
	end
	if b.LastHurtFrom and now - b.LastHurtAt < 5 then
		return b.LastHurtFrom
	end
	if not b.PatrolGoal or now > b.PatrolUntil or (b.PatrolGoal - from).Magnitude < 6 then
		local spawns = ctx.Map.Spawns()
		if #spawns > 0 then
			b.PatrolGoal = spawns[rng:NextInteger(1, #spawns)].Position
			b.PatrolUntil = now + 10 + rng:NextNumber() * 8
		end
	end
	return b.PatrolGoal
end

-- Cobertura: punto cercano (6–12 studs) que el rival no puede ver desde su cabeza
local function findCover(char: Model, hrp: BasePart, tchar: Model, teye: Vector3): Vector3?
	local best, bestScore = nil, math.huge
	for i = 0, 7 do
		local a = i * math.pi / 4 + rng:NextNumber() * 0.3
		local d = 6 + rng:NextNumber() * 6
		local p = hrp.Position + Vector3.new(math.cos(a) * d, 0, math.sin(a) * d)
		-- el camino hasta el punto debe estar libre y el punto, tapado para el rival
		local path = cast(hrp.Position, p - hrp.Position, { char, tchar })
		if not path then
			local r = cast(teye, p - teye, { char, tchar })
			if r and (r.Position - p).Magnitude > 1.5 then
				local score = d + (p - teye).Magnitude * -0.05
				if score < bestScore then
					best, bestScore = p, score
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

-- error inicial al adquirir un objetivo: dirección aleatoria, magnitud según la dificultad
local function newAimError(b: Brain)
	local a = rng:NextNumber() * math.pi * 2
	local m = b.Diff.Start * (0.6 + rng:NextNumber() * 0.6)
	b.AimErr = Vector2.new(math.cos(a), math.sin(a)) * m
	b.AimAt = os.clock()
	b.Streak = 0
end

-- el error se corrige poco a poco mientras el bot sigue al rival
local function settleAim(b: Brain)
	local now = os.clock()
	local dt = math.min(now - b.AimAt, 0.5)
	b.AimAt = now
	local floor = b.Diff.Floor
	local mag = b.AimErr.Magnitude
	if mag > floor then
		local k = math.exp(-dt * 1.1 / b.Diff.Settle)
		local nm = floor + (mag - floor) * k
		b.AimErr = b.AimErr.Unit * nm
	end
	-- deriva lenta: la mano nunca está quieta del todo
	local a = rng:NextNumber() * math.pi * 2
	b.AimErr += Vector2.new(math.cos(a), math.sin(a)) * floor * 0.25 * dt * 4
	if b.AimErr.Magnitude > b.Diff.Start * 1.3 then
		b.AimErr = b.AimErr.Unit * b.Diff.Start * 1.3
	end
end

-- Dirección con error de puntería humano (en grados)
local function aimDir(b: Brain, origin: Vector3, point: Vector3, targetVel: Vector3, selfMoving: boolean): Vector3
	-- desvío en studs (además del angular): de cerca una persona tampoco acierta siempre
	local look = CFrame.lookAt(origin, point)
	local pa = rng:NextNumber() * math.pi * 2
	local pr = (b.Diff.Miss or 1) * math.sqrt(rng:NextNumber())
	local base = CFrame.lookAt(origin, point + look.RightVector * math.cos(pa) * pr + look.UpVector * math.sin(pa) * pr)
	local d = b.Diff
	-- rival en movimiento lateral: más difícil de seguir
	local lateral = targetVel - base.LookVector * targetVel:Dot(base.LookVector)
	local extra = math.min(lateral.Magnitude * 0.12, 2.5) + (if selfMoving then 0.6 else 0) + math.min(b.Streak * d.Recoil, 3)
	local ja = rng:NextNumber() * math.pi * 2
	local jr = d.Jitter * math.sqrt(rng:NextNumber())
	local err = b.AimErr + Vector2.new(math.cos(ja), math.sin(ja)) * (jr + extra * rng:NextNumber())
	if Bots.IsBot(b.Target) then
		err /= GameConfig.Bots.VsBotAccuracy -- entre bots fallan más
	end
	return (base * CFrame.Angles(math.rad(err.Y), math.rad(err.X), 0)).LookVector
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
	local hrp = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local selfMoving = hrp ~= nil and hrp.AssemblyLinearVelocity.Magnitude > 4
	local dir = aimDir(b, eye, point, thrp.AssemblyLinearVelocity, selfMoving)
	b.Streak += 1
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
	if target and tpos then
		b.LastSeenPos = tpos
		b.LastSeenAt = now
	end
	if target ~= b.Target then
		b.Target = target
		b.SeenAt = now
		b.ReactAt = now + b.Diff.Reaction * (0.75 + rng:NextNumber() * 0.6)
		b.BurstLeft = 0
		if target then
			newAimError(b)
		end
	elseif target then
		settleAim(b)
	end
	-- brazos y arma siguen la altura del objetivo
	local pitch = 0
	if target and tpos then
		local to = tpos - eye
		pitch = math.atan2(to.Y, Vector3.new(to.X, 0, to.Z).Magnitude)
	end
	if math.abs(pitch - ((b :: any).Pitch or 0)) > 0.06 then
		(b :: any).Pitch = pitch
		WeaponRig.SetPitch(char, pitch)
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
		-- recargando o con poca vida: buscar cobertura (según la dificultad) en vez de quedarse plantado
		local low = hum.Health < hum.MaxHealth * 0.4
		if not melee and (reloading or low) then
			if now - b.CoverAt > 1.2 then
				b.CoverAt = now
				local tchar = target.Character :: Model?
				local th = tchar and tchar:FindFirstChild("Head") :: BasePart?
				b.CoverPos = if tchar and th and rng:NextNumber() < (b.Diff.Cover or 0.4) then findCover(char, hrp, tchar, th.Position) else nil
			end
			if b.CoverPos then
				moveTo = b.CoverPos
				speed = GameConfig.SprintSpeed
			end
		else
			b.CoverPos = nil
		end
		if melee then
			speed = GameConfig.SprintSpeed
		end
		-- disparar tras el tiempo de reacción
		-- soltar el gatillo de vez en cuando (ráfagas cortas, como una persona) y recuperar el retroceso
		if b.Streak >= 4 and rng:NextNumber() < 0.18 then
			b.PauseUntil = now + 0.25 + rng:NextNumber() * 0.45
			b.Streak = 0
		end
		-- solo dispara si su cuerpo ya mira al rival (el giro está limitado por la dificultad)
		local facing = hrp.CFrame.LookVector
		local facingDot = Vector3.new(facing.X, 0, facing.Z).Unit:Dot(fwd)
		local faced = facingDot >= math.cos(math.rad(b.Diff.FaceDeg or 15))
		if faced and now >= b.ReactAt and now >= b.PauseUntil and now >= b.NextShot and not reloading then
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
		speed = if b.LastSeenPos and now - b.LastSeenAt < 8 then GameConfig.SprintSpeed else GameConfig.WalkSpeed
		local goal = knownGoal(b, hrp.Position, now)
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
