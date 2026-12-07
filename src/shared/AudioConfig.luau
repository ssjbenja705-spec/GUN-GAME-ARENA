--!strict
-- AudioConfig: biblioteca de sonido por clave y canal. Los audios originales se generan en
-- assets/audio (síntesis + voz) y se suben con tools/upload_audio. Sus ids quedan en AudioIds.
-- Si un id todavía es 0 se usa el sonido de respaldo incluido en Roblox (rbxasset://) o se omite.

local AudioIds = require(script.Parent.AudioIds)

export type Channel = "Music" | "Ambient" | "UI" | "Voice" | "SFX"
export type SoundDef = { Channel: Channel, Volume: number, Loop: boolean?, Fallback: string?, Priority: number?, Subtitle: string? }

local S: { [string]: SoundDef } = {
	-- Interfaz
	UiHover = { Channel = "UI", Volume = 0.25 },
	UiClick = { Channel = "UI", Volume = 0.5, Fallback = "rbxasset://sounds/volume_slider.ogg" },
	UiBack = { Channel = "UI", Volume = 0.45 },
	UiError = { Channel = "UI", Volume = 0.5 },
	UiJoin = { Channel = "UI", Volume = 0.45 },
	UiNotify = { Channel = "UI", Volume = 0.5 },
	Unlock = { Channel = "UI", Volume = 0.6 },
	-- Preparación
	CdTick = { Channel = "SFX", Volume = 0.6 },
	CdFinal = { Channel = "SFX", Volume = 0.8 },
	MatchStart = { Channel = "SFX", Volume = 0.8 },
	Intro = { Channel = "SFX", Volume = 0.7 },
	-- Presentador (prioridad mayor = más importante)
	VoGunGame = { Channel = "Voice", Volume = 1, Priority = 9, Subtitle = "JUEGO DE ARMAS" },
	VoVictory = { Channel = "Voice", Volume = 1, Priority = 10, Subtitle = "VICTORIA" },
	VoDefeat = { Channel = "Voice", Volume = 1, Priority = 10, Subtitle = "DERROTA" },
	VoFirstBlood = { Channel = "Voice", Volume = 1, Priority = 8, Subtitle = "PRIMERA BAJA" },
	VoFinalLevel = { Channel = "Voice", Volume = 1, Priority = 7, Subtitle = "ÚLTIMO NIVEL" },
	VoNearWin = { Channel = "Voice", Volume = 1, Priority = 7, Subtitle = "UN JUGADOR ESTÁ A PUNTO DE GANAR" },
	VoStreak = { Channel = "Voice", Volume = 1, Priority = 5, Subtitle = "RACHA DE BAJAS" },
	VoDouble = { Channel = "Voice", Volume = 1, Priority = 4, Subtitle = "DOBLE BAJA" },
	VoMulti = { Channel = "Voice", Volume = 1, Priority = 5, Subtitle = "BAJA MÚLTIPLE" },
	VoHumiliation = { Channel = "Voice", Volume = 1, Priority = 4, Subtitle = "HUMILLACIÓN" },
	VoHalfway = { Channel = "Voice", Volume = 1, Priority = 3, Subtitle = "MITAD DEL CAMINO" },
	VoOneMinute = { Channel = "Voice", Volume = 1, Priority = 6, Subtitle = "QUEDA UN MINUTO" },
	VoMatchEnd = { Channel = "Voice", Volume = 1, Priority = 9, Subtitle = "PARTIDA FINALIZADA" },
	-- Combate
	Reload = { Channel = "SFX", Volume = 0.5 },
	Equip = { Channel = "SFX", Volume = 0.5 },
	Empty = { Channel = "SFX", Volume = 0.4 },
	Charge = { Channel = "SFX", Volume = 0.5 },
	Hit = { Channel = "SFX", Volume = 0.55 },
	HitHead = { Channel = "SFX", Volume = 0.65 },
	Kill = { Channel = "SFX", Volume = 0.7 },
	Melee = { Channel = "SFX", Volume = 0.7 },
	Explosion = { Channel = "SFX", Volume = 0.8, Fallback = "rbxasset://sounds/impact_explosion_03.mp3" },
	Impact = { Channel = "SFX", Volume = 0.35 },
	LevelUp = { Channel = "SFX", Volume = 0.7 },
	LevelDown = { Channel = "SFX", Volume = 0.7 },
	Spawn = { Channel = "SFX", Volume = 0.5 },
	Death = { Channel = "SFX", Volume = 0.6, Fallback = "rbxasset://sounds/ouch.ogg" },
	Land = { Channel = "SFX", Volume = 0.35, Fallback = "rbxasset://sounds/action_jump_land.mp3" },
	Jump = { Channel = "SFX", Volume = 0.25, Fallback = "rbxasset://sounds/action_jump.mp3" },
	Splash = { Channel = "SFX", Volume = 0.6, Fallback = "rbxasset://sounds/impact_water.mp3" },
	VictorySting = { Channel = "Music", Volume = 0.8 },
	DefeatSting = { Channel = "Music", Volume = 0.7 },
	-- Música
	MusMenu = { Channel = "Music", Volume = 0.45, Loop = true },
	MusLobby = { Channel = "Music", Volume = 0.4, Loop = true },
	MusResults = { Channel = "Music", Volume = 0.45, Loop = true },
	-- Ambiente de mapas
	AmbOcean = { Channel = "Ambient", Volume = 0.5, Loop = true },
	AmbDesert = { Channel = "Ambient", Volume = 0.45, Loop = true },
	AmbTown = { Channel = "Ambient", Volume = 0.45, Loop = true },
}

-- Un sonido de disparo propio por equipamiento: Fire_<Id>
local WeaponConfig = require(script.Parent.WeaponConfig)
for id in WeaponConfig.Defs do
	S["Fire_" .. id] = { Channel = "SFX", Volume = 0.55 }
end

local AudioConfig = {
	Sounds = S,
	Channels = { "Music", "Ambient", "UI", "Voice", "SFX" } :: { Channel },
}

function AudioConfig.SoundId(key: string): string?
	local id = (AudioIds :: { [string]: number })[key]
	if id and id > 0 then
		return "rbxassetid://" .. tostring(id)
	end
	local def = S[key]
	return def and def.Fallback or nil
end

return AudioConfig
