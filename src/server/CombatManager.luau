--!strict
-- CombatManager: combate arcade autoritativo.
--  * El cliente propone disparos (origen, direcciones e impactos que vio); el servidor comprueba
--    partida, vida, equipamiento, cadencia (token bucket), munición, recarga, secuencia (anti
--    repetición), origen cerca de la cabeza, alcance, ángulo, posición del objetivo y línea de visión.
--  * Proyectiles arcade simulados en el servidor. Contacto cuerpo a cuerpo con cono y enfriamiento.
--  * Créditos de baja: una sola vez por vida (Humanoid.Died), al último atacante en 8 s.
--  * Regeneración de vida, zonas fuera del mapa, radar de actividad y arma visible en la mano.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Root = ReplicatedStorage:WaitForChild("GunGame")
local Shared = Root:WaitForChild("Shared")
local GameConfig = require(Shared.GameConfig)
local Rules = require(Shared.Rules)
local WeaponConfig = require(Shared.WeaponConfig)
local WeaponRig = require(Shared.WeaponRig)
local UIConfig = require(Shared.UIConfig)
local Remotes = require(Shared.Remotes)

local Combat = {}
local ctx: any

type WState = {
	Level: number,
	Ammo: number,
	ReloadUntil: number,
	Tokens: number,
	LastTokenT: number,
	LastFire: number,
	LastMelee: number,
	LastSeq: number,
	LastDamaged: number,
	LastShotT: number,
	OobSince: number?,
}
type HitRec = { Attacker: Player, Info: any, T: number }

local wstate: { [Player]: WState } = {}
local lastHit: { [Player]: HitRec } = {}
-- daño recibido por víctima y atacante (para asistencias)
local dmgLog: { [Player]: { [Player]: { { a: number, t: number } } } } = {}
local deathHandled: { [Humanoid]: boolean } = {}

type Proj = { Owner: Player, Pos: Vector3, Vel: Vector3, Level: number, ShotId: string, T0: number, Dist: number }
local projectiles: { Proj } = {}

local function weaponsFolder(): Instance
	return Root:WaitForChild("Assets"):WaitForChild("Weapons")
end

local function aliveChar(p: Player): (Model?, Humanoid?, BasePart?)
	local char = p.Character
	if not char then
		return nil
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local hrp = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hum or not hrp or hum.Health <= 0 then
		return nil
	end
	return char, hum, hrp
end

local function getW(p: Player): WState
	local w = wstate[p]
	if not w then
		local lvl = ctx.Progression.Level(p)
		w = {
			Level = lvl,
			Ammo = WeaponConfig.Get(lvl).Mag,
			ReloadUntil = 0,
			Tokens = 2,
			LastTokenT = os.clock(),
			LastFire = 0,
			LastMelee = 0,
			LastSeq = 0,
			LastDamaged = 0,
			LastShotT = 0,
		}
		wstate[p] = w
	end
	return w
end

local function characterList(): { Instance }
	local list: { Instance } = {}
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(list, p.Character)
		end
	end
	for _, c in ctx.Bots.Characters() do
		table.insert(list, c)
	end
	local fx = workspace:FindFirstChild("EffectsContainer")
	if fx then
		table.insert(list, fx)
	end
	return list
end

-- ¿Hay geometría del mapa entre a y b?
local function blocked(a: Vector3, b: Vector3): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = characterList()
	params.IgnoreWater = true
	local dir = b - a
	local mag = dir.Magnitude
	if mag < 0.5 then
		return false
	end
	local r = workspace:Raycast(a, dir.Unit * math.max(mag - 1, 0.1), params)
	return r ~= nil and r.Instance.CanCollide
end

local function targetOf(part: Instance?): (Player?, Humanoid?)
	if typeof(part) ~= "Instance" or not (part :: Instance):IsA("BasePart") then
		return nil
	end
	local model = (part :: Instance):FindFirstAncestorOfClass("Model")
	if not model then
		return nil
	end
	local pl = Players:GetPlayerFromCharacter(model) or ctx.Bots.FromCharacter(model)
	local hum = model:FindFirstChildOfClass("Humanoid")
	if not pl or not hum or hum.Health <= 0 or not ctx.Progression.IsParticipant(pl) then
		return nil
	end
	return pl, hum
end

-- Aplica daño validado. Respeta la protección de aparición (ForceField bloquea TakeDamage).
function Combat.Damage(attacker: Player, victim: Player, hum: Humanoid, amount: number, info: any)
	if attacker == victim or not ctx.Match.IsLive() then
		return
	end
	if hum.Parent and hum.Parent:FindFirstChildOfClass("ForceField") then
		ctx.Announcement.Event(attacker, { k = "Hit", shield = true })
		return
	end
	lastHit[victim] = { Attacker = attacker, Info = info, T = os.clock() }
	local log = dmgLog[victim]
	if not log then
		log = {}
		dmgLog[victim] = log
	end
	local list = log[attacker]
	if not list then
		list = {}
		log[attacker] = list
	end
	table.insert(list, { a = math.min(amount, hum.Health), t = os.clock() })
	if #list > 30 then
		table.remove(list, 1)
	end
	local vw = getW(victim)
	vw.LastDamaged = os.clock()
	hum:TakeDamage(amount)
	local killed = hum.Health <= 0
	ctx.Announcement.Event(attacker, { k = "Hit", head = info.Head, kill = killed, dmg = amount })
	local _, _, ahrp = aliveChar(attacker)
	ctx.Announcement.Event(victim, { k = "Hurt", from = if ahrp then ahrp.Position else nil, dmg = amount })
end

-- Arma visible en la mano para los demás jugadores
-- Cosmético equipado (camuflaje / uniforme). Los bots llevan uno fijo según su id, para variedad.
local Cosmetics = require(Shared.CosmeticsConfig)
local CosmeticsOn = (require(Shared.GameConfig) :: any).CosmeticsEnabled == true
local function equippedItem(p: any, kind: string): any
	if not CosmeticsOn then
		return nil
	end
	if typeof(p) == "Instance" then
		local d = ctx.PlayerData and ctx.PlayerData.Get(p)
		local id = d and d.Equipped and d.Equipped[kind]
		return if type(id) == "string" then Cosmetics.ById[id] else nil
	end
	local list = {}
	for _, it in Cosmetics.Items do
		if it.Type == kind then
			table.insert(list, it)
		end
	end
	if #list == 0 then
		return nil
	end
	local uid = math.abs(tonumber(p.UserId) or 0)
	return list[(uid % #list) + 1]
end
Combat.EquippedItem = equippedItem

local function attachWorldWeapon(p: Player, level: number)
	local char = p.Character
	if not char then
		return
	end
	local old = char:FindFirstChild("WorldWeapon")
	if old then
		old:Destroy()
	end
	local w = WeaponConfig.Get(level)
	char:SetAttribute("WeaponId", w.Id)
	char:SetAttribute("GGLevel", level)
	-- con el cuchillo en la mano, los demás ven el cuchillo (modelo del nivel final)
	local shown = if char:GetAttribute("GGKnife") then GameConfig.KnifeModel else w.Id
	local template = (weaponsFolder():FindFirstChild(shown) or weaponsFolder():FindFirstChild(w.Id)) :: Model?
	local hand = char:FindFirstChild("RightHand") :: BasePart?
	if not template or not hand then
		return
	end
	local m = WeaponRig.Mount(template, hand, "WorldWeapon")
	if not m then
		return
	end
	WeaponRig.ApplyCamo(m, equippedItem(p, "Camo"))
	m.Parent = char
end

-- Pose de "brazos al frente" para que el arma apunte hacia delante en tercera persona
local function aimPose(char: Model)
	WeaponRig.AimPose(char)
end

function Combat.Equip(p: Player, level: number)
	local w = getW(p)
	local def = WeaponConfig.Get(level)
	w.Level = level
	w.Ammo = def.Mag
	w.ReloadUntil = 0
	w.Tokens = 1
	if aliveChar(p) then
		attachWorldWeapon(p, level)
	end
	ctx.Announcement.Event(p, { k = "Equip", level = level, weapon = def.Id, ammo = w.Ammo, mag = def.Mag })
end

-- Al equipar un camuflaje o uniforme desde el menú, se aplica al momento si el jugador está vivo
function Combat.RefreshCosmetics(p: Player)
	local char = p.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not char or not hum or hum.Health <= 0 or char:GetAttribute("GGRagdoll") then
		return
	end
	pcall(WeaponRig.ApplyUniform, char, equippedItem(p, "Uniform"))
	local lv = char:GetAttribute("GGLevel")
	if type(lv) == "number" then
		attachWorldWeapon(p, lv)
	end
end

function Combat.OnSpawned(p: Player, char: Model)
	local hum = char:FindFirstChildOfClass("Humanoid") :: Humanoid
	local w = getW(p)
	w.OobSince = nil
	lastHit[p] = nil
	aimPose(char)
	pcall(WeaponRig.ApplyUniform, char, equippedItem(p, "Uniform"))
	Combat.Equip(p, ctx.Progression.Level(p))
	hum.Died:Connect(function()
		if deathHandled[hum] then
			return
		end
		deathHandled[hum] = true
		pcall(function()
			local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root and not root.Anchored then
				root:SetNetworkOwner(nil)
			end
			WeaponRig.Ragdoll(char)
			if root then
				-- pequeño empujón para que caiga hacia atrás de forma natural
				local torso = (char:FindFirstChild("UpperTorso") or root) :: BasePart
				torso:ApplyImpulse(-root.CFrame.LookVector * torso.AssemblyMass * 6)
			end
		end)
		local rec = lastHit[p]
		lastHit[p] = nil
		local killer: Player? = nil
		local info = nil
		if rec and os.clock() - rec.T < 8 and rec.Attacker.Parent then
			killer = rec.Attacker
			info = rec.Info
		end
		local log = dmgLog[p]
		dmgLog[p] = nil
		ctx.Progression.OnDeath(p, killer, info)
		if log and killer then
			for _, a in Rules.Assisters(log, killer, os.clock(), hum.MaxHealth, GameConfig.AssistWindow, GameConfig.AssistFraction) do
				ctx.Progression.OnAssist(a, p)
			end
		end
		task.delay(5, function()
			deathHandled[hum] = nil
		end)
	end)
end

local function beginShot(p: Player, w: WState, def: any, seq: any): (boolean, string?)
	if type(seq) ~= "number" or seq ~= seq or seq <= w.LastSeq or seq > w.LastSeq + 1000 then
		ctx.AntiExploit.Strike(p, "secuencia")
		return false
	end
	local now = os.clock()
	if now < w.ReloadUntil - 0.15 then
		return false
	end
	if w.ReloadUntil > 0 and now >= w.ReloadUntil - 0.15 then
		w.ReloadUntil = 0
		w.Ammo = def.Mag
	end
	if w.Ammo <= 0 then
		return false
	end
	-- cadencia: bucket de disparos (ráfagas cuentan cada bala)
	local rate = if def.Mode == "burst" then def.FireRate * (def.Burst or 1) else def.FireRate
	local cap = (def.Burst or 1) + 0.6
	w.Tokens = math.min(cap, w.Tokens + (now - w.LastTokenT) * rate * 1.12)
	w.LastTokenT = now
	if w.Tokens < 1 then
		ctx.AntiExploit.Strike(p, "cadencia", 0.5)
		return false
	end
	if def.Mode == "charge" and now - w.LastFire < (def.ChargeTime or 0) * 0.85 then
		ctx.AntiExploit.Strike(p, "carga", 0.5)
		return false
	end
	w.Tokens -= 1
	w.LastSeq = seq
	w.LastFire = now
	w.LastShotT = now
	w.Ammo -= 1
	ctx.Spawn.EndProtection(p)
	return true, p.UserId .. ":" .. seq
end

local function onFire(p: Player, packet: any)
	if type(packet) ~= "table" or not ctx.Match.IsLive() or not ctx.Progression.IsParticipant(p) then
		return
	end
	if not ctx.AntiExploit.Allow(p, "fire", 40, 20) then
		return
	end
	local char, _, hrp = aliveChar(p)
	if not char or not hrp then
		return
	end
	ctx.Funnel.Fired(p)
	local w = getW(p)
	if packet.l ~= w.Level then
		return -- disparo con un equipamiento que ya no tiene (cambio de nivel en tránsito)
	end
	local def = WeaponConfig.Get(w.Level)
	ctx.AntiExploit.NoteFire(p, def.Mode)
	if char:GetAttribute("GGKnife") and def.Mode ~= "knives" then
		return -- con el cuchillo sacado no se dispara
	end
	local origin = packet.o
	if not ctx.AntiExploit.IsVector(origin) then
		ctx.AntiExploit.Strike(p, "origen")
		return
	end
	local head = char:FindFirstChild("Head") :: BasePart?
	local ref = if head then head.Position else hrp.Position
	if (origin - ref).Magnitude > 7 then
		ctx.AntiExploit.Strike(p, "origen lejano")
		return
	end
	local dirs = packet.d
	local count = if def.Mode == "pellet" then def.Pellets or 1 else 1
	if type(dirs) ~= "table" or #dirs ~= count then
		ctx.AntiExploit.Strike(p, "direcciones")
		return
	end
	for _, d in dirs do
		if not ctx.AntiExploit.IsUnit(d) then
			ctx.AntiExploit.Strike(p, "direccion")
			return
		end
	end
	local ok, shotId = beginShot(p, w, def, packet.s)
	if not ok then
		return
	end
	-- efectos para los demás (no fiable)
	local ends = {}
	for i, d in dirs do
		ends[i] = origin + d * math.min(def.Range, 600)
	end

	if def.Mode == "projectile" then
		local d = dirs[1]
		table.insert(projectiles, { Owner = p, Pos = origin + d * 2, Vel = d * (def.ProjectileSpeed or 120), Level = w.Level, ShotId = shotId :: string, T0 = os.clock(), Dist = 0 })
		Remotes.Unreliable("Fx"):FireAllClients({ t = "proj", u = p.UserId, w = def.Id, o = origin, v = d * (def.ProjectileSpeed or 120), g = def.ProjectileGravity or 0 })
		return
	end

	if def.Mode == "final" or def.Mode == "knives" then
		-- guantelete / cuchillos dobles: el rival más cercano dentro del cono y del alcance
		local knives = def.Mode == "knives"
		local d = dirs[1]
		local best, bestD, bestHum = nil, math.huge, nil
		for op in ctx.Progression.Participants() do
			if op ~= p then
				local _, ohum, ohrp = aliveChar(op)
				if ohum and ohrp then
					local to = ohrp.Position - origin
					local dist = to.Magnitude
					if dist <= def.Range + 2 and d:Dot(to.Unit) > (if knives then 0.5 else 0.6) and dist < bestD and not blocked(origin, ohrp.Position) then
						best, bestD, bestHum = op, dist, ohum
					end
				end
			end
		end
		Remotes.Unreliable("Fx"):FireAllClients({ t = if knives then "knife" else "pulse", u = p.UserId, o = origin, d = d, hit = best ~= nil })
		if best and bestHum then
			Combat.Damage(p, best, bestHum, def.Damage, { Head = false, Melee = false, Knife = knives, ShotId = shotId, Level = w.Level })
		end
		return
	end

	local hits = packet.h
	local damaged: { [Humanoid]: number } = {}
	local headOf: { [Humanoid]: boolean } = {}
	local victimOf: { [Humanoid]: Player } = {}
	if type(hits) == "table" and #hits <= count * 4 then
		local perRay: { [number]: number } = {}
		for _, h in hits do
			if type(h) ~= "table" then
				continue
			end
			local i, part, x = h.i, h.p, h.x
			if type(i) ~= "number" or not dirs[i] or not ctx.AntiExploit.IsVector(x) then
				continue
			end
			perRay[i] = (perRay[i] or 0) + 1
			if perRay[i] > (if def.Pierce then 4 else 1) then
				continue
			end
			local victim, hum = targetOf(part)
			if not victim or not hum or victim == p then
				continue
			end
			local to = x - origin
			local dist = to.Magnitude
			if dist > def.Range + 6 then
				continue
			end
			local tol = math.deg(math.atan(6 / math.max(dist, 1))) + 3 + def.Spread
			local ang = math.deg(math.acos(math.clamp(dirs[i]:Dot(to.Unit), -1, 1)))
			if ang > tol then
				ctx.AntiExploit.Strike(p, "angulo", 0.5)
				continue
			end
			local vroot = (hum.Parent :: Model):FindFirstChild("HumanoidRootPart") :: BasePart?
			-- tolerancia de latencia: el objetivo pudo moverse mientras viajaba el disparo
			-- los bots usan esta misma ruta con un objeto que no es Player: sin latencia para ellos
			local okPing, ping = pcall(function()
				return (p :: Player):GetNetworkPing()
			end)
			local lag = if okPing and type(ping) == "number" then math.clamp(ping, 0, 0.35) else 0
			local slack = 9 + (if vroot then vroot.AssemblyLinearVelocity.Magnitude * lag * 1.5 else 0)
			if not vroot or (vroot.Position - x).Magnitude > slack then
				ctx.AntiExploit.Strike(p, "posicion objetivo", 0.5)
				continue
			end
			if blocked(origin, x) then
				continue
			end
			local isHead = (part :: BasePart).Name == "Head"
			local dmg = def.Damage * (if isHead then def.HeadMult else 1)
			if def.Mode == "pellet" and dist > def.Range * 0.5 then
				dmg *= 0.6
			end
			damaged[hum] = (damaged[hum] or 0) + dmg
			ctx.AntiExploit.NoteHit(p, isHead, dist)
			headOf[hum] = headOf[hum] or isHead
			victimOf[hum] = victim
			ends[i] = x
		end
	end
	Remotes.Unreliable("Fx"):FireAllClients({ t = "shot", u = p.UserId, w = def.Id, o = origin, e = ends })
	for hum, dmg in damaged do
		Combat.Damage(p, victimOf[hum], hum, dmg, { Head = headOf[hum], Melee = false, ShotId = shotId, Level = w.Level })
	end
end

local function explode(pr: Proj, at: Vector3)
	local def = WeaponConfig.Get(pr.Level)
	local radius = def.SplashRadius or 6
	Remotes.Unreliable("Fx"):FireAllClients({ t = "boom", w = def.Id, x = at, r = radius })
	if not pr.Owner.Parent or not ctx.Match.IsLive() then
		return
	end
	for op in ctx.Progression.Participants() do
		if op ~= pr.Owner then
			local _, ohum, ohrp = aliveChar(op)
			if ohum and ohrp then
				local d = (ohrp.Position - at).Magnitude
				if d <= radius and not blocked(at + Vector3.new(0, 0.5, 0), ohrp.Position) then
					local dmg = def.Damage * (1 - 0.55 * (d / radius))
					Combat.Damage(pr.Owner, op, ohum, dmg, { Head = false, Melee = false, ShotId = pr.ShotId, Level = pr.Level })
				end
			end
		end
	end
end

local function stepProjectiles(dt: number)
	if #projectiles == 0 then
		return
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local i = 1
	while i <= #projectiles do
		local pr = projectiles[i]
		local def = WeaponConfig.Get(pr.Level)
		local ownerChar = pr.Owner.Character
		local fx = workspace:FindFirstChild("EffectsContainer")
		params.FilterDescendantsInstances = { ownerChar or workspace.Terrain, fx or workspace.Terrain }
		pr.Vel -= Vector3.new(0, (def.ProjectileGravity or 0) * dt, 0)
		local step = pr.Vel * dt
		local r = workspace:Raycast(pr.Pos, step, params)
		pr.Dist += step.Magnitude
		if r then
			explode(pr, r.Position + r.Normal * 0.3)
			table.remove(projectiles, i)
		elseif pr.Dist > def.Range or os.clock() - pr.T0 > 5 then
			explode(pr, pr.Pos)
			table.remove(projectiles, i)
		else
			pr.Pos += step
			i += 1
		end
	end
end

local function onAction(p: Player, kind: any, arg: any)
	if not ctx.AntiExploit.Allow(p, "action", 8, 6) then
		return
	end
	if not ctx.Match.IsLive() or not ctx.Progression.IsParticipant(p) then
		return
	end
	local char, _, hrp = aliveChar(p)
	if not char or not hrp then
		return
	end
	local w = getW(p)
	local def = WeaponConfig.Get(w.Level)
	local now = os.clock()
	if kind == "Reload" then
		if w.Ammo < def.Mag and now >= w.ReloadUntil and def.Reload > 0 then
			w.ReloadUntil = now + def.Reload
			ctx.Announcement.Event(p, { k = "Reload", time = def.Reload })
			Remotes.Unreliable("Fx"):FireAllClients({ t = "reload", u = p.UserId })
		end
	elseif kind == "Knife" then
		-- sacar / guardar el cuchillo: solo cambia el modelo visible y bloquea los disparos
		local want = arg == true
		if (char:GetAttribute("GGKnife") == true) ~= want then
			char:SetAttribute("GGKnife", want)
			attachWorldWeapon(p, w.Level)
		end
	elseif kind == "Melee" then
		if now - w.LastMelee < GameConfig.MeleeCooldown then
			return
		end
		if not ctx.AntiExploit.IsUnit(arg) then
			ctx.AntiExploit.Strike(p, "contacto")
			return
		end
		w.LastMelee = now
		ctx.Spawn.EndProtection(p)
		local look = Vector3.new(arg.X, 0, arg.Z)
		look = if look.Magnitude > 0.01 then look.Unit else hrp.CFrame.LookVector
		local best, bestD, bestHum = nil, math.huge, nil
		for op in ctx.Progression.Participants() do
			if op ~= p then
				local _, ohum, ohrp = aliveChar(op)
				if ohum and ohrp then
					local to = ohrp.Position - hrp.Position
					local flat = Vector3.new(to.X, 0, to.Z)
					local dist = to.Magnitude
					if dist <= GameConfig.MeleeRange and math.abs(to.Y) < 5 and (flat.Magnitude < 1 or look:Dot(flat.Unit) >= GameConfig.MeleeConeDot) and dist < bestD and not blocked(hrp.Position, ohrp.Position) then
						best, bestD, bestHum = op, dist, ohum
					end
				end
			end
		end
		Remotes.Unreliable("Fx"):FireAllClients({ t = "melee", u = p.UserId, hit = best ~= nil })
		if best and bestHum then
			Combat.Damage(p, best, bestHum, GameConfig.MeleeDamage, { Head = false, Melee = true, ShotId = nil, Level = w.Level })
		end
	end
end

local function regenAndBounds(dt: number)
	local now = os.clock()
	for p in ctx.Progression.Participants() do
		local char, hum, hrp = aliveChar(p)
		if char and hum and hrp then
			local w = getW(p)
			if hum.Health < hum.MaxHealth and now - w.LastDamaged > GameConfig.HealthRegenDelay then
				hum.Health = math.min(hum.MaxHealth, hum.Health + GameConfig.HealthRegenPerSecond * dt)
			end
			if w.ReloadUntil > 0 and now >= w.ReloadUntil then
				w.ReloadUntil = 0
				w.Ammo = WeaponConfig.Get(w.Level).Mag
				ctx.Announcement.Event(p, { k = "Ammo", ammo = w.Ammo })
			end
			if not ctx.Map.InBounds(hrp.Position) then
				if hrp.Position.Y < ctx.Map.KillY() then
					lastHit[p] = nil
					hum.Health = 0
				elseif not w.OobSince then
					w.OobSince = now
					ctx.Announcement.Event(p, { k = "OOB", time = GameConfig.OutOfBoundsGrace, text = UIConfig.Messages.OutOfBounds })
				elseif now - w.OobSince > GameConfig.OutOfBoundsGrace then
					lastHit[p] = nil
					hum.Health = 0
				end
			elseif w.OobSince then
				w.OobSince = nil
				ctx.Announcement.Event(p, { k = "OOB", clear = true })
			end
		end
	end
end

-- Radar: quien dispara aparece un instante; además barrido global periódico
local lastSweep = 0
local goldPing: { [Player]: number } = {} -- cuchillo (último nivel): aparece en el radar cada GoldenPingInterval s
local function radarTick()
	if not GameConfig.RadarEnabled or not ctx.Match.IsLive() then
		return
	end
	local now = os.clock()
	local sweep = false
	if now - lastSweep >= GameConfig.RadarSweepInterval then
		lastSweep = now
		sweep = true
	end
	local blips = {}
	for p in ctx.Progression.Participants() do
		local _, _, hrp = aliveChar(p)
		if hrp then
			local w = getW(p)
			local gold = false
			if ctx.Progression.Level(p) >= WeaponConfig.Count() and now - (goldPing[p] or 0) >= GameConfig.GoldenPingInterval then
				goldPing[p] = now
				gold = true
			end
			if gold or sweep or now - w.LastShotT < GameConfig.ShotRevealTime then
				table.insert(blips, { u = p.UserId, x = math.floor(hrp.Position.X), z = math.floor(hrp.Position.Z) })
			end
		end
	end
	if #blips > 0 or sweep then
		Remotes.Unreliable("Fx"):FireAllClients({ t = "radar", b = blips, sweep = sweep })
	end
end

-- Disparo de un bot: pasa por la MISMA validación que el de un jugador (cadencia, munición, alcance...)
function Combat.ServerFire(p: any, origin: Vector3, dirs: { Vector3 }, hits: { any })
	local w = getW(p)
	local ok, err = pcall(onFire, p, { l = w.Level, o = origin, d = dirs, s = w.LastSeq + 1, h = hits })
	if not ok then
		warn("[GunGame] Disparo de bot:", err)
	end
end

function Combat.ServerAction(p: any, kind: string, arg: any)
	local ok, err = pcall(onAction, p, kind, arg)
	if not ok then
		warn("[GunGame] Acción de bot:", err)
	end
end

function Combat.IsReloading(p: any): boolean
	local w = getW(p)
	return w.ReloadUntil > 0 and os.clock() < w.ReloadUntil
end

function Combat.Reset()
	goldPing = {}
	wstate = {}
	lastHit = {}
	dmgLog = {}
	projectiles = {}
	lastSweep = os.clock()
end

function Combat.Ammo(p: Player): (number, number)
	local w = getW(p)
	return w.Ammo, WeaponConfig.Get(w.Level).Mag
end

function Combat.Init(c: any)
	ctx = c
end

function Combat.Start()
	Remotes.Event("Fire").OnServerEvent:Connect(function(p, packet)
		local ok, err = pcall(onFire, p, packet)
		if not ok then
			warn("[GunGame] Fire:", err)
		end
	end)
	Remotes.Event("Action").OnServerEvent:Connect(function(p, kind, arg)
		local ok, err = pcall(onAction, p, kind, arg)
		if not ok then
			warn("[GunGame] Action:", err)
		end
	end)
	-- inclinación de la mirada de cada jugador (para que sus brazos y su arma apunten arriba/abajo)
	local lastLook: { [Player]: number } = {}
	Remotes.Unreliable("Look").OnServerEvent:Connect(function(p, pitch)
		if type(pitch) ~= "number" or pitch ~= pitch then
			return
		end
		local now = os.clock()
		if now - (lastLook[p] or 0) < 0.08 then
			return
		end
		lastLook[p] = now
		local char = p.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if char and hum and hum.Health > 0 then
			WeaponRig.SetPitch(char, pitch)
		end
	end)
	Players.PlayerRemoving:Connect(function(p)
		lastLook[p] = nil
	end)
	-- poses de brazos en tercera persona: recargar y correr (10 veces por segundo)
	task.spawn(function()
		while true do
			task.wait(0.1)
			for p in wstate do
				local char = (p :: any).Character :: Model?
				local hum = char and char:FindFirstChildOfClass("Humanoid")
				local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
				if char and hum and root and hum.Health > 0 and not char:GetAttribute("GGRagdoll") then
					local v = root.AssemblyLinearVelocity
					local flat = Vector3.new(v.X, 0, v.Z).Magnitude
					local mode = if Combat.IsReloading(p)
						then "Reload"
						elseif flat > GameConfig.WalkSpeed * 1.15 and hum.FloorMaterial ~= Enum.Material.Air then "Sprint"
						else "Aim"
					if mode == "Reload" or mode ~= WeaponRig.Mode(char) then
						WeaponRig.Pose(char, nil, mode)
					end
				end
			end
		end
	end)
	RunService.Heartbeat:Connect(stepProjectiles)
	task.spawn(function()
		local acc = 0
		while true do
			local dt = task.wait(0.25)
			regenAndBounds(dt)
			acc += dt
			if acc >= 0.5 then
				acc = 0
				radarTick()
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(p)
		wstate[p] = nil
		lastHit[p] = nil
	end)
end

return Combat
