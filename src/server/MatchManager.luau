--!strict
-- MatchManager: administrador central de la partida.
-- Fases: Waiting → Countdown → Loading → Intro → Playing (NearWin) → Victory → Results → Waiting
-- Controla participantes, mapa, reloj oficial (tiempo del servidor), ganador, cierre y
-- registro de estadísticas (solo si la partida terminó correctamente).

local Players = game:GetService("Players")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("GunGame"):WaitForChild("Shared")
local GameConfig = require(Shared.GameConfig)
local WeaponConfig = require(Shared.WeaponConfig)
local Ladders = require(Shared.Ladders)
local GunGameFolder = game:GetService("ReplicatedStorage"):WaitForChild("GunGame")
local modeId = Ladders.Default

-- Publica la escalera de armas: el servidor la aplica ya (el atributo replica a los clientes)
local function publishLadder(ids: { string })
	WeaponConfig.SetLadder(ids)
	GunGameFolder:SetAttribute("Ladder", table.concat(ids, ","))
end
local Remotes = require(Shared.Remotes)

local Match = {}
local ctx: any

local phase = "Waiting"
local phaseEndsAt = 0
local mapId: string? = nil
local participants: { Player } = {}
local nextQueue: { Player } = {}
local ready: { [Player]: boolean } = {}
local nearWin = false
local matchStart = 0
local matchEndsAt = 0
local winner: Player? = nil
local finalRows: { any }? = nil
local cancelled = false
local dirty = true
local generation = 0 -- invalida temporizadores de partidas anteriores
local rewards: { [Player]: any } = {}

local function now(): number
	return workspace:GetServerTimeNow()
end

function Match.Phase(): string
	return phase
end

function Match.IsLive(): boolean
	return phase == "Playing"
end

function Match.MarkDirty()
	dirty = true
end

function Match.SetPhase(p: string, endsAt: number?)
	phase = p
	phaseEndsAt = endsAt or 0
	dirty = true
end

function Match.SetNearWin(v: boolean)
	nearWin = v
	dirty = true
end

function Match.InNext(p: Player): boolean
	return table.find(nextQueue, p) ~= nil
end

function Match.NextCount(): number
	return #nextQueue
end

function Match.AddNext(p: Player)
	if not table.find(nextQueue, p) and not table.find(participants, p) then
		table.insert(nextQueue, p)
		dirty = true
	end
end

function Match.RemoveNext(p: Player)
	local i = table.find(nextQueue, p)
	if i then
		table.remove(nextQueue, i)
		dirty = true
	end
end

function Match.MapId(): string?
	return mapId
end

local function despawnAll()
	ctx.Bots.Despawn()
	for _, p in Players:GetPlayers() do
		if p.Character then
			p.Character:Destroy()
			p.Character = nil
		end
	end
end

-- Estado personalizado por jugador
local function stateFor(p: Player): any
	local queue = ctx.Matchmaking.Queue()
	local qlist = {}
	for _, q in queue do
		table.insert(qlist, { id = q.UserId, name = q.DisplayName })
	end
	local plist = {}
	for _, q in participants do
		if q.Parent then
			table.insert(plist, { id = q.UserId, name = q.DisplayName })
		end
	end
	return {
		phase = phase,
		phaseEndsAt = phaseEndsAt,
		waitEndsAt = ctx.Matchmaking.WaitEndsAt(),
		mapId = mapId,
		queue = qlist,
		max = GameConfig.MaxPlayers,
		min = if GameConfig.Bots.Enabled then 1 else GameConfig.MinPlayers,
		votes = ctx.Matchmaking.VoteCounts(),
		myVote = ctx.Matchmaking.VoteOf(p),
		mode = modeId,
		modeVotes = ctx.Matchmaking.ModeVoteCounts(),
		myModeVote = ctx.Matchmaking.ModeVoteOf(p),
		doubleXP = ctx.PlayerData.XPMult() > 1,
		inQueue = ctx.Matchmaking.InQueue(p),
		inNext = Match.InNext(p),
		nextCount = #nextQueue,
		participant = ctx.Progression.IsParticipant(p) and phase ~= "Waiting" and phase ~= "Countdown",
		participants = plist,
		party = ctx.Matchmaking.PartyView(p),
		nearWin = nearWin,
		matchStart = matchStart,
		matchEndsAt = matchEndsAt,
		levels = WeaponConfig.Count(),
		winner = if winner then { id = winner.UserId, name = winner.DisplayName } else nil,
		cancelled = cancelled,
	}
end

local function pushStates()
	for _, p in Players:GetPlayers() do
		Remotes.Event("State"):FireClient(p, stateFor(p))
	end
end

-- Reparte estadísticas, XP, créditos, desafíos y clasificaciones globales
local function commit(rows: { any })
	local duration = math.floor(os.clock() - matchStart)
	for place, row in rows do
		local p = Players:GetPlayerByUserId(row.UserId)
		local st = ctx.Progression.AllStates()[row.UserId]
		if not p or not st or not row.Connected or not ctx.PlayerData.IsLoaded(p) then
			continue
		end
		local d = ctx.PlayerData.Get(p)
		local s = d.Stats
		local won = p == winner
		s.Matches += 1
		s.Completed += 1
		s.Kills += st.Kills
		s.Deaths += st.Deaths
		s.MeleeKills += st.MeleeKills
		s.Headshots += st.Headshots
		s.HighestLevel = math.max(s.HighestLevel, st.MaxLevel)
		s.PlayTime += duration
		s.Maps[mapId :: string] = (s.Maps[mapId :: string] or 0) + 1
		s.BestPlace = if s.BestPlace == 0 then place else math.min(s.BestPlace, place)
		if won then
			s.Wins += 1
			s.WinStreak += 1
			s.BestWinStreak = math.max(s.BestWinStreak, s.WinStreak)
			st.Medals.Victory = 1
			if st.Deaths == 0 then
				st.Medals.Flawless = 1
			end
		else
			s.WinStreak = 0
		end
		for id, n in st.Medals do
			d.Medals[id] = (d.Medals[id] or 0) + n
		end
		table.insert(d.History, 1, { t = os.time(), map = mapId, place = place, kills = st.Kills, deaths = st.Deaths, level = st.MaxLevel, win = won, players = #rows })
		while #d.History > 10 do
			table.remove(d.History)
		end
		local xp = GameConfig.XP.Match + GameConfig.XP.Completed + st.Kills * GameConfig.XP.Kill + (if won then GameConfig.XP.Win else 0) + (GameConfig.XP.PlaceBonus[place] or 0)
			+ math.floor((st.LeaderKills or 0) * GameConfig.XP.Kill * GameConfig.LeaderKillXP)
		local credits = GameConfig.Credits.Match + st.Kills * GameConfig.Credits.PerKill + (if won then GameConfig.Credits.Win else 0)
		d.Credits += credits
		ctx.PlayerData.LogEconomy(p, true, credits, "Gameplay", "Match")
		local baseXP = xp
		xp = ctx.PlayerData.AddXP(p, xp)
		local xpMult = if baseXP > 0 then xp / baseXP else 1
		ctx.Funnel.Finished(p)
		local done = ctx.Challenges.Apply(p, {
			play = 1,
			complete = 1,
			win = if won then 1 else 0,
			kills = st.Kills,
			melee = st.MeleeKills,
			headshots = st.Headshots,
			top3 = if place <= 3 then 1 else 0,
			maxLevel = st.MaxLevel,
			map = mapId,
		})
		ctx.PlayerData.MarkDirty(p)
		rewards[p] = { xp = xp, credits = credits, challenges = done, medals = st.Medals, place = place, xpMult = xpMult }
		task.spawn(function()
			ctx.PlayerData.SaveNow(p)
			ctx.GlobalBoards.Record(p, won)
			ctx.PlayerData.Push(p)
		end)
	end
end

local function finish(win: Player?, reason: string)
	if phase ~= "Playing" then
		return
	end
	generation += 1
	local gen = generation
	winner = win
	local rows = ctx.Scoreboard.Sorted()
	if not winner and not cancelled and #rows > 0 then
		winner = Players:GetPlayerByUserId(rows[1].UserId) or ctx.Bots.ByUserId(rows[1].UserId)
	end
	finalRows = rows
	Match.SetPhase("Victory", now() + GameConfig.VictoryDuration)
	ctx.Scoreboard.Send()
	local w = winner
	if w and not cancelled then
		local eq = ctx.PlayerData.Get(w)
		ctx.Announcement.All({ k = "Victory", id = w.UserId, name = w.DisplayName, reason = reason, fx = eq and eq.Equipped.VictoryFx or "FxConfeti" })
		for _, p in Players:GetPlayers() do
			ctx.Announcement.Announce(if p == w then "VoVictory" else "VoMatchEnd", if p == w then "VICTORIA" else "PARTIDA FINALIZADA", nil, p)
		end
	else
		ctx.Announcement.All({ k = "Victory", cancelled = true, reason = reason })
	end
	rewards = {}
	if not cancelled then
		commit(rows)
	end
	pushStates()
	task.delay(GameConfig.VictoryDuration, function()
		if gen ~= generation then
			return
		end
		despawnAll()
		Match.SetPhase("Results", now() + GameConfig.ResultsDuration)
		local duration = math.floor(os.clock() - matchStart)
		for _, p in Players:GetPlayers() do
			ctx.Announcement.Event(p, {
				k = "Results",
				rows = finalRows,
				winner = if winner then winner.UserId else nil,
				map = mapId,
				duration = duration,
				cancelled = cancelled,
				reason = reason,
				reward = rewards[p],
			})
		end
		task.delay(GameConfig.ResultsDuration, function()
			if gen ~= generation then
				return
			end
			Match.Reset()
		end)
	end)
end

function Match.Victory(p: Player)
	finish(p, "complete")
end

function Match.Reset()
	generation += 1
	ctx.Map.Unload()
	ctx.Progression.Clear()
	ctx.Combat.Reset()
	ctx.Spawn.Reset()
	ctx.Announcement.Reset()
	despawnAll()
	participants, ready = {}, {}
	mapId, winner, finalRows, nearWin, cancelled = nil, nil, nil, false, false
	matchEndsAt = 0
	Match.SetPhase("Waiting")
	local nxt = {}
	for _, q in nextQueue do
		if type(q) ~= "table" then
			table.insert(nxt, q)
		end
	end
	nextQueue = {}
	ctx.Bots.Clear()
	ctx.Matchmaking.Reopen(nxt)
	ctx.Scoreboard.Send()
end

function Match.Begin(players: { Player }, chosen: string, mode: string?)
	generation += 1
	local gen = generation
	-- modo de partida: escalera de armas como datos (Ladders); se fija antes de equipar a nadie
	modeId = if mode and Ladders.ById[mode] then mode else Ladders.Default
	local ladder = Ladders.Build(modeId, os.time())
	publishLadder(ladder)
	GunGameFolder:SetAttribute("LadderMode", modeId)
	participants = {}
	for _, p in players do
		if p.Parent then
			table.insert(participants, p)
		end
	end
	-- rellenar con bots si faltan jugadores
	local filled = ctx.Bots.Fill(#participants)
	for _, b in filled do
		table.insert(participants, b)
	end
	mapId = chosen
	ready = {}
	for _, b in filled do
		ready[b] = true
	end
	nearWin, winner, cancelled = false, nil, false
	Match.SetPhase("Loading", now() + GameConfig.MapLoadTimeout)
	ctx.Progression.Begin(participants)
	ctx.Combat.Reset()
	ctx.Spawn.Reset()
	ctx.Announcement.Reset()
	ctx.Announcement.All({ k = "MapChosen", map = chosen })
	pushStates()
	local ok = ctx.Map.Load(chosen)
	if not ok then
		warn("[GunGame] No se pudo cargar el mapa; se vuelve a la sala")
		for _, p in participants do
			ctx.Announcement.Event(p, { k = "Toast", text = "Error al cargar el mapa. Volviendo a la sala.", bad = true })
		end
		nextQueue = participants
		Match.Reset()
		return
	end
	ctx.Scoreboard.Send()
	dirty = true
	-- esperar a que los clientes confirmen la carga (o al tiempo máximo)
	task.spawn(function()
		local t0 = os.clock()
		while os.clock() - t0 < GameConfig.MapLoadTimeout do
			if gen ~= generation then
				return
			end
			local all = true
			for _, p in participants do
				if p.Parent and not ready[p] then
					all = false
				end
			end
			if all then
				break
			end
			task.wait(0.25)
		end
		if gen ~= generation then
			return
		end
		if ctx.Progression.Count() < GameConfig.MinPlayers then
			cancelled = true
			for _, p in participants do
				if p.Parent then
					ctx.Announcement.Event(p, { k = "Cancelled", text = "Faltan jugadores. Volviendo a la sala." })
				end
			end
			nextQueue = participants
			Match.Reset()
			return
		end
		-- presentación: aparecer congelados mientras suena "JUEGO DE ARMAS"
		Match.SetPhase("Intro", now() + GameConfig.IntroDuration)
		ctx.Announcement.Announce("VoGunGame", "JUEGO DE ARMAS", "intro")
		for _, p in participants do
			if p.Parent then
				task.spawn(ctx.Spawn.Spawn, p)
			end
		end
		task.wait(GameConfig.IntroDuration)
		if gen ~= generation then
			return
		end
		matchStart = os.clock()
		matchEndsAt = now() + GameConfig.MatchDuration
		Match.SetPhase("Playing", matchEndsAt)
		for _, p in participants do
			local hrp = p.Character and p.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if hrp then
				hrp.Anchored = false
				ctx.AntiExploit.Teleported(p)
			end
		end
		ctx.Announcement.All({ k = "MatchStart" })
		local modeInfo = Ladders.ById[modeId]
		if modeId ~= Ladders.Default then
			ctx.Announcement.All({ k = "Toast", text = "MODO: " .. modeInfo.Name .. " · " .. modeInfo.Desc })
		end
		-- modo rotación: cada N s todas las armas avanzan un puesto y se reequipa a todos
		if modeInfo.Rotate then
			task.spawn(function()
				local step = 0
				while true do
					task.wait(modeInfo.Rotate :: number)
					if phase ~= "Playing" or gen ~= generation then
						return
					end
					step += 1
					publishLadder(Ladders.Rotate(ladder, step))
					for q in ctx.Progression.Participants() do
						ctx.Combat.Equip(q, ctx.Progression.Level(q))
					end
					ctx.Announcement.All({ k = "Toast", text = "¡ROTACIÓN! Armas nuevas en todos los niveles" })
					dirty = true
				end
			end)
		end
		local warned = false
		while phase == "Playing" and gen == generation do
			local left = matchEndsAt - now()
			if left <= 60 and not warned then
				warned = true
				ctx.Announcement.Announce("VoOneMinute", "QUEDA UN MINUTO", "oneminute")
			end
			if left <= 0 then
				finish(nil, "time")
				break
			end
			local humans = 0
			for q in ctx.Progression.Participants() do
				if type(q) ~= "table" then
					humans += 1
				end
			end
			if humans == 0 or ctx.Progression.Count() < GameConfig.MinPlayers then
				-- sin rivales suficientes: la partida no terminó correctamente → no se guardan estadísticas
				cancelled = true
				finish(nil, "players")
				break
			end
			task.wait(0.25)
		end
	end)
end

function Match.SetReady(p: Player)
	if phase == "Loading" and table.find(participants, p) then
		ready[p] = true
	end
end

function Match.Rewards(p: Player): any
	return rewards[p]
end

function Match.Init(c: any)
	ctx = c
end

function Match.Start()
	Players.PlayerAdded:Connect(function(p)
		-- reconexión durante la partida
		if (phase == "Intro" or phase == "Playing") and ctx.Progression.TryReconnect(p) then
			local i = table.find(participants, p)
			if not i then
				for idx, q in participants do
					if q.UserId == p.UserId then
						participants[idx] = p
						i = idx
					end
				end
				if not i then
					table.insert(participants, p)
				end
			end
			task.delay(2, function()
				if p.Parent and Match.IsLive() then
					ctx.Announcement.Notify(p, "Reconnect", "RECONECTADO", "Has recuperado tu progreso en la partida.", 3)
					ctx.Spawn.Spawn(p)
				end
			end)
		end
		dirty = true
	end)
	Players.PlayerRemoving:Connect(function(p)
		Match.RemoveNext(p)
		ready[p] = nil
		dirty = true
	end)
	task.spawn(function()
		while true do
			task.wait(0.15)
			if dirty then
				dirty = false
				pushStates()
			end
		end
	end)
end

return Match
