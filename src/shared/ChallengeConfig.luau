--!strict
-- ChallengeConfig: desafíos diarios, semanales y permanentes. Se evalúan SOLO al terminar
-- correctamente una partida (nunca con estadísticas provisionales).
-- Stat: play | complete | win | reachLevel (Arg = nivel) | maps (mapas distintos) | kills | melee | headshots | top3

export type Challenge = { Id: string, Desc: string, Stat: string, Goal: number, Arg: number?, XP: number, Credits: number }

local Daily: { Challenge } = {
	{ Id = "D_Play2", Desc = "Juega 2 partidas", Stat = "play", Goal = 2, XP = 200, Credits = 40 },
	{ Id = "D_Kills15", Desc = "Consigue 15 bajas", Stat = "kills", Goal = 15, XP = 250, Credits = 50 },
	{ Id = "D_Level10", Desc = "Alcanza el nivel 10 en una partida", Stat = "reachLevel", Arg = 10, Goal = 1, XP = 250, Credits = 50 },
	{ Id = "D_Head5", Desc = "Consigue 5 impactos a la cabeza que eliminen", Stat = "headshots", Goal = 5, XP = 200, Credits = 40 },
	{ Id = "D_Melee2", Desc = "Humilla a 2 rivales", Stat = "melee", Goal = 2, XP = 250, Credits = 50 },
	{ Id = "D_Top3", Desc = "Termina entre los 3 primeros", Stat = "top3", Goal = 1, XP = 300, Credits = 60 },
	{ Id = "D_Complete3", Desc = "Completa 3 partidas", Stat = "complete", Goal = 3, XP = 300, Credits = 60 },
}

local Weekly: { Challenge } = {
	{ Id = "W_Win3", Desc = "Gana 3 partidas", Stat = "win", Goal = 3, XP = 1200, Credits = 250 },
	{ Id = "W_Kills100", Desc = "Consigue 100 bajas", Stat = "kills", Goal = 100, XP = 1000, Credits = 200 },
	{ Id = "W_Maps3", Desc = "Juega en los 3 mapas", Stat = "maps", Goal = 3, XP = 800, Credits = 150 },
	{ Id = "W_Level20", Desc = "Llega al último nivel 3 veces", Stat = "reachLevel", Arg = 20, Goal = 3, XP = 1000, Credits = 200 },
	{ Id = "W_Play15", Desc = "Juega 15 partidas", Stat = "play", Goal = 15, XP = 900, Credits = 180 },
}

local Permanent: { Challenge } = {
	{ Id = "P_FirstMatch", Desc = "Completa tu primera partida", Stat = "complete", Goal = 1, XP = 300, Credits = 100 },
	{ Id = "P_FirstWin", Desc = "Consigue tu primera victoria", Stat = "win", Goal = 1, XP = 800, Credits = 200 },
	{ Id = "P_Wins10", Desc = "Gana 10 partidas", Stat = "win", Goal = 10, XP = 2000, Credits = 500 },
	{ Id = "P_Kills100", Desc = "Consigue 100 bajas", Stat = "kills", Goal = 100, XP = 1500, Credits = 300 },
	{ Id = "P_Kills1000", Desc = "Consigue 1.000 bajas", Stat = "kills", Goal = 1000, XP = 5000, Credits = 1000 },
	{ Id = "P_Melee25", Desc = "Humilla a 25 rivales", Stat = "melee", Goal = 25, XP = 1500, Credits = 300 },
	{ Id = "P_Maps3", Desc = "Juega en los 3 mapas", Stat = "maps", Goal = 3, XP = 500, Credits = 100 },
}

local All: { [string]: Challenge } = {}
for _, list in { Daily, Weekly, Permanent } do
	for _, ch in list do
		All[ch.Id] = ch
	end
end

-- Selección determinista por periodo (todos los servidores eligen los mismos desafíos)
local function pick(list: { Challenge }, count: number, seed: number): { string }
	local rng = Random.new(seed)
	local pool = table.clone(list)
	local out = {}
	for _ = 1, math.min(count, #pool) do
		local i = rng:NextInteger(1, #pool)
		table.insert(out, pool[i].Id)
		table.remove(pool, i)
	end
	return out
end

local ChallengeConfig = { Daily = Daily, Weekly = Weekly, Permanent = Permanent, All = All }

function ChallengeConfig.DayKey(t: number): number
	return math.floor(t / 86400)
end
function ChallengeConfig.WeekKey(t: number): number
	return math.floor((t / 86400 + 3) / 7) -- semanas que empiezan en lunes
end
function ChallengeConfig.DailyFor(t: number): { string }
	return pick(Daily, 3, ChallengeConfig.DayKey(t) * 7919)
end
function ChallengeConfig.WeeklyFor(t: number): { string }
	return pick(Weekly, 3, ChallengeConfig.WeekKey(t) * 104729)
end
function ChallengeConfig.NextDailyReset(t: number): number
	return (ChallengeConfig.DayKey(t) + 1) * 86400
end
function ChallengeConfig.NextWeeklyReset(t: number): number
	return ((ChallengeConfig.WeekKey(t) + 1) * 7 - 3) * 86400
end

return ChallengeConfig
