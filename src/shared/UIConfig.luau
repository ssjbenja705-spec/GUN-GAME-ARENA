--!strict
-- UIConfig: paleta, tipografías, mensajes configurables y temas de interfaz.

local function c(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local UIConfig = {
	Font = {
		Title = Enum.Font.GothamBlack,
		Bold = Enum.Font.GothamBold,
		Medium = Enum.Font.GothamMedium,
		Body = Enum.Font.Gotham,
		Mono = Enum.Font.RobotoMono,
	},
	Color = {
		Bg = c(10, 12, 16),
		Panel = c(18, 22, 28),
		Panel2 = c(28, 33, 42),
		Line = c(60, 68, 80),
		Text = c(236, 240, 245),
		Dim = c(150, 160, 175),
		Accent = c(255, 176, 32),
		Accent2 = c(255, 120, 40),
		Good = c(90, 230, 120),
		Bad = c(255, 70, 70),
		Info = c(80, 180, 255),
		Gold = c(255, 210, 80),
		Silver = c(200, 210, 220),
		Bronze = c(205, 130, 80),
		Disabled = c(70, 75, 85),
	},
	-- Temas de interfaz (cosméticos): cambian el color de acento
	Themes = {
		Default = c(255, 176, 32),
		Hielo = c(110, 210, 255),
		Toxico = c(140, 255, 90),
		Carmesi = c(255, 70, 90),
		Real = c(190, 120, 255),
		Oro = c(255, 215, 90),
	},
	-- Modos para daltonismo: color de enemigos / aliados / avisos
	ColorBlind = {
		None = { Enemy = c(255, 70, 70), Self = c(90, 230, 120), Warn = c(255, 176, 32) },
		Deuteranopia = { Enemy = c(255, 140, 0), Self = c(60, 150, 255), Warn = c(255, 230, 0) },
		Protanopia = { Enemy = c(255, 200, 0), Self = c(60, 150, 255), Warn = c(255, 255, 255) },
		Tritanopia = { Enemy = c(255, 60, 120), Self = c(0, 200, 200), Warn = c(255, 255, 255) },
	},
	Messages = {
		Kill = "ELIMINASTE A %s",
		KilledBy = "%s TE ELIMINÓ",
		DoubleKill = "¡DOBLE BAJA!",
		MultiKill = "¡BAJA MÚLTIPLE x%d!",
		Streak = "¡RACHA DE %d!",
		LevelUp = "NIVEL %d",
		FinalLevel = "¡ÚLTIMO NIVEL!",
		NearWin = "%s ESTÁ EN EL ÚLTIMO NIVEL",
		Demoted = "%s TE HUMILLÓ · RETROCEDES UN NIVEL",
		Humiliation = "HUMILLASTE A %s",
		FirstBlood = "PRIMERA BAJA",
		Victory = "VICTORIA",
		Defeat = "DERROTA",
		Suicide = "TE ELIMINASTE",
		OutOfBounds = "¡FUERA DEL ÁREA! VUELVE EN %d",
		Spawned = "PROTEGIDO",
		WaitingPlayers = "BUSCANDO JUGADORES",
		NeedMore = "SE NECESITAN AL MENOS %d JUGADORES",
		Cancelled = "INICIO CANCELADO: FALTAN JUGADORES",
		Full = "SALA COMPLETA",
		Preparing = "PREPARANDO PARTIDA",
		NextMatch = "ENTRARÁS EN LA PRÓXIMA PARTIDA",
	},
	Phases = {
		Lobby = "EN MENÚ",
		Waiting = "BUSCANDO JUGADORES",
		Countdown = "PREPARANDO",
		Loading = "CARGANDO MAPA",
		Intro = "PRESENTACIÓN",
		Playing = "EN COMBATE",
		Victory = "VICTORIA",
		Results = "RESULTADOS",
	},
	News = {
		{ Title = "TEMPORADA 1: EN MARCHA", Body = "Cuatro mapas, veinticinco niveles y desafíos que se renuevan cada día y cada semana." },
		{ Title = "NUEVO: MODOS POR VOTACIÓN", Body = "En la sala vota el modo: Clásico, Solo pistolas, Rotación o Aleatoria." },
		{ Title = "NUEVO: PULSO FINAL", Body = "El último nivel es un guantelete de impulso de corto alcance. Acércate para ganar." },
		{ Title = "GRUPOS", Body = "Crea un grupo de hasta 5 personas y entrad juntos en la misma partida." },
	},
	Credits = {
		"Diseño, programación y arte: equipo GUN GAME",
		"Modelos y mapas generados con Blender",
		"Voz del presentador: síntesis original",
		"Música y efectos: síntesis original",
		"Hecho con Roblox Studio y Luau",
	},
}

return UIConfig
