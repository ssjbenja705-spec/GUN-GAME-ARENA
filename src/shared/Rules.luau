--!strict
-- Rules: lógica pura (sin servicios) compartida y testeable con Lune:
--  * orden de la clasificación con desempates deterministas
--  * decisión de la fase de emparejamiento
--  * resolución de votos de mapa
--  * nivel de cuenta a partir de XP

local Rules = {}

export type Row = {
	UserId: number,
	Name: string,
	Level: number,
	Kills: number,
	Deaths: number,
	Score: number,
	LevelAt: number, -- momento (segundos de partida) en que alcanzó su nivel actual
	Connected: boolean,
}

-- 1) mayor nivel 2) más bajas 3) llegó antes a ese nivel 4) menos muertes 5) UserId menor
function Rules.Compare(a: Row, b: Row): boolean
	if a.Connected ~= b.Connected then
		return a.Connected
	end
	if a.Level ~= b.Level then
		return a.Level > b.Level
	end
	if a.Kills ~= b.Kills then
		return a.Kills > b.Kills
	end
	if a.LevelAt ~= b.LevelAt then
		return a.LevelAt < b.LevelAt
	end
	if a.Deaths ~= b.Deaths then
		return a.Deaths < b.Deaths
	end
	return a.UserId < b.UserId
end

function Rules.Sort(rows: { Row }): { Row }
	table.sort(rows, Rules.Compare)
	return rows
end

export type QueueDecision = "Idle" | "Wait" | "StartCountdown" | "Cancel" | "Continue"

-- Decide qué hacer en la sala de espera.
--  phase: "Waiting" | "Countdown"; count: participantes; waitLeft: segundos de espera restantes
function Rules.Queue(phase: string, count: number, waitLeft: number, minP: number, maxP: number): QueueDecision
	if count <= 0 then
		return "Idle"
	end
	if phase == "Countdown" then
		if count < minP then
			return "Cancel"
		end
		return "Continue"
	end
	if count >= maxP then
		return "StartCountdown"
	end
	if waitLeft <= 0 and count >= minP then
		return "StartCountdown"
	end
	return "Wait"
end

-- votes: mapa -> cantidad. Devuelve el ganador; empate o sin votos -> aleatorio entre candidatos.
function Rules.ResolveVote(mapIds: { string }, votes: { [string]: number }, rng: Random): string
	local best, cands = -1, {}
	for _, id in mapIds do
		local v = votes[id] or 0
		if v > best then
			best, cands = v, { id }
		elseif v == best then
			table.insert(cands, id)
		end
	end
	return cands[rng:NextInteger(1, #cands)]
end

-- Multiplicador de XP del evento de fin de semana para el instante t (segundos UTC)
function Rules.XPMultiplier(t: number, cfg: { Enabled: boolean, Mult: number, UtcOffsetHours: number }): number
	if not cfg.Enabled then
		return 1
	end
	local d = os.date("!*t", t + cfg.UtcOffsetHours * 3600) :: any
	-- wday: 1 = domingo, 7 = sábado
	if d.wday == 1 or d.wday == 7 then
		return cfg.Mult
	end
	return 1
end

-- Devuelve nivel de cuenta, XP dentro del nivel y XP necesaria para el siguiente
function Rules.AccountLevel(totalXP: number, xpFor: (number) -> number): (number, number, number)
	local level, rest = 1, totalXP
	while rest >= xpFor(level) and level < 999 do
		rest -= xpFor(level)
		level += 1
	end
	return level, rest, xpFor(level)
end

-- Racha de días: devuelve el nuevo contador y si hoy es un día nuevo (premio)
function Rules.NextStreak(lastDay: number, count: number, today: number): (number, boolean)
	if lastDay == today then
		return count, false
	elseif lastDay == today - 1 then
		return count + 1, true
	end
	return 1, true
end

function Rules.StreakReward(count: number, cfg: any): (number, number)
	local k = math.clamp(count, 1, cfg.MaxDays)
	return k * cfg.XP, k * cfg.Credits
end

function Rules.CanPrestige(level: number, prestige: number, cfg: any): boolean
	return level >= cfg.PrestigeLevel and prestige < cfg.PrestigeMax
end

-- Premio por referido: ¿se paga al invitado? ¿y al que invita?
function Rules.ReferralRewards(newUserId: number, referredBy: any, alreadyClaimed: boolean, inviterList: { [string]: boolean }?, max: number): (boolean, boolean)
	if type(referredBy) ~= "number" or referredBy <= 0 or referredBy == newUserId or alreadyClaimed then
		return false, false
	end
	local inviterOk = false
	if inviterList then
		local n = 0
		for _ in inviterList do
			n += 1
		end
		inviterOk = not inviterList[tostring(newUserId)] and n < max
	end
	return true, inviterOk
end

function Rules.FormatTime(sec: number): string
	sec = math.max(0, math.floor(sec))
	return string.format("%02d:%02d", sec // 60, sec % 60)
end

-- Asistencias: quién (sin contar al que remató) hizo al menos `frac` de la vida máxima de la víctima
-- en los últimos `window` segundos. log = { [atacante] = { { a = daño, t = momento }, ... } }
function Rules.Assisters(log: { [any]: { { a: number, t: number } } }, killer: any, now: number, maxHealth: number, window: number, frac: number): { any }
	local out = {}
	for who, list in log do
		if who ~= killer then
			local sum = 0
			for _, e in list do
				if now - e.t <= window then
					sum += e.a
				end
			end
			if sum >= maxHealth * frac then
				table.insert(out, who)
			end
		end
	end
	return out
end

--- Baja a quien acaba de aparecer: no sube arma si murió menos de `window` s después de aparecer.
function Rules.IsSpawnKill(spawnedAt: number?, now: number, window: number): boolean
	return spawnedAt ~= nil and now - spawnedAt < window
end

--- Granjeo: `times` son los momentos de las bajas entre dos jugadores (en ambos sentidos), incluida la
--- actual. Si hay más de `max` dentro de `window` segundos, la baja deja de contar.
function Rules.IsFarming(times: { number }, now: number, window: number, max: number): boolean
	local n = 0
	for _, t in times do
		if now - t <= window then
			n += 1
		end
	end
	return n > max
end

--- Líder antes de la baja: el único con el nivel más alto (y por encima del 1). Empate = sin líder.
function Rules.IsLeader(levels: { [any]: number }, who: any): boolean
	local mine = levels[who]
	if not mine or mine <= 1 then
		return false
	end
	for k, l in levels do
		if k ~= who and l >= mine then
			return false
		end
	end
	return true
end

return Rules
