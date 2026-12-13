--!strict
-- GameConfig: reglas centrales del modo GUN GAME. Cambiar valores aquí no requiere tocar los sistemas.
-- Ubicación: ReplicatedStorage.GunGame.Shared.GameConfig (lo leen servidor y cliente)

local GameConfig = {
	GameName = "GUN GAME: ARENA",
	ModeName = "JUEGO DE ARMAS",
	Version = "1.2.0",
	-- Cosméticos (camuflajes, uniformes, tarjetas, tienda y pase): reactivados el 13-12-2026 a petición del dueño.
	CosmeticsEnabled = true,

	-- Armas del paquete CC0 de Quaternius: id del modelo subido a Roblox (0 = usar los modelos básicos)
	WeaponPackAssetId = 101537139927899,
	-- Armas del paquete "Arsenal" (john95, CC-BY 3.0; assets/blender/build_arsenal.py): 15 niveles
	ArsenalPackAssetId = 104001921081790,
	WeaponPackMeshTurn = false, -- true si al importar las mallas quedaron giradas 180°
	-- El importador de Roblox deja las mallas del paquete Arsenal giradas 180° (comprobado con
	-- tools/studio/vmcheck.luau: la culata quedaba delante). true = girar cada pieza 180° sobre su centro.
	ArsenalMeshTurn = true,
	-- Pieles detalladas de los mapas (assets/blender/build_yacht_skin.py → modelo subido)
	MapSkins = { MareaNegra = 78035241967400 } :: { [string]: number },
	-- Armas reales: false = textura de color (funciona en todos los equipos); true = usar las versiones
	-- con SurfaceAppearance de Assets.RealWeaponsPBR (tools/studio/build_real_weapons.luau)
	UseRealPBR = false,

	-- Fondo del menú: calcomanías subidas a la cuenta del juego (Tierra de noche NASA, dominio público)
	MenuEarthDecal = 130579861670524,
	MenuGlowDecal = 133584114323583,
	-- hoja de iconos de los botones táctiles (assets/blender/render_touch_icons.py, 4 x 3 celdas de 128 px)
	TouchIconsDecal = 129100249994470,
	-- calcomanías de los 24 fotogramas renderizados en Blender (una vuelta completa, en orden)
	MenuEarthFrames = {
		131559495075929, 105592993998760, 132659102486068, 84408751617975, 103105266612348, 109324830221406,
		102282067071702, 81361824004119, 101734587163403, 106668036966555, 126142386971542, 126085312705356,
		115388363406589, 134632152993891, 75105020319350, 102043824614824, 78945556371351, 105140660706260,
		116423420345878, 88849904133115, 78839108002847, 119954455717840, 137477345350376, 116946903067188,
	} :: { number },

	-- Emparejamiento
	MinPlayers = 2,
	MaxPlayers = 10,
	QueueWait = 60, -- segundos desde que entra el primer participante
	Countdown = 6, -- espera en la sala antes de cargar el mapa (la cuenta 3-2-1 es dentro del mapa)
	ColorReturnAt = 3, -- segundo en que empieza a volver el color
	MaxPartySize = 5,

	-- Bots: rellenan la partida hasta FillTo participantes cuando no hay suficientes jugadores.
	-- Dificultad: "Facil" | "Normal" | "Dificil" | "Experto" (ver BotManager).
	Bots = { Enabled = true, FillTo = 6, Difficulty = "Normal", QueueWait = 20, VsBotAccuracy = 0.55 }, -- VsBotAccuracy: puntería entre bots (frena que se "farmeen" entre ellos)

	-- Carga y presentación
	MapLoadTimeout = 20, -- espera máxima a que los clientes confirmen la carga
	IntroDuration = 10, -- sobrevuelo + cuenta 3-2-1-INICIAR con los jugadores ya en el mapa
	IntroFlyover = 5.5, -- segundos de sobrevuelo cinematográfico antes de la cuenta

	-- Partida
	MatchDuration = 360, -- 6 minutos (rondas cortas: más partidas por sesión)
	VictoryDuration = 7,
	ResultsDuration = 18,
	RespawnDelay = 3,
	SpawnProtection = 2, -- termina antes si el jugador dispara
	ReconnectGrace = 90, -- segundos para recuperar el progreso si se reconecta al mismo servidor
	NearWinOffset = 0, -- 0 = avisar al llegar al último nivel

	-- Retroceso de nivel por contacto
	DemoteEnabled = true,
	DemotePairCooldown = 15, -- un mismo atacante no puede volver a hacer retroceder a la misma víctima en este tiempo
	MeleeRange = 6.5,
	MeleeCooldown = 0.75, -- cuchillo: un tajo cada 0,75 s (el servidor lo valida)
	KnifeModel = "Cuchillos", -- modelo que se usa para el cuchillo equipable
	MeleeDamage = 100,
	MeleeConeDot = 0.55,
	SuicideDemotes = false,
	-- asistencias (25 % o más de la vida de quien murió en los últimos 5 s): cada AssistsPerLevel suben
	-- un arma; nunca dan la victoria (el último nivel exige una baja)
	AssistWindow = 5,
	AssistFraction = 0.25,
	AssistsPerLevel = 2,
	-- que nadie se rinda (prompt 10)
	LeaderKillXP = 0.5, -- matar al líder: +50 % de la XP de una baja
	NemesisKills = 3, -- quien te eliminó 3 veces es tu némesis
	NemesisHealth = 25, -- vengarte del némesis: +25 de vida temporal
	NemesisHealthTime = 15,
	NemesisRespawnCut = 1, -- y tu siguiente reaparición llega 1 s antes
	SpawnKillWindow = 3, -- matar a quien apareció hace menos de 3 s no sube arma
	FarmWindow = 60, -- dos jugadores que se matan entre sí más de 4 veces en 60 s: dejan de contar
	FarmMax = 4,
	GoldenPingInterval = 30, -- quien lleva el cuchillo (último nivel) aparece en el radar de todos cada 30 s
	GoldenDoubleJump = 42, -- velocidad vertical del doble salto con el cuchillo

	-- Personaje
	MaxHealth = 100,
	HealthRegenDelay = 5,
	HealthRegenPerSecond = 25,
	WalkSpeed = 16,
	SprintSpeed = 22,
	AimWalkMultiplier = 0.7,
	JumpHeight = 7.2,
	AccelTime = 0.18, -- tiempo de aceleración arcade
	SlideTime = 0.6, -- deslizamiento: agacharse mientras se esprinta
	SlideCooldown = 1.2,
	SlideBoost = 1.3, -- velocidad inicial del deslizamiento respecto al esprint
	OutOfBoundsGrace = 3,
	AllowThirdPerson = false,

	-- Rachas y anuncios
	MultiKillWindow = 4, -- segundos entre bajas para doble / múltiple
	StreakAnnounce = { 5, 10, 15 },
	LevelMilestones = { 5, 10, 15 },

	-- Radar de actividad
	RadarEnabled = true,
	RadarSweepInterval = 30, -- barrido global periódico
	RadarSweepDuration = 3,
	ShotRevealTime = 2.5, -- quien dispara aparece en el radar este tiempo

	-- Asistencia de apuntado (solo táctil y mando, para equilibrar con el ratón)
	AimAssist = {
		Enabled = true,
		ConeDegrees = 7,
		Strength = 0.28,
		MaxDistance = 220,
	},

	-- Puntuación (independiente del progreso)
	Score = { Kill = 100, Headshot = 25, Melee = 150, FirstBlood = 50, MultiKill = 50, Revenge = 50, Assist = 40, LeaderKill = 50, Nemesis = 50, Win = 500 },

	-- Progresión de cuenta
	-- Evento de fin de semana: doble XP de sábado 00:00 a domingo 23:59 (hora de Chile, UTC−3).
	-- La decide el servidor (Rules.XPMultiplier); los clientes solo ven el atributo "DoubleXP".
	WeekendXP = { Enabled = true, Mult = 2, UtcOffsetHours = -3 },
	XP = { Match = 100, Completed = 150, Kill = 25, Win = 500, PlaceBonus = { 300, 200, 100 } },
	Credits = { Match = 20, Win = 100, PerKill = 2 },
	-- Prestigio: al llegar a este nivel de cuenta se puede reiniciar la XP (conserva desbloqueos)
	PrestigeLevel = 50,
	PrestigeMax = 10,
	-- Racha de días jugados: premio = día (máx. MaxDays) × valor
	Streak = { XP = 100, Credits = 15, MaxDays = 7 },
	-- Amigo referido (GetJoinData().ReferredByPlayerId): una sola vez por cuenta invitada.
	-- El que invita cobra si está en el mismo servidor, hasta MaxReferrals amigos distintos.
	Referral = { NewXP = 300, NewCredits = 100, InviterCredits = 150, MaxReferrals = 20 },

	-- Guardado
	DataStoreName = "GunGameProfiles",
	DataVersion = 1,
	AutosaveInterval = 90,
	SessionLockTimeout = 180,
	-- Antitrampas por puntaje (AntiExploitManager). La sospecha baja sola con el tiempo; ninguna
	-- detección aislada llega a expulsar. BanEnabled empieza apagado hasta revisar el registro.
	AntiCheat = {
		Decay = 0.05, -- puntos que se pierden por segundo
		LogAt = 15, -- se guarda en el DataStore de registro
		KickAt = 80,
		BanEnabled = false,
		BanAfterKicks = 3, -- expulsiones dentro de la ventana para pasar a BanAsync
		KickWindowDays = 7,
		BanHours = 24,
		AirSeconds = 3,
		HeadStreak = 12, -- impactos seguidos en la cabeza a más de 25 studs
		HoneypotWeight = 25,
	},
}

-- Nivel de cuenta: XP necesaria para pasar del nivel n al n+1
function GameConfig.XPForLevel(n: number): number
	return 500 + 150 * (n - 1)
end

return GameConfig
