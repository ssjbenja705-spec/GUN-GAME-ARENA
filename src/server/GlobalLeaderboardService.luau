--!strict
-- GlobalLeaderboardService: clasificaciones persistentes con OrderedDataStore.
--   Global de victorias · semanal · mensual · nivel de cuenta · bajas · amigos.
-- Solo se escriben valores validados del perfil (tras una partida terminada). Lecturas con caché.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("GunGame"):WaitForChild("Shared")
local Remotes = require(Shared.Remotes)
local ChallengeConfig = require(Shared.ChallengeConfig)

local Boards = {}
local ctx: any

local function weekKey(): string
	return "GG_WinsW_" .. ChallengeConfig.WeekKey(os.time())
end
local function monthKey(): string
	return "GG_WinsM_" .. os.date("!%Y%m")
end

local function ods(name: string): OrderedDataStore?
	local ok, s = pcall(function()
		return DataStoreService:GetOrderedDataStore(name)
	end)
	return if ok then s else nil
end

local BOARDS: { [string]: () -> string } = {
	Wins = function()
		return "GG_Wins"
	end,
	Weekly = weekKey,
	Monthly = monthKey,
	Level = function()
		return "GG_Level"
	end,
	Kills = function()
		return "GG_Kills"
	end,
}

local cache: { [string]: { t: number, rows: { any } } } = {}
local names: { [number]: string } = {}

local function nameOf(uid: number): string
	if names[uid] then
		return names[uid]
	end
	local ok, n = pcall(function()
		return Players:GetNameFromUserIdAsync(uid)
	end)
	names[uid] = if ok and n then n else ("Jugador " .. uid)
	return names[uid]
end

function Boards.Record(p: Player, won: boolean)
	local d = ctx.PlayerData.Get(p)
	if not d or not ctx.PlayerData.IsLoaded(p) then
		return
	end
	local key = tostring(p.UserId)
	local function set(name: string, value: number)
		local s = ods(name)
		if s then
			pcall(function()
				(s :: OrderedDataStore):SetAsync(key, math.floor(value))
			end)
		end
	end
	set("GG_Wins", d.Stats.Wins)
	set("GG_Kills", d.Stats.Kills)
	set("GG_Level", ctx.PlayerData.AccountLevel(p))
	if won then
		for _, name in { weekKey(), monthKey() } do
			local s = ods(name)
			if s then
				pcall(function()
					(s :: OrderedDataStore):IncrementAsync(key, 1)
				end)
			end
		end
	end
end

local function top(board: string): { any }
	local name = BOARDS[board]()
	local c = cache[name]
	if c and os.clock() - c.t < 60 then
		return c.rows
	end
	local rows = {}
	local s = ods(name)
	if s then
		local ok, pages = pcall(function()
			return (s :: OrderedDataStore):GetSortedAsync(false, 50)
		end)
		if ok and pages then
			for i, entry in (pages :: DataStorePages):GetCurrentPage() do
				local uid = tonumber(entry.key) or 0
				table.insert(rows, { pos = i, id = uid, name = nameOf(uid), value = entry.value })
			end
		end
	end
	cache[name] = { t = os.clock(), rows = rows }
	return rows
end

local friendCache: { [number]: { t: number, rows: { any } } } = {}
local function friends(p: Player): { any }
	local c = friendCache[p.UserId]
	if c and os.clock() - c.t < 300 then
		return c.rows
	end
	local ids = { p.UserId }
	local ok, pages = pcall(function()
		return Players:GetFriendsAsync(p.UserId)
	end)
	if ok and pages then
		local fp = pages :: FriendPages
		while #ids < 40 do
			for _, f in fp:GetCurrentPage() do
				table.insert(ids, f.Id)
				names[f.Id] = f.Username
			end
			if fp.IsFinished then
				break
			end
			local ok2 = pcall(function()
				fp:AdvanceToNextPageAsync()
			end)
			if not ok2 then
				break
			end
		end
	end
	local rows = {}
	local s = ods("GG_Wins")
	for _, uid in ids do
		local v = 0
		if s then
			local ok3, val = pcall(function()
				return (s :: OrderedDataStore):GetAsync(tostring(uid))
			end)
			v = if ok3 and type(val) == "number" then val else 0
		end
		table.insert(rows, { id = uid, name = nameOf(uid), value = v })
	end
	table.sort(rows, function(a, b)
		return if a.value ~= b.value then a.value > b.value else a.id < b.id
	end)
	for i, r in rows do
		r.pos = i
	end
	friendCache[p.UserId] = { t = os.clock(), rows = rows }
	return rows
end

function Boards.Init(c: any)
	ctx = c
end

function Boards.Start()
	Remotes.Function("Query").OnServerInvoke = function(p: Player, kind: any)
		if not ctx.AntiExploit.Allow(p, "query", 1, 4) then
			return { error = "Demasiadas solicitudes, espera un momento" }
		end
		if kind == "Friends" then
			return { rows = friends(p) }
		elseif type(kind) == "string" and BOARDS[kind] then
			return { rows = top(kind) }
		end
		return { error = "Clasificación desconocida" }
	end
end

return Boards
