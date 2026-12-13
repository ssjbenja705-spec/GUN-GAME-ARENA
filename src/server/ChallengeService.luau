--!strict
-- ChallengeService: desafíos diarios/semanales (rotación determinista por fecha) y permanentes.
-- Se actualizan solo con el resumen de una partida terminada correctamente. Las recompensas se
-- entregan una única vez al cruzar el objetivo.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("GunGame"):WaitForChild("Shared")
local ChallengeConfig = require(Shared.ChallengeConfig)

local Challenges = {}
local ctx: any

function Challenges.Refresh(p: Player)
	local d = ctx.PlayerData.Get(p)
	if not d then
		return
	end
	local c = d.Challenges
	local t = os.time()
	local day, week = ChallengeConfig.DayKey(t), ChallengeConfig.WeekKey(t)
	if c.DayKey ~= day then
		c.DayKey = day
		c.Daily = {}
		for _, id in ChallengeConfig.DailyFor(t) do
			c.Daily[id] = 0
		end
		ctx.PlayerData.MarkDirty(p)
	end
	if c.WeekKey ~= week then
		c.WeekKey = week
		c.Weekly = {}
		c.WeekMaps = {}
		for _, id in ChallengeConfig.WeeklyFor(t) do
			c.Weekly[id] = 0
		end
		ctx.PlayerData.MarkDirty(p)
	end
end

local function amount(ch: any, s: any, distinctMaps: number): number
	if ch.Stat == "reachLevel" then
		return if (s.maxLevel or 0) >= (ch.Arg or 999) then 1 else 0
	elseif ch.Stat == "maps" then
		return -distinctMaps -- valor absoluto (ver abajo)
	end
	return s[ch.Stat] or 0
end

function Challenges.Apply(p: Player, s: any): { any }
	Challenges.Refresh(p)
	local d = ctx.PlayerData.Get(p)
	local done = {}
	if not d then
		return done
	end
	local c = d.Challenges
	if s.map then
		c.WeekMaps[s.map] = true
	end
	local weekMaps, allMaps = 0, 0
	for _ in c.WeekMaps do
		weekMaps += 1
	end
	for _ in d.Stats.Maps do
		allMaps += 1
	end
	local function process(tbl: { [string]: number }, mapsCount: number, permanent: boolean)
		for id, prog in tbl do
			local ch = ChallengeConfig.All[id]
			if ch and prog < ch.Goal then
				local a = amount(ch, s, mapsCount)
				local new = if a < 0 then -a else prog + a
				new = math.min(new, ch.Goal)
				tbl[id] = new
				if new >= ch.Goal then
					if permanent then
						c.Done[id] = true
					end
					d.Credits += ch.Credits
					ctx.PlayerData.LogEconomy(p, true, ch.Credits, "Gameplay", "Challenge_" .. id)
					ctx.PlayerData.AddXP(p, ch.XP)
					table.insert(done, { desc = ch.Desc, xp = ch.XP, credits = ch.Credits })
					ctx.Announcement.Notify(p, "Challenge", "DESAFÍO COMPLETADO", ch.Desc .. string.format(" · +%d XP · +%d créditos", ch.XP, ch.Credits), 2)
				end
			end
		end
	end
	for _, ch in ChallengeConfig.Permanent do
		if c.Perm[ch.Id] == nil then
			c.Perm[ch.Id] = 0
		end
	end
	process(c.Daily, weekMaps, false)
	process(c.Weekly, weekMaps, false)
	process(c.Perm, allMaps, true)
	ctx.PlayerData.MarkDirty(p)
	return done
end

-- Vista para la interfaz
function Challenges.View(p: Player): any
	local d = ctx.PlayerData.Get(p)
	if not d then
		return {}
	end
	local c = d.Challenges
	local function list(tbl: { [string]: number }, kind: string): { any }
		local out = {}
		for id, prog in tbl do
			local ch = ChallengeConfig.All[id]
			if ch then
				local k = if ch.Tier then kind .. " · " .. ChallengeConfig.TierNames[ch.Tier] else kind
				table.insert(out, { id = id, kind = k, tier = ch.Tier, desc = ch.Desc, goal = ch.Goal, progress = prog, xp = ch.XP, credits = ch.Credits, done = prog >= ch.Goal })
			end
		end
		table.sort(out, function(a, b)
			return a.id < b.id
		end)
		return out
	end
	local perm = {}
	for _, ch in ChallengeConfig.Permanent do
		local prog = c.Perm[ch.Id] or 0
		table.insert(perm, { id = ch.Id, kind = "Permanente", desc = ch.Desc, goal = ch.Goal, progress = prog, xp = ch.XP, credits = ch.Credits, done = c.Done[ch.Id] == true })
	end
	local t = os.time()
	return {
		Daily = list(c.Daily, "Diario"),
		Weekly = list(c.Weekly, "Semanal"),
		Permanent = perm,
		DailyReset = ChallengeConfig.NextDailyReset(t),
		WeeklyReset = ChallengeConfig.NextWeeklyReset(t),
	}
end

function Challenges.Init(c: any)
	ctx = c
end

return Challenges
