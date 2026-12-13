--!strict
-- Ladders: modos de partida definidos como DATOS (escaleras de armas). Funciones puras, probadas con Lune.
-- El servidor elige el modo por votación, construye la escalera con `Build` y la publica con
-- WeaponConfig (atributo "Ladder" de ReplicatedStorage.GunGame); servidor y clientes la aplican igual.
-- Para añadir un modo: una entrada en `Modes` y su rama en `Build`. La última arma SIEMPRE son los cuchillos.
-- Ubicación: ReplicatedStorage.GunGame.Shared.Ladders

local WeaponConfig = require(script.Parent.WeaponConfig)

export type Mode = {
	Id: string,
	Name: string,
	Desc: string,
	Rotate: number?, -- segundos entre rotaciones de armas (nil = escalera fija)
}

local Ladders = {}

Ladders.Default = "Clasico"

Ladders.Modes = {
	{ Id = "Clasico", Name = "CLÁSICO", Desc = "Los 25 niveles de siempre." },
	{ Id = "Pistolas", Name = "SOLO PISTOLAS", Desc = "13 niveles de pistolas y cuchillos al final." },
	{ Id = "Rotacion", Name = "ROTACIÓN", Desc = "Cada 20 s cambian las armas de todos los niveles.", Rotate = 20 },
	{ Id = "Aleatoria", Name = "ALEATORIA", Desc = "El orden de las armas se sortea en cada partida." },
} :: { Mode }

Ladders.ById = {} :: { [string]: Mode }
for _, m in Ladders.Modes do
	Ladders.ById[m.Id] = m
end

-- Pistolas del arsenal (semiautomáticas de una mano), en orden de dificultad
Ladders.Pistols = { "Chispa", "Vibora", "Cobalto", "Bengala" }
Ladders.PistolRounds = 3

local FINAL = "Cuchillos"

-- Escalera (lista de Id de arma) del modo. seed solo influye en el modo aleatorio.
function Ladders.Build(modeId: string, seed: number?): { string }
	local base = table.clone(WeaponConfig.Order)
	if modeId == "Pistolas" then
		local out = {}
		for _ = 1, Ladders.PistolRounds do
			for _, id in Ladders.Pistols do
				table.insert(out, id)
			end
		end
		table.insert(out, FINAL)
		return out
	elseif modeId == "Aleatoria" then
		-- barajado de Fisher-Yates de todo menos los cuchillos finales
		local rng = Random.new(seed or 0)
		for i = #base - 1, 2, -1 do
			local j = rng:NextInteger(1, i)
			base[i], base[j] = base[j], base[i]
		end
		return base
	end
	return base
end

-- Escalera desplazada `step` posiciones (los cuchillos finales no se mueven)
function Ladders.Rotate(ids: { string }, step: number): { string }
	local n = #ids
	local m = n - 1
	local out = table.create(n) :: { string }
	for i = 1, m do
		out[i] = ids[((i - 1 + step) % m) + 1]
	end
	out[n] = ids[n]
	return out
end

-- Voto de modo: sin votos gana el clásico; con empate se sortea entre los más votados
function Ladders.Resolve(votes: { [string]: number }, rng: Random): string
	local best, cands = 0, {}
	for _, m in Ladders.Modes do
		local v = votes[m.Id] or 0
		if v > best then
			best, cands = v, { m.Id }
		elseif v == best and v > 0 then
			table.insert(cands, m.Id)
		end
	end
	if #cands == 0 then
		return Ladders.Default
	end
	return cands[rng:NextInteger(1, #cands)]
end

return Ladders
