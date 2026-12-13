--!strict
-- PlayerDataManager: perfil persistente (DataStoreService) con bloqueo de sesión, reintentos,
-- migración por versión, guardado solo si hay cambios y protección ante fallos (nunca sobrescribe
-- un perfil existente con datos vacíos: si la carga falla, el perfil queda en modo "sin guardar").
-- Ubicación: ServerScriptService.GunGameServer.PlayerDataManager

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local AnalyticsService = game:GetService("AnalyticsService")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("GunGame"):WaitForChild("Shared")

local GameConfig = require(Shared.GameConfig)
local Schema = require(Shared.SettingsSchema)
local Cosmetics = require(Shared.CosmeticsConfig)
local Rules = require(Shared.Rules)
local Remotes = require(Shared.Remotes)

local PlayerData = {}
local ctx: any

type Session = { Data: any, Loaded: boolean, Dirty: boolean, Saving: boolean, Error: string? }
local sessions: { [Player]: Session } = {}

local okStore, store = pcall(function()
	return DataStoreService:GetDataStore(GameConfig.DataStoreName)
end)

local function newProfile(): any
	return {
		Version = GameConfig.DataVersion,
		Created = os.time(),
		XP = 0,
		Prestige = 0,
		Login = { Day = 0, Count = 0, Best = 0 },
		Pass = { Season = "", XP = 0, Free = {}, Premium = {} },
		Referral = { By = 0, Claimed = false, Invited = {} },
		Onboard = 0, -- último paso registrado del embudo de primera vez (FunnelService)
		Credits = 0,
		Stats = { Matches = 0, Completed = 0, Wins = 0, Kills = 0, Deaths = 0, BestPlace = 0, WinStreak = 0, BestWinStreak = 0, PlayTime = 0, MeleeKills = 0, Headshots = 0, HighestLevel = 0, Maps = {} },
		History = {},
		Challenges = { DayKey = 0, Daily = {}, WeekKey = 0, Weekly = {}, WeekMaps = {}, Perm = {}, Done = {} },
		Medals = {},
		Owned = {},
		Equipped = table.clone(Cosmetics.Defaults),
		Settings = Schema.Defaults(),
		Receipts = {},
	}
end

-- Migraciones futuras: if data.Version < 2 then ... data.Version = 2 end
local function migrate(data: any): any
	local base = newProfile()
	for k, v in base do
		if data[k] == nil then
			data[k] = v
		end
	end
	for k, v in base.Stats do
		if data.Stats[k] == nil then
			data.Stats[k] = v
		end
	end
	for k, v in base.Challenges do
		if data.Challenges[k] == nil then
			data.Challenges[k] = v
		end
	end
	for k, v in base.Equipped do
		if type(data.Equipped[k]) ~= "string" then
			data.Equipped[k] = v
		end
	end
	data.Settings = Schema.Sanitize(data.Settings)
	data.Version = GameConfig.DataVersion
	return data
end

local function keyOf(p: Player): string
	return "u_" .. tostring(p.UserId)
end

local function retry<T>(fn: () -> T, tries: number): (boolean, any)
	local lastErr: any
	for i = 1, tries do
		local ok, res = pcall(fn)
		if ok then
			return true, res
		end
		lastErr = res
		task.wait(1.5 * i)
	end
	return false, lastErr
end

local function load(p: Player)
	local s: Session = { Data = newProfile(), Loaded = false, Dirty = false, Saving = false }
	sessions[p] = s
	if not okStore then
		s.Error = "DataStore no disponible"
		return
	end
	local attempts = 0
	while p.Parent and attempts < 4 do
		attempts += 1
		local locked = false
		local force = attempts >= 4
		local ok, res = retry(function()
			return (store :: DataStore):UpdateAsync(keyOf(p), function(old: any)
				if old and old._lock and old._lock.job ~= game.JobId and os.time() - (old._lock.t or 0) < GameConfig.SessionLockTimeout and not force then
					locked = true
					return nil
				end
				local d = if type(old) == "table" then migrate(old) else newProfile()
				d._lock = { job = game.JobId, t = os.time() }
				return d
			end)
		end, 3)
		if not ok then
			s.Error = "No se pudieron cargar tus datos"
			warn("[GunGame] Error de carga para", p.UserId, res)
			return
		end
		if not locked and type(res) == "table" then
			s.Data = res
			s.Loaded = true
			s.Error = nil
			return
		end
		task.wait(4) -- otra sesión aún tiene el perfil: esperar a que lo libere
	end
end

local function save(p: Player, release: boolean): boolean
	local s = sessions[p]
	if not s or not s.Loaded or not okStore then
		return false
	end
	if not s.Dirty and not release then
		return true
	end
	if s.Saving then
		local t0 = os.clock()
		while s.Saving and os.clock() - t0 < 15 do
			task.wait(0.2)
		end
	end
	s.Saving = true
	local snapshot = table.clone(s.Data)
	local lost = false
	local ok, err = retry(function()
		return (store :: DataStore):UpdateAsync(keyOf(p), function(old: any)
			if old and old._lock and old._lock.job ~= game.JobId then
				lost = true
				return nil
			end
			snapshot._lock = if release then nil else { job = game.JobId, t = os.time() }
			return snapshot
		end)
	end, 3)
	s.Saving = false
	if ok and not lost then
		s.Dirty = false
		return true
	end
	warn("[GunGame] Guardado fallido para", p.UserId, if lost then "bloqueo perdido" else err)
	return false
end

function PlayerData.Get(p: Player): any
	local s = sessions[p]
	return s and s.Data
end

function PlayerData.IsLoaded(p: Player): boolean
	local s = sessions[p]
	return s ~= nil and s.Loaded
end

function PlayerData.MarkDirty(p: Player)
	local s = sessions[p]
	if s then
		s.Dirty = true
	end
end

function PlayerData.Owns(p: Player, id: string): boolean
	local d = PlayerData.Get(p)
	local item = Cosmetics.ById[id]
	if not d or not item then
		return false
	end
	if d.Owned[id] then
		return true
	end
	local u = item.Unlock
	if u.Kind == "Default" then
		return true
	elseif u.Kind == "Level" then
		-- tras el prestigio se conservan los desbloqueos por nivel
		return (d.Prestige or 0) > 0 or PlayerData.AccountLevel(p) >= u.Value
	elseif u.Kind == "Wins" then
		return d.Stats.Wins >= u.Value
	elseif u.Kind == "Challenge" then
		return d.Challenges.Done[u.Value] == true
	end
	return false
end

function PlayerData.AccountLevel(p: Player): number
	local d = PlayerData.Get(p)
	if not d then
		return 1
	end
	local lvl = Rules.AccountLevel(d.XP, GameConfig.XPForLevel)
	return lvl
end

-- Envía al cliente una vista segura del perfil (sin campos internos)
function PlayerData.Push(p: Player)
	local s = sessions[p]
	if not s then
		return
	end
	local d = s.Data
	local lvl, cur, need = Rules.AccountLevel(d.XP, GameConfig.XPForLevel)
	local owned = {}
	for _, it in Cosmetics.Items do
		if PlayerData.Owns(p, it.Id) then
			owned[it.Id] = true
		end
	end
	Remotes.Event("Profile"):FireClient(p, {
		Loaded = s.Loaded,
		Error = s.Error,
		Created = d.Created,
		XP = d.XP,
		Level = lvl,
		Prestige = d.Prestige,
		CanPrestige = Rules.CanPrestige(lvl, d.Prestige, GameConfig),
		PrestigeLevel = GameConfig.PrestigeLevel,
		LoginStreak = d.Login.Count,
		BestLoginStreak = d.Login.Best,
		LevelXP = cur,
		LevelNeed = need,
		Credits = d.Credits,
		Stats = d.Stats,
		History = d.History,
		Medals = d.Medals,
		Owned = owned,
		Equipped = d.Equipped,
		Settings = d.Settings,
		Challenges = ctx.Challenges.View(p),
		Pass = if ctx.SeasonPass then ctx.SeasonPass.View(p) else nil,
	})
end

function PlayerData.SetSetting(p: Player, key: string, value: any): boolean
	local d = PlayerData.Get(p)
	if not d then
		return false
	end
	local v = Schema.Clean(key, value)
	if v == nil then
		return false
	end
	if d.Settings[key] ~= v then
		d.Settings[key] = v
		PlayerData.MarkDirty(p)
	end
	return true
end

function PlayerData.Equip(p: Player, id: string): boolean
	local d = PlayerData.Get(p)
	local item = Cosmetics.ById[id]
	if not d or not item or not PlayerData.Owns(p, id) then
		return false
	end
	d.Equipped[item.Type] = id
	PlayerData.MarkDirty(p)
	return true
end

-- Multiplicador de XP vigente (evento de fin de semana); lo decide solo el servidor
function PlayerData.XPMult(): number
	return Rules.XPMultiplier(os.time(), GameConfig.WeekendXP)
end

-- Suma XP aplicando el evento vigente; devuelve la XP realmente concedida
function PlayerData.AddXP(p: Player, amount: number): number
	local d = PlayerData.Get(p)
	if not d or amount <= 0 then
		return 0
	end
	amount = math.floor(amount * PlayerData.XPMult())
	local before = PlayerData.AccountLevel(p)
	d.XP += math.floor(amount)
	PlayerData.MarkDirty(p)
	if ctx.SeasonPass then
		ctx.SeasonPass.AddXP(p, amount)
	end
	local after = PlayerData.AccountLevel(p)
	if after > before then
		ctx.Announcement.Notify(p, "Unlock", "¡NIVEL DE CUENTA " .. after .. "!", "Has subido de nivel de cuenta.", 2)
	end
	return amount
end

local loggedEconomyError = false
-- Registro de economía (Creator Dashboard). source = true si el jugador gana créditos.
function PlayerData.LogEconomy(p: Player, source: boolean, amount: number, tx: string, sku: string?)
	local d = PlayerData.Get(p)
	if not d or amount <= 0 then
		return
	end
	local ok, err = pcall(function()
		AnalyticsService:LogEconomyEvent(
			p,
			if source then Enum.AnalyticsEconomyFlowType.Source else Enum.AnalyticsEconomyFlowType.Sink,
			"Credits",
			math.floor(amount),
			math.floor(d.Credits),
			(Enum.AnalyticsEconomyTransactionType :: any)[tx].Name,
			sku
		)
	end)
	if not ok and not loggedEconomyError then
		loggedEconomyError = true
		warn("[GunGame] LogEconomyEvent:", err)
	end
end

-- Racha de días jugados: se cuenta al entrar con el perfil cargado
function PlayerData.CheckStreak(p: Player)
	local s = sessions[p]
	if not s or not s.Loaded then
		return
	end
	local d = s.Data
	local today = math.floor(os.time() / 86400)
	local count, isNew = Rules.NextStreak(d.Login.Day, d.Login.Count, today)
	if not isNew then
		return
	end
	d.Login.Day = today
	d.Login.Count = count
	d.Login.Best = math.max(d.Login.Best, count)
	local xp, credits = Rules.StreakReward(count, GameConfig.Streak)
	d.Credits += credits
	PlayerData.MarkDirty(p)
	PlayerData.LogEconomy(p, true, credits, "TimedReward", "LoginStreak")
	PlayerData.AddXP(p, xp)
	ctx.Announcement.Notify(p, "Unlock", "RACHA: DÍA " .. count, string.format("+%d XP · +%d créditos. Vuelve mañana para más.", xp, credits), 3)
	PlayerData.Push(p)
end

-- Amigo referido: premio único para el invitado y, si está aquí, para quien lo invitó
function PlayerData.CheckReferral(p: Player)
	local s = sessions[p]
	if not s or not s.Loaded then
		return
	end
	local ok, join = pcall(function()
		return p:GetJoinData()
	end)
	local by = ok and type(join) == "table" and join.ReferredByPlayerId or 0
	local d = s.Data
	local inviter = if type(by) == "number" and by > 0 then Players:GetPlayerByUserId(by) else nil
	local ds = inviter and sessions[inviter]
	local invList = if ds and ds.Loaded then ds.Data.Referral.Invited else nil
	local cfg = GameConfig.Referral
	local payNew, payInviter = Rules.ReferralRewards(p.UserId, by, d.Referral.Claimed, invList, cfg.MaxReferrals)
	if not payNew then
		return
	end
	d.Referral.Claimed = true
	d.Referral.By = by
	d.Credits += cfg.NewCredits
	PlayerData.MarkDirty(p)
	PlayerData.LogEconomy(p, true, cfg.NewCredits, "Onboarding", "Referral_New")
	PlayerData.AddXP(p, cfg.NewXP)
	ctx.Announcement.Notify(p, "Unlock", "¡BIENVENIDO!", string.format("Llegaste por invitación de un amigo: +%d XP · +%d créditos", cfg.NewXP, cfg.NewCredits), 3)
	PlayerData.Push(p)
	if payInviter and inviter and ds then
		ds.Data.Referral.Invited[tostring(p.UserId)] = true
		ds.Data.Credits += cfg.InviterCredits
		PlayerData.MarkDirty(inviter)
		PlayerData.LogEconomy(inviter, true, cfg.InviterCredits, "Gameplay", "Referral_Inviter")
		ctx.Announcement.Notify(inviter, "Unlock", "AMIGO INVITADO", string.format("%s llegó por tu invitación: +%d créditos", p.DisplayName, cfg.InviterCredits), 3)
		PlayerData.Push(inviter)
	end
end

function PlayerData.Prestige(p: Player): boolean
	local s = sessions[p]
	if not s or not s.Loaded then
		return false
	end
	local d = s.Data
	if not Rules.CanPrestige(PlayerData.AccountLevel(p), d.Prestige, GameConfig) then
		return false
	end
	d.Prestige += 1
	d.XP = 0
	PlayerData.MarkDirty(p)
	task.spawn(save, p, false)
	ctx.Announcement.Notify(p, "Unlock", "¡PRESTIGIO " .. d.Prestige .. "!", "Tu nivel vuelve a 1 y conservas todo lo desbloqueado.", 3)
	PlayerData.Push(p)
	return true
end

function PlayerData.Retry(p: Player)
	local s = sessions[p]
	if s and not s.Loaded then
		load(p)
		PlayerData.Push(p)
	end
end

function PlayerData.SaveNow(p: Player): boolean
	return save(p, false)
end

function PlayerData.Init(c: any)
	ctx = c
	-- aviso del evento para los clientes (solo visual: la XP la multiplica el servidor)
	task.spawn(function()
		local folder = game:GetService("ReplicatedStorage"):WaitForChild("GunGame")
		while true do
			folder:SetAttribute("DoubleXP", PlayerData.XPMult() > 1)
			task.wait(60)
		end
	end)
end

function PlayerData.Start()
	local function onJoin(p: Player)
		load(p)
		if p.Parent then
			ctx.Challenges.Refresh(p)
			PlayerData.Push(p)
			if ctx.Funnel then
				ctx.Funnel.Join(p)
			end
			-- el aviso de racha espera a que el cliente esté listo
			task.delay(6, function()
				if p.Parent then
					PlayerData.CheckStreak(p)
					PlayerData.CheckReferral(p)
				end
			end)
		end
	end
	Players.PlayerAdded:Connect(onJoin)
	for _, p in Players:GetPlayers() do
		task.spawn(onJoin, p)
	end
	Players.PlayerRemoving:Connect(function(p)
		save(p, true)
		sessions[p] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(GameConfig.AutosaveInterval)
			for p in sessions do
				task.spawn(save, p, false)
			end
		end
	end)
	game:BindToClose(function()
		if RunService:IsStudio() and not okStore then
			return
		end
		local pending = 0
		for p in sessions do
			pending += 1
			task.spawn(function()
				save(p, true)
				pending -= 1
			end)
		end
		local t0 = os.clock()
		while pending > 0 and os.clock() - t0 < 25 do
			task.wait(0.2)
		end
	end)
end

return PlayerData
