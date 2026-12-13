--!strict
-- ProgressionManager: estado de cada participante durante la partida (nivel, bajas, puntuación,
-- rachas, medallas) y las reglas de Gun Game. Solo el servidor modifica niveles.
--  * una baja válida = +1 nivel (varias bajas del MISMO disparo solo dan un nivel)
--  * baja por contacto: el atacante no avanza, la víctima retrocede (mínimo nivel 1)
--  * suicidio / caída: sin progreso para nadie
--  * baja con el último equipamiento = victoria

local Players = game:GetService("Players")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("GunGame"):WaitForChild("Shared")
local GameConfig = require(Shared.GameConfig)
local WeaponConfig = require(Shared.WeaponConfig)
local UIConfig = require(Shared.UIConfig)
local Rules = require(Shared.Rules)

local Progression = {}
local ctx: any

export type PState = {
	UserId: number,
	Name: string,
	Level: number,
	MaxLevel: number,
	Kills: number,
	Deaths: number,
	Score: number,
	Streak: number,
	BestStreak: number,
	LevelAt: number,
	Connected: boolean,
	MeleeKills: number,
	Headshots: number,
	Demoted: number,
	Assists: number,
	LeaderKills: number,
	KillTimes: { number },
	LastLevelShot: string?,
	Medals: { [string]: number },
	LeftAt: number?,
	Emblem: string,
	Title: string,
	Frame: string,
}

local states: { [number]: PState } = {} -- por UserId (permite reconexión)
local active: { [Player]: PState } = {} -- participantes conectados
local demoteLock: { [string]: number } = {}
local lastKiller: { [Player]: Player } = {} -- mejora: venganza (quién te eliminó la última vez)
-- que nadie se rinda (prompt 10)
local killsOn: { [Player]: { [Player]: number } } = {} -- [víctima][asesino] = veces que te eliminó
local pairKills: { [string]: { number } } = {} -- momentos de bajas entre cada pareja (granjeo)
local spawnAt: { [Player]: number } = {}
local quickRespawn: { [Player]: number } = {}
local startClock = 0

local MSG = UIConfig.Messages

local function elapsed(): number
	return os.clock() - startClock
end

local function medal(st: PState, id: string)
	st.Medals[id] = (st.Medals[id] or 0) + 1
end

function Progression.Begin(players: { Player })
	states, active, demoteLock, lastKiller = {}, {}, {}, {}
	killsOn, pairKills, spawnAt, quickRespawn = {}, {}, {}, {}
	startClock = os.clock()
	for _, p in players do
		local prof = ctx.PlayerData.Get(p)
		local eq = prof and prof.Equipped or {}
		local st: PState = {
			UserId = p.UserId,
			Name = p.DisplayName,
			Level = 1,
			MaxLevel = 1,
			Kills = 0,
			Deaths = 0,
			Score = 0,
			Streak = 0,
			BestStreak = 0,
			LevelAt = 0,
			Connected = true,
			MeleeKills = 0,
			Headshots = 0,
			Demoted = 0,
			Assists = 0,
			LeaderKills = 0,
			KillTimes = {},
			Medals = {},
			Emblem = eq.Emblem or "EmbMira",
			Title = eq.Title or "TitNovato",
			Frame = eq.Frame or "FrmSimple",
		}
		states[p.UserId] = st
		active[p] = st
	end
end

-- SpawnManager avisa al aparecer (regla de baja al aparecer)
function Progression.NoteSpawn(p: Player)
	spawnAt[p] = os.clock()
end

-- segundos que se recorta la siguiente reaparición (premio por eliminar al némesis); se consume
function Progression.TakeQuickRespawn(p: Player): number
	local cut = quickRespawn[p] or 0
	quickRespawn[p] = nil
	return cut
end

function Progression.Clear()
	states, active = {}, {}
end

function Progression.Participants(): { [Player]: PState }
	return active
end

function Progression.Count(): number
	local n = 0
	for _ in active do
		n += 1
	end
	return n
end

function Progression.IsParticipant(p: Player): boolean
	return active[p] ~= nil
end

function Progression.State(p: Player): PState?
	return active[p]
end

function Progression.Level(p: Player): number
	local st = active[p]
	return st and st.Level or 1
end

function Progression.AllStates(): { [number]: PState }
	return states
end

function Progression.Elapsed(): number
	return elapsed()
end

-- Filas para la clasificación
function Progression.Rows(): { any }
	local rows = {}
	for _, st in states do
		table.insert(rows, {
			UserId = st.UserId,
			Name = st.Name,
			Level = st.Level,
			Kills = st.Kills,
			Deaths = st.Deaths,
			Score = st.Score,
			LevelAt = st.LevelAt,
			Connected = st.Connected,
			Streak = st.Streak,
			Emblem = st.Emblem,
			Title = st.Title,
			Frame = st.Frame,
		})
	end
	return rows
end

local function setLevel(p: Player, st: PState, lvl: number)
	st.Level = lvl
	st.MaxLevel = math.max(st.MaxLevel, lvl)
	st.LevelAt = elapsed()
	ctx.Funnel.Level(p, lvl)
	ctx.Combat.Equip(p, lvl)
	ctx.Scoreboard.MarkDirty()
end

local function demote(attacker: Player, victim: Player, vst: PState)
	if not GameConfig.DemoteEnabled then
		return
	end
	local key = attacker.UserId .. ":" .. victim.UserId
	local now = os.clock()
	if demoteLock[key] and now - demoteLock[key] < GameConfig.DemotePairCooldown then
		ctx.Announcement.Event(victim, { k = "Toast", text = "Protección anti-abuso: no retrocedes esta vez" })
		return
	end
	demoteLock[key] = now
	if vst.Level > 1 then
		vst.Level -= 1
		vst.LevelAt = elapsed()
		vst.Demoted += 1
		ctx.Announcement.Event(victim, { k = "Demoted", by = attacker.DisplayName, level = vst.Level, text = string.format(MSG.Demoted, attacker.DisplayName) })
		ctx.Scoreboard.MarkDirty()
	else
		ctx.Announcement.Event(victim, { k = "Toast", text = "Ya estás en el nivel inicial" })
	end
end

export type KillInfo = { Melee: boolean, Head: boolean, ShotId: string?, Level: number }

-- Llamado por CombatManager cuando un participante muere (una sola vez por vida)
function Progression.OnDeath(victim: Player, killer: Player?, info: KillInfo?)
	if not ctx.Match.IsLive() then
		return
	end
	local vst = active[victim]
	if not vst then
		return
	end
	vst.Deaths += 1
	vst.Streak = 0
	ctx.Scoreboard.MarkDirty()

	local kst = killer and active[killer]
	if not killer or killer == victim or not kst or not info then
		ctx.Announcement.All({ k = "Feed", victim = victim.DisplayName, killer = nil, weapon = nil, suicide = true })
		ctx.Announcement.Event(victim, { k = "Died", by = nil, text = MSG.Suicide })
		if GameConfig.SuicideDemotes and vst.Level > 1 then
			vst.Level -= 1
		end
		ctx.Spawn.Respawn(victim)
		return
	end
	local k = killer :: Player

	local weapon = WeaponConfig.Get(info.Level)
	-- informe de muerte: con qué arma y a qué distancia te eliminaron
	local kr = k.Character and k.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local vr = victim.Character and victim.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local dist = if kr and vr then math.floor((kr.Position - vr.Position).Magnitude * 0.28 + 0.5) else nil
	-- vida que le quedó al rival (el resumen de muerte enseña si estuviste cerca)
	local khum = k.Character and k.Character:FindFirstChildOfClass("Humanoid")
	local khp = if khum and khum.Health > 0 then math.ceil(khum.Health) else nil
	ctx.Announcement.Event(victim, { k = "Died", by = k.DisplayName, byId = k.UserId, level = vst.Level, text = string.format(MSG.KilledBy, k.DisplayName), weapon = if info.Melee then "CUCHILLO" else weapon.Name, dist = dist, head = info.Head, hp = khp, mark = true })
	local revenge = lastKiller[k] == victim
	lastKiller[victim] = k
	if revenge then
		lastKiller[k] = nil
	end
	ctx.Announcement.All({ k = "Feed", killer = k.DisplayName, victim = victim.DisplayName, weapon = if info.Melee then "CUCHILLO" else weapon.Name, head = info.Head, melee = info.Melee, color = weapon.Color })

	-- granjeo: más de FarmMax bajas entre los mismos dos en FarmWindow s → esta no cuenta para nada
	local tNow = os.clock()
	local key = if k.UserId < victim.UserId then k.UserId .. ":" .. victim.UserId else victim.UserId .. ":" .. k.UserId
	local kept = {}
	for _, t in pairKills[key] or {} do
		if tNow - t <= GameConfig.FarmWindow then
			table.insert(kept, t)
		end
	end
	table.insert(kept, tNow)
	pairKills[key] = kept
	if Rules.IsFarming(kept, tNow, GameConfig.FarmWindow, GameConfig.FarmMax) then
		ctx.Announcement.Event(k, { k = "Toast", text = "Bajas repetidas contra " .. victim.DisplayName .. ": ya no cuentan", bad = true })
		ctx.Spawn.Respawn(victim)
		return
	end
	-- némesis: quien te eliminó NemesisKills veces
	local byKiller = killsOn[victim] or {}
	killsOn[victim] = byKiller
	byKiller[k] = (byKiller[k] or 0) + 1
	if byKiller[k] == GameConfig.NemesisKills then
		ctx.Announcement.Event(victim, { k = "Toast", text = k.DisplayName .. " es tu NÉMESIS · elimínalo para un premio" })
	end
	-- líder antes de esta baja
	local levels = {}
	for pp, s in active do
		levels[pp] = s.Level
	end
	local leaderKill = Rules.IsLeader(levels, victim)

	local first = ctx.Announcement.TryFirstBlood()
	if first then
		kst.Score += GameConfig.Score.FirstBlood
		medal(kst, "FirstBlood")
		ctx.Announcement.Announce("VoFirstBlood", MSG.FirstBlood .. " · " .. k.DisplayName, "firstblood")
	end

	if info.Melee then
		kst.Score += GameConfig.Score.Melee
		kst.MeleeKills += 1
		medal(kst, "Humiliation")
		ctx.Announcement.Event(k, { k = "Kill", victim = victim.DisplayName, melee = true, text = string.format(MSG.Humiliation, victim.DisplayName), score = GameConfig.Score.Melee })
		ctx.Announcement.Announce("VoHumiliation", "HUMILLACIÓN", nil, k)
		ctx.Announcement.Announce("VoHumiliation", "HUMILLACIÓN", nil, victim)
		demote(k, victim, vst)
		ctx.Spawn.Respawn(victim)
		return
	end

	-- baja normal
	kst.Kills += 1
	ctx.Funnel.Kill(k)
	kst.Streak += 1
	kst.BestStreak = math.max(kst.BestStreak, kst.Streak)
	local gained = GameConfig.Score.Kill
	if info.Head then
		kst.Headshots += 1
		gained += GameConfig.Score.Headshot
	end
	local now = os.clock()
	local recent = {}
	for _, t in kst.KillTimes do
		if now - t <= GameConfig.MultiKillWindow then
			table.insert(recent, t)
		end
	end
	table.insert(recent, now)
	kst.KillTimes = recent
	local multi = #recent
	if multi >= 2 then
		gained += GameConfig.Score.MultiKill
		if multi == 2 then
			medal(kst, "DoubleKill")
			ctx.Announcement.Announce("VoDouble", MSG.DoubleKill, nil, k)
		else
			medal(kst, "MultiKill")
			ctx.Announcement.Announce("VoMulti", string.format(MSG.MultiKill, multi), nil, k)
		end
	end
	for _, s in GameConfig.StreakAnnounce do
		if kst.Streak == s then
			medal(kst, "Streak" .. s)
			ctx.Announcement.Announce("VoStreak", string.format(MSG.Streak, s), nil, k)
		end
	end
	if revenge then
		gained += GameConfig.Score.Revenge
		medal(kst, "Revenge")
	end
	if leaderKill then
		kst.LeaderKills += 1
		gained += GameConfig.Score.LeaderKill
		medal(kst, "LeaderKill")
		ctx.Announcement.Event(k, { k = "Toast", text = "¡LÍDER ELIMINADO! · +50 % de XP" })
	end
	local mine = killsOn[k]
	if mine and (mine[victim] or 0) >= GameConfig.NemesisKills then
		mine[victim] = 0
		gained += GameConfig.Score.Nemesis
		medal(kst, "Nemesis")
		quickRespawn[k] = GameConfig.NemesisRespawnCut
		local khum = k.Character and k.Character:FindFirstChildOfClass("Humanoid")
		if khum and khum.Health > 0 then
			khum.MaxHealth += GameConfig.NemesisHealth
			khum.Health += GameConfig.NemesisHealth
			task.delay(GameConfig.NemesisHealthTime, function()
				if khum.Parent and khum.Health > 0 then
					khum.MaxHealth = math.max(GameConfig.MaxHealth, khum.MaxHealth - GameConfig.NemesisHealth)
					khum.Health = math.min(khum.Health, khum.MaxHealth)
				end
			end)
		end
		ctx.Announcement.Event(k, { k = "Toast", text = "NÉMESIS ELIMINADO · +" .. GameConfig.NemesisHealth .. " de vida y reapareces antes" })
	end
	kst.Score += gained

	-- cuchillos dobles (último nivel): además de contar como baja, la víctima retrocede un nivel
	if info.Knife then
		kst.MeleeKills += 1
		medal(kst, "Humiliation")
		demote(k, victim, vst)
	end

	-- progreso: un solo nivel por disparo
	local advance = true
	if info.ShotId and kst.LastLevelShot == info.ShotId then
		advance = false
	end
	if advance and Rules.IsSpawnKill(spawnAt[victim], now, GameConfig.SpawnKillWindow) then
		advance = false
		ctx.Announcement.Event(k, { k = "Toast", text = "Acababa de aparecer: la baja no sube arma", bad = true })
	end
	ctx.Announcement.Event(k, { k = "Kill", victim = victim.DisplayName, head = info.Head, multi = multi, revenge = revenge, text = string.format(MSG.Kill, victim.DisplayName), score = gained })
	ctx.Spawn.Respawn(victim)
	if not advance then
		ctx.Scoreboard.MarkDirty()
		return
	end
	kst.LastLevelShot = info.ShotId
	local total = WeaponConfig.Count()
	if kst.Level >= total then
		-- baja con el desafío final: VICTORIA
		kst.Level = total
		kst.MaxLevel = total
		ctx.Scoreboard.MarkDirty()
		ctx.Match.Victory(k)
		return
	end
	setLevel(k, kst, kst.Level + 1)
	local nw = WeaponConfig.Get(kst.Level)
	ctx.Announcement.Event(k, { k = "LevelUp", level = kst.Level, total = total, weapon = nw.Id, name = nw.Name, final = kst.Level == total })
	if kst.Level == math.floor(total / 2) + 1 then
		ctx.Announcement.Announce("VoHalfway", "MITAD DEL CAMINO", nil, k)
	end
	if kst.Level == total - GameConfig.NearWinOffset then
		ctx.Announcement.Announce("VoFinalLevel", MSG.FinalLevel, nil, k)
		for p in active do
			if p ~= k then
				ctx.Announcement.Event(p, { k = "NearWin", name = k.DisplayName, text = string.format(MSG.NearWin, k.DisplayName) })
				ctx.Announcement.Announce("VoNearWin", string.format(MSG.NearWin, k.DisplayName), nil, p)
			end
		end
		ctx.Match.SetNearWin(true)
	end
end

-- asistencia: puntos siempre; cada GameConfig.AssistsPerLevel sube un arma, pero nunca al último
-- nivel por esta vía (la victoria y el desafío final se ganan con una baja)
function Progression.OnAssist(p: Player, victim: Player)
	if not ctx.Match.IsLive() then
		return
	end
	local st = active[p]
	if not st or p == victim then
		return
	end
	st.Assists += 1
	st.Score += GameConfig.Score.Assist
	ctx.Announcement.Event(p, { k = "Toast", text = string.format("ASISTENCIA · %s  +%d", victim.DisplayName, GameConfig.Score.Assist) })
	local total = WeaponConfig.Count()
	if st.Assists % GameConfig.AssistsPerLevel == 0 and st.Level < total - 1 then
		setLevel(p, st, st.Level + 1)
		local nw = WeaponConfig.Get(st.Level)
		ctx.Announcement.Event(p, { k = "LevelUp", level = st.Level, total = total, weapon = nw.Id, name = nw.Name, final = false })
	end
	ctx.Scoreboard.MarkDirty()
end

function Progression.Disconnect(p: Player)
	local st = active[p]
	if st then
		st.Connected = false
		st.LeftAt = os.clock()
		active[p] = nil
		ctx.Scoreboard.MarkDirty()
	end
end

-- Reconexión al mismo servidor durante la partida: recupera el progreso guardado en memoria
function Progression.TryReconnect(p: Player): boolean
	local st = states[p.UserId]
	if not st or st.Connected or not st.LeftAt or os.clock() - st.LeftAt > GameConfig.ReconnectGrace then
		return false
	end
	st.Connected = true
	st.LeftAt = nil
	st.Name = p.DisplayName
	active[p] = st
	ctx.Scoreboard.MarkDirty()
	return true
end

function Progression.Init(c: any)
	ctx = c
	Players.PlayerRemoving:Connect(function(p)
		Progression.Disconnect(p)
	end)
end

return Progression
