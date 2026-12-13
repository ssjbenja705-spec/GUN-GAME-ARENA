--!strict
-- MatchmakingManager: sala de espera cinematográfica, cola (2–10), espera de 60 s, cuenta regresiva
-- de 10 s, cancelación si quedan menos de 2, votación de mapas y grupos de hasta 5 personas.
-- Un servidor de Roblox aloja una única partida a la vez (capacidad 10), así que "buscar partida"
-- significa entrar en la cola de este servidor; quien pulsa JUGAR con la partida en curso queda
-- reservado para la siguiente y mientras tanto puede mirar como espectador.

local Players = game:GetService("Players")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("GunGame"):WaitForChild("Shared")
local GameConfig = require(Shared.GameConfig)
local MapConfig = require(Shared.MapConfig)
local UIConfig = require(Shared.UIConfig)
local Rules = require(Shared.Rules)

local MM = {}
local ctx: any

local queue: { Player } = {}
local waitEndsAt = 0
local countdownEndsAt = 0
local votes: { [Player]: string } = {}
local rng = Random.new()
local Ladders = require(Shared.Ladders)
local modeVotes: { [Player]: string } = {}

type Party = { Id: number, Leader: Player, Members: { Player } }
local parties: { [number]: Party } = {}
local partyOf: { [Player]: number } = {}
local invites: { [Player]: { [number]: number } } = {} -- partyId -> hora de la invitación
local nextPartyId = 0

local function now(): number
	return workspace:GetServerTimeNow()
end

-- Con bots activos basta 1 jugador (los bots rellenan) y la espera es más corta
local function minPlayers(): number
	return if GameConfig.Bots.Enabled then 1 else GameConfig.MinPlayers
end

local function queueWait(): number
	return if GameConfig.Bots.Enabled then math.min(GameConfig.QueueWait, GameConfig.Bots.QueueWait) else GameConfig.QueueWait
end

local function indexOf(list: { Player }, p: Player): number?
	return table.find(list, p)
end

function MM.Queue(): { Player }
	return queue
end

function MM.InQueue(p: Player): boolean
	return indexOf(queue, p) ~= nil
end

function MM.WaitEndsAt(): number
	return waitEndsAt
end

function MM.CountdownEndsAt(): number
	return countdownEndsAt
end

function MM.VoteCounts(): { [string]: number }
	local t = {}
	for _, m in MapConfig.List do
		t[m.Id] = 0
	end
	for p, id in votes do
		if indexOf(queue, p) then
			t[id] = (t[id] or 0) + 1
		end
	end
	return t
end

function MM.VoteOf(p: Player): string?
	return votes[p]
end

function MM.ModeVoteCounts(): { [string]: number }
	local t = {}
	for _, m in Ladders.Modes do
		t[m.Id] = 0
	end
	for p, id in modeVotes do
		if indexOf(queue, p) then
			t[id] = (t[id] or 0) + 1
		end
	end
	return t
end

function MM.ModeVoteOf(p: Player): string?
	return modeVotes[p]
end

function MM.PartyView(p: Player): any
	local id = partyOf[p]
	local party = id and parties[id]
	local inv = {}
	for pid in invites[p] or {} do
		local pp = parties[pid]
		if pp then
			table.insert(inv, { id = pid, from = pp.Leader.DisplayName })
		end
	end
	if not party then
		return { invites = inv }
	end
	local members = {}
	for _, m in party.Members do
		table.insert(members, { id = m.UserId, name = m.DisplayName, leader = m == party.Leader })
	end
	return { id = party.Id, leader = party.Leader == p, members = members, invites = inv }
end

local function members(p: Player): { Player }
	local id = partyOf[p]
	local party = id and parties[id]
	return if party then party.Members else { p }
end

local function addToQueue(group: { Player }): (boolean, string?)
	local phase = ctx.Match.Phase()
	local missing = 0
	for _, m in group do
		if not indexOf(queue, m) and not ctx.Match.InNext(m) then
			missing += 1
		end
	end
	if phase ~= "Waiting" and phase ~= "Countdown" then
		-- partida en curso: reservar plaza para la siguiente
		if ctx.Match.NextCount() + missing > GameConfig.MaxPlayers then
			return false, "No hay plazas para tu grupo en la próxima partida"
		end
		for _, m in group do
			ctx.Match.AddNext(m)
		end
		return true, UIConfig.Messages.NextMatch
	end
	if #queue + missing > GameConfig.MaxPlayers then
		return false, if #group > 1 then "No hay espacio suficiente para todo tu grupo" else "La sala está completa"
	end
	for _, m in group do
		if not indexOf(queue, m) then
			table.insert(queue, m)
			ctx.Announcement.All({ k = "Joined", name = m.DisplayName })
		end
	end
	if waitEndsAt == 0 then
		waitEndsAt = now() + queueWait()
	end
	return true
end

function MM.Remove(p: Player)
	local i = indexOf(queue, p)
	if i then
		table.remove(queue, i)
		ctx.Announcement.All({ k = "Left", name = p.DisplayName })
	end
	votes[p] = nil
	modeVotes[p] = nil
	if #queue == 0 then
		waitEndsAt = 0
	end
	ctx.Match.MarkDirty()
end

-- Al terminar una partida, los reservados pasan a la cola
function MM.Reopen(nextPlayers: { Player })
	queue = {}
	votes = {}
	modeVotes = {}
	waitEndsAt = 0
	countdownEndsAt = 0
	for _, p in nextPlayers do
		if p.Parent and not indexOf(queue, p) and #queue < GameConfig.MaxPlayers then
			table.insert(queue, p)
		end
	end
	if #queue > 0 then
		waitEndsAt = now() + queueWait()
	end
	ctx.Match.MarkDirty()
end

local function tick()
	local phase = ctx.Match.Phase()
	if phase ~= "Waiting" and phase ~= "Countdown" then
		return
	end
	-- limpiar desconectados
	for i = #queue, 1, -1 do
		if not queue[i].Parent then
			table.remove(queue, i)
		end
	end
	local waitLeft = if waitEndsAt > 0 then waitEndsAt - now() else queueWait()
	local decision = Rules.Queue(phase, #queue, waitLeft, minPlayers(), GameConfig.MaxPlayers)
	if decision == "Idle" then
		waitEndsAt = 0
		if phase == "Countdown" then
			ctx.Match.SetPhase("Waiting")
		end
	elseif decision == "Wait" then
		if waitLeft <= 0 then
			-- se agotó el tiempo con 1 jugador: reiniciar la espera
			waitEndsAt = now() + queueWait()
			for _, p in queue do
				ctx.Announcement.Event(p, { k = "Toast", text = string.format(UIConfig.Messages.NeedMore, minPlayers()) })
			end
			ctx.Match.MarkDirty()
		end
	elseif decision == "StartCountdown" then
		countdownEndsAt = now() + GameConfig.Countdown
		ctx.Match.SetPhase("Countdown", countdownEndsAt)
		ctx.Announcement.All({ k = "Countdown", endsAt = countdownEndsAt, full = #queue >= GameConfig.MaxPlayers })
	elseif decision == "Cancel" then
		countdownEndsAt = 0
		waitEndsAt = now() + queueWait()
		ctx.Match.SetPhase("Waiting")
		for _, p in queue do
			ctx.Announcement.Event(p, { k = "Cancelled", text = UIConfig.Messages.Cancelled })
		end
	elseif decision == "Continue" then
		if now() >= countdownEndsAt then
			local players = table.clone(queue)
			local ids = {}
			for _, m in MapConfig.List do
				table.insert(ids, m.Id)
			end
			local counts = MM.VoteCounts()
			local mapId = Rules.ResolveVote(ids, counts, rng)
			-- prueba en Studio: workspace:SetAttribute("GGForceMap", "<Id>") fija el mapa (sin efecto publicado)
			local forced = game:GetService("RunService"):IsStudio() and workspace:GetAttribute("GGForceMap")
			if type(forced) == "string" and MapConfig.ById[forced] then
				mapId = forced
			end
			local modeId = Ladders.Resolve(MM.ModeVoteCounts(), rng)
			local forcedMode = game:GetService("RunService"):IsStudio() and workspace:GetAttribute("GGForceMode")
			if type(forcedMode) == "string" and Ladders.ById[forcedMode] then
				modeId = forcedMode
			end
			queue = {}
			votes = {}
			modeVotes = {}
			waitEndsAt = 0
			countdownEndsAt = 0
			ctx.Match.Begin(players, mapId, modeId)
		end
	end
end

-- Acciones de menú relacionadas con el emparejamiento
function MM.Handle(p: Player, action: string, arg: any): boolean
	if action == "Queue" then
		local group = members(p)
		local id = partyOf[p]
		if id and parties[id].Leader ~= p then
			ctx.Announcement.Event(p, { k = "Toast", text = "Solo el líder del grupo puede iniciar la búsqueda" })
			return true
		end
		local ok, msg = addToQueue(group)
		if ok then
			for _, m in group do
				ctx.Funnel.Queued(m)
			end
		end
		if not ok then
			for _, m in group do
				ctx.Announcement.Event(m, { k = "Toast", text = msg, bad = true })
			end
		elseif msg then
			for _, m in group do
				ctx.Announcement.Event(m, { k = "Toast", text = msg })
			end
		end
		ctx.Match.MarkDirty()
	elseif action == "LeaveQueue" then
		for _, m in members(p) do
			MM.Remove(m)
			ctx.Match.RemoveNext(m)
		end
		ctx.Match.MarkDirty()
	elseif action == "Vote" then
		if type(arg) == "string" and MapConfig.ById[arg] and indexOf(queue, p) then
			votes[p] = arg -- cambiar el voto sustituye el anterior: un voto por jugador
			ctx.Match.MarkDirty()
		end
	elseif action == "VoteMode" then
		if type(arg) == "string" and Ladders.ById[arg] and indexOf(queue, p) then
			modeVotes[p] = arg
			ctx.Match.MarkDirty()
		end
	elseif action == "PartyCreate" then
		if not partyOf[p] then
			nextPartyId += 1
			parties[nextPartyId] = { Id = nextPartyId, Leader = p, Members = { p } }
			partyOf[p] = nextPartyId
		end
		ctx.Match.MarkDirty()
	elseif action == "PartyInvite" then
		local id = partyOf[p]
		local party = id and parties[id]
		local target = type(arg) == "number" and Players:GetPlayerByUserId(arg)
		if party and party.Leader == p and target and target ~= p and not partyOf[target] then
			if #party.Members >= GameConfig.MaxPartySize then
				ctx.Announcement.Event(p, { k = "Toast", text = "El grupo está completo (máx. 5)", bad = true })
			else
				invites[target] = invites[target] or {}
				invites[target][party.Id] = os.clock()
				ctx.Announcement.Notify(target, "Invite", "INVITACIÓN DE GRUPO", p.DisplayName .. " te invita a su grupo", 3)
			end
		end
		ctx.Match.MarkDirty()
	elseif action == "PartyAccept" then
		local party = type(arg) == "number" and parties[arg]
		if party and invites[p] and invites[p][arg] and not partyOf[p] then
			invites[p][arg] = nil
			if #party.Members >= GameConfig.MaxPartySize then
				ctx.Announcement.Event(p, { k = "Toast", text = "El grupo ya está completo", bad = true })
			else
				table.insert(party.Members, p)
				partyOf[p] = party.Id
				for _, m in party.Members do
					ctx.Announcement.Event(m, { k = "Toast", text = p.DisplayName .. " se unió al grupo" })
				end
				-- si el líder ya está en cola, el nuevo integrante se suma si hay espacio
				if indexOf(queue, party.Leader) then
					addToQueue({ p })
				end
			end
		end
		ctx.Match.MarkDirty()
	elseif action == "PartyDecline" then
		if type(arg) == "number" and invites[p] then
			invites[p][arg] = nil
		end
		ctx.Match.MarkDirty()
	elseif action == "PartyLeave" then
		MM.LeaveParty(p)
		ctx.Match.MarkDirty()
	elseif action == "PartyKick" then
		local id = partyOf[p]
		local party = id and parties[id]
		local target = type(arg) == "number" and Players:GetPlayerByUserId(arg)
		if party and party.Leader == p and target and partyOf[target] == id and target ~= p then
			MM.LeaveParty(target)
		end
		ctx.Match.MarkDirty()
	else
		return false
	end
	return true
end

function MM.LeaveParty(p: Player)
	local id = partyOf[p]
	local party = id and parties[id]
	partyOf[p] = nil
	if not party then
		return
	end
	local i = table.find(party.Members, p)
	if i then
		table.remove(party.Members, i)
	end
	if #party.Members == 0 then
		parties[party.Id] = nil
	elseif party.Leader == p then
		party.Leader = party.Members[1]
		ctx.Announcement.Event(party.Leader, { k = "Toast", text = "Ahora eres el líder del grupo" })
	end
end

-- Grupos de Roblox (Player.PartyId): quien llega con su grupo entra solo en el grupo del juego
local function robloxParty(p: Player): string
	local ok, id = pcall(function()
		return (p :: any).PartyId
	end)
	return if ok and type(id) == "string" then id else ""
end

function MM.SyncRobloxParty(p: Player)
	local pid = robloxParty(p)
	if pid == "" or partyOf[p] or not p.Parent then
		return
	end
	for _, q in Players:GetPlayers() do
		if q ~= p and robloxParty(q) == pid then
			local id = partyOf[q]
			local party = id and parties[id]
			if not party then
				nextPartyId += 1
				party = { Id = nextPartyId, Leader = q, Members = { q } }
				parties[nextPartyId] = party
				partyOf[q] = nextPartyId
			end
			if party and #party.Members < GameConfig.MaxPartySize then
				table.insert(party.Members, p)
				partyOf[p] = party.Id
				for _, m in party.Members do
					ctx.Announcement.Event(m, { k = "Toast", text = p.DisplayName .. " se unió al grupo (grupo de Roblox)" })
				end
				if indexOf(queue, party.Leader) then
					addToQueue({ p })
				end
				ctx.Match.MarkDirty()
			end
			return
		end
	end
end

function MM.Init(c: any)
	ctx = c
end

function MM.Start()
	local function watch(p: Player)
		task.delay(3, MM.SyncRobloxParty, p)
		pcall(function()
			p:GetPropertyChangedSignal("PartyId"):Connect(function()
				MM.SyncRobloxParty(p)
			end)
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, p in Players:GetPlayers() do
		watch(p)
	end
	Players.PlayerRemoving:Connect(function(p)
		MM.Remove(p)
		MM.LeaveParty(p)
		invites[p] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(0.2)
			local ok, err = pcall(tick)
			if not ok then
				warn("[GunGame] Matchmaking:", err)
			end
		end
	end)
end

return MM
