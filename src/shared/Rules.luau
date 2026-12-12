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

-- Devuelve nivel de cuenta, XP dentro del nivel y XP necesaria para el siguiente
function Rules.AccountLevel(totalXP: number, xpFor: (number) -> number): (number, number, number)
	local level, rest = 1, totalXP
	while rest >= xpFor(level) and level < 999 do
		rest -= xpFor(level)
		level += 1
	end
	return level, rest, xpFor(level)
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

return Rules
