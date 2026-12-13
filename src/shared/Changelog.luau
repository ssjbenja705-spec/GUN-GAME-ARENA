--!strict
-- Changelog: registro de cambios que se ve en el juego (MENÚ → NOTICIAS). Lo más nuevo, primero.
-- Al publicar una versión: añadir una entrada arriba con su fecha y 3–6 puntos en lenguaje de jugador.
-- Ubicación: ReplicatedStorage.GunGame.Shared.Changelog

export type Entry = { Version: string, Date: string, Items: { string } }

return {
	{
		Version = "1.9",
		Date = "13-12-2026",
		Items = {
			"Modos nuevos por votación: Clásico, Solo pistolas, Rotación (las armas cambian cada 20 s) y Aleatoria.",
			"Fin de semana con doble XP (sábado y domingo).",
			"Registro de cambios dentro del juego (lo estás leyendo).",
			"Fachadas con contraventanas, jardineras y faroles en Frontera y Prueba 59.",
			"Luz de tarde más cálida en todos los mapas; contenedores, puestos de mercado y farolas nuevos.",
		},
	},
	{
		Version = "1.8",
		Date = "13-12-2026",
		Items = {
			"Antitrampas más justo: ninguna detección aislada expulsa a nadie.",
			"Chasquido del cargador sincronizado con la recarga.",
			"Bienvenida en tres pasos para jugadores nuevos.",
			"Pasos de rivales, disparos lejanos audibles y tinte de pantalla con poca vida.",
		},
	},
	{
		Version = "1.7",
		Date = "13-12-2026",
		Items = {
			"Prestigio, racha de días y desafíos diarios por dificultad.",
			"Pase de temporada de 30 días con recompensas gratuitas.",
			"Premio por invitar amigos y partidas con tu grupo de Roblox.",
			"El líder se resalta y vale +50 % de XP; marca de némesis y venganza.",
		},
	},
	{
		Version = "1.6",
		Date = "12-12-2026",
		Items = {
			"Asistencias: el 25 % del daño cuenta y cada 2 asistencias suben un arma.",
			"Informe de muerte con arma, distancia, disparo a la cabeza y vida del rival.",
			"Coberturas nuevas que cortan las líneas de visión más largas.",
			"Protección de 2 s al aparecer y partidas de 6 minutos.",
		},
	},
} :: { Entry }
