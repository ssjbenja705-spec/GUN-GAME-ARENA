--!strict
-- WeaponConfig: los 20 niveles de equipamiento ficticio y el ORDEN de la progresión.
-- Para reordenar niveles basta con cambiar la lista `Order`. Para añadir equipamiento: crear su
-- entrada en `Defs`, su modelo (assets/blender/build_weapons.py) y añadir su Id a `Order`.
-- Ubicación: ReplicatedStorage.GunGame.Shared.WeaponConfig

export type Mode = "semi" | "auto" | "burst" | "pellet" | "charge" | "beam" | "projectile" | "final" | "knives"

export type Weapon = {
	Id: string,
	Name: string,
	Category: string,
	Mode: Mode,
	Damage: number,
	HeadMult: number,
	FireRate: number, -- disparos por segundo (en ráfaga: ráfagas por segundo)
	Burst: number?,
	BurstRate: number?,
	Pellets: number?,
	Spread: number, -- grados de dispersión en cadera
	AimSpread: number,
	Range: number,
	Mag: number,
	Reload: number,
	ChargeTime: number?,
	Pierce: boolean?,
	ProjectileSpeed: number?,
	ProjectileGravity: number?,
	SplashRadius: number?,
	Recoil: number,
	AimFov: number,
	MoveMult: number,
	Color: Color3,
	Crosshair: string, -- cross | dot | circle | bracket | ring | diamond | chevron
	Tracer: string, -- line | thick | beam | bolt | none
	Desc: string,
}

local function c(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local Defs: { [string]: Weapon } = {
	Chispa = { Id = "Chispa", Name = "CHISPA P-1", Category = "Ligero", Mode = "semi", Damage = 34, HeadMult = 1.6, FireRate = 6, Spread = 1.6, AimSpread = 0.4, Range = 260, Mag = 12, Reload = 1.3, Recoil = 0.8, AimFov = 62, MoveMult = 1.05, Color = c(255, 196, 64), Crosshair = "cross", Tracer = "line", Desc = "Compacta y fiable. Tres impactos y listo." },
	Rafaga = { Id = "Rafaga", Name = "RÁFAGA K-3", Category = "Ráfagas", Mode = "burst", Damage = 27, HeadMult = 1.5, FireRate = 2.6, Burst = 3, BurstRate = 14, Spread = 1.4, AimSpread = 0.35, Range = 320, Mag = 24, Reload = 1.8, Recoil = 0.9, AimFov = 58, MoveMult = 1, Color = c(90, 200, 255), Crosshair = "bracket", Tracer = "line", Desc = "Tres disparos por pulsación. Recompensa la puntería." },
	Avispa = { Id = "Avispa", Name = "AVISPA SMG", Category = "Automático", Mode = "auto", Damage = 20, HeadMult = 1.4, FireRate = 12, Spread = 2.6, AimSpread = 1.0, Range = 200, Mag = 32, Reload = 1.6, Recoil = 0.55, AimFov = 62, MoveMult = 1.06, Color = c(255, 222, 0), Crosshair = "circle", Tracer = "line", Desc = "Zumba a corta distancia. Ideal para pasillos." },
	Martillo = { Id = "Martillo", Name = "MARTILLO C-8", Category = "Corto alcance", Mode = "pellet", Damage = 14, HeadMult = 1.2, FireRate = 1.3, Pellets = 8, Spread = 6.5, AimSpread = 4.5, Range = 70, Mag = 6, Reload = 2.2, Recoil = 2.4, AimFov = 64, MoveMult = 1, Color = c(255, 110, 60), Crosshair = "ring", Tracer = "line", Desc = "Una pared de perdigones arcade. Acércate." },
	Lince = { Id = "Lince", Name = "LINCE DMR", Category = "Precisión", Mode = "semi", Damage = 55, HeadMult = 1.9, FireRate = 3, Spread = 2.2, AimSpread = 0.1, Range = 500, Mag = 10, Reload = 2, Recoil = 1.6, AimFov = 42, MoveMult = 0.95, Color = c(120, 255, 170), Crosshair = "dot", Tracer = "thick", Desc = "Semiautomático de largo alcance. Dos al cuerpo." },
	Tornado = { Id = "Tornado", Name = "TORNADO AR", Category = "Automático", Mode = "auto", Damage = 24, HeadMult = 1.5, FireRate = 10, Spread = 1.8, AimSpread = 0.5, Range = 330, Mag = 30, Reload = 1.9, Recoil = 0.7, AimFov = 56, MoveMult = 1, Color = c(70, 160, 255), Crosshair = "cross", Tracer = "line", Desc = "Equilibrado en todas las distancias." },
	Prisma = { Id = "Prisma", Name = "PRISMA E-2", Category = "Energía", Mode = "charge", Damage = 100, HeadMult = 1, FireRate = 1.1, ChargeTime = 0.55, Pierce = true, Spread = 1.2, AimSpread = 0, Range = 420, Mag = 5, Reload = 2.1, Recoil = 1.8, AimFov = 48, MoveMult = 0.95, Color = c(200, 90, 255), Crosshair = "diamond", Tracer = "beam", Desc = "Mantén para cargar y suelta. Atraviesa objetivos." },
	Colibri = { Id = "Colibri", Name = "COLIBRÍ MP", Category = "Ligero", Mode = "auto", Damage = 16, HeadMult = 1.4, FireRate = 15, Spread = 3, AimSpread = 1.3, Range = 170, Mag = 28, Reload = 1.3, Recoil = 0.45, AimFov = 64, MoveMult = 1.08, Color = c(255, 120, 200), Crosshair = "circle", Tracer = "line", Desc = "Ligerísima y rapidísima. Poco alcance." },
	Bisonte = { Id = "Bisonte", Name = "BISONTE D-2", Category = "Corto alcance", Mode = "pellet", Damage = 16, HeadMult = 1.2, FireRate = 2.4, Pellets = 9, Spread = 7.5, AimSpread = 5.5, Range = 55, Mag = 2, Reload = 1.9, Recoil = 3, AimFov = 64, MoveMult = 1.02, Color = c(200, 140, 70), Crosshair = "ring", Tracer = "line", Desc = "Dos cargas devastadoras antes de recargar." },
	Trueno = { Id = "Trueno", Name = "TRUENO LMG", Category = "Automático", Mode = "auto", Damage = 22, HeadMult = 1.4, FireRate = 11, Spread = 2.4, AimSpread = 0.8, Range = 320, Mag = 75, Reload = 3.4, Recoil = 0.65, AimFov = 56, MoveMult = 0.88, Color = c(255, 170, 40), Crosshair = "bracket", Tracer = "thick", Desc = "Mucha capacidad, recarga lenta. Controla zonas." },
	Halcon = { Id = "Halcon", Name = "HALCÓN XR", Category = "Precisión", Mode = "semi", Damage = 92, HeadMult = 1.5, FireRate = 1.25, Spread = 5, AimSpread = 0, Range = 700, Mag = 5, Reload = 2.6, Recoil = 3.2, AimFov = 26, MoveMult = 0.9, Color = c(80, 255, 230), Crosshair = "dot", Tracer = "thick", Desc = "Apunta para precisión total. A la cabeza es definitivo." },
	Pulsar = { Id = "Pulsar", Name = "PULSAR", Category = "Energía", Mode = "beam", Damage = 9, HeadMult = 1.2, FireRate = 20, Spread = 0.6, AimSpread = 0.3, Range = 120, Mag = 80, Reload = 2.2, Recoil = 0.15, AimFov = 58, MoveMult = 1, Color = c(0, 255, 160), Crosshair = "chevron", Tracer = "beam", Desc = "Haz continuo de corto alcance. Mantén el objetivo." },
	Petardo = { Id = "Petardo", Name = "PETARDO GL", Category = "Proyectiles arcade", Mode = "projectile", Damage = 110, HeadMult = 1, FireRate = 0.95, ProjectileSpeed = 140, ProjectileGravity = 40, SplashRadius = 11, Spread = 0.5, AimSpread = 0.2, Range = 400, Mag = 1, Reload = 1.6, Recoil = 3.5, AimFov = 60, MoveMult = 0.95, Color = c(255, 80, 80), Crosshair = "ring", Tracer = "none", Desc = "Lanza cargas en arco que estallan en confeti." },
	Tridente = { Id = "Tridente", Name = "TRIDENTE B-3", Category = "Ráfagas", Mode = "burst", Damage = 32, HeadMult = 1.5, FireRate = 2.2, Burst = 3, BurstRate = 11, Spread = 1.2, AimSpread = 0.25, Range = 380, Mag = 21, Reload = 2, Recoil = 1.2, AimFov = 50, MoveMult = 0.98, Color = c(60, 120, 255), Crosshair = "bracket", Tracer = "thick", Desc = "Ráfaga pesada. Una ráfaga completa basta." },
	Cobalto = { Id = "Cobalto", Name = "COBALTO .R", Category = "Ligero", Mode = "semi", Damage = 50, HeadMult = 1.7, FireRate = 2.4, Spread = 1.4, AimSpread = 0.2, Range = 300, Mag = 6, Reload = 2.4, Recoil = 2.4, AimFov = 56, MoveMult = 1.04, Color = c(80, 110, 220), Crosshair = "cross", Tracer = "thick", Desc = "Tambor pesado. Cada disparo cuenta." },
	Nebula = { Id = "Nebula", Name = "NÉBULA PX", Category = "Energía", Mode = "projectile", Damage = 38, HeadMult = 1, FireRate = 4.5, ProjectileSpeed = 200, ProjectileGravity = 0, SplashRadius = 4, Spread = 1, AimSpread = 0.4, Range = 300, Mag = 18, Reload = 1.9, Recoil = 0.9, AimFov = 58, MoveMult = 1, Color = c(255, 60, 220), Crosshair = "diamond", Tracer = "none", Desc = "Esferas de plasma lentas. Anticipa el movimiento." },
	Zumbido = { Id = "Zumbido", Name = "ZUMBIDO V", Category = "Automático", Mode = "auto", Damage = 19, HeadMult = 1.4, FireRate = 13, Spread = 2.2, AimSpread = 0.9, Range = 220, Mag = 36, Reload = 1.7, Recoil = 0.5, AimFov = 60, MoveMult = 1.05, Color = c(170, 255, 60), Crosshair = "circle", Tracer = "line", Desc = "Control sencillo y cadencia alta." },
	Arpon = { Id = "Arpon", Name = "ARPÓN RAIL", Category = "Precisión", Mode = "charge", Damage = 100, HeadMult = 1, FireRate = 0.9, ChargeTime = 0.8, Pierce = true, Spread = 3, AimSpread = 0, Range = 800, Mag = 3, Reload = 2.6, Recoil = 3.5, AimFov = 30, MoveMult = 0.9, Color = c(0, 220, 255), Crosshair = "dot", Tracer = "beam", Desc = "Carga larga, un impacto, atraviesa todo lo vivo." },
	Bengala = { Id = "Bengala", Name = "BENGALA S", Category = "Ligero", Mode = "semi", Damage = 40, HeadMult = 1.5, FireRate = 4, Spread = 2, AimSpread = 0.6, Range = 220, Mag = 8, Reload = 1.5, Recoil = 1.4, AimFov = 60, MoveMult = 1.06, Color = c(255, 140, 0), Crosshair = "chevron", Tracer = "thick", Desc = "La última arma de fuego. Precisión bajo presión." },
	PulsoFinal = { Id = "PulsoFinal", Name = "PULSO FINAL", Category = "Especial", Mode = "final", Damage = 100, HeadMult = 1, FireRate = 1.2, Spread = 0, AimSpread = 0, Range = 11, Mag = 1, Reload = 0, Recoil = 2.5, AimFov = 66, MoveMult = 1.1, Color = c(255, 215, 90), Crosshair = "ring", Tracer = "none", Desc = "Guantelete de impulso: solo a quemarropa." },
	Vibora = { Id = "Vibora", Name = "VÍBORA 9", Category = "Pistolas", Mode = "semi", Damage = 30, HeadMult = 1.7, FireRate = 6.5, Spread = 1.5, AimSpread = 0.35, Range = 240, Mag = 15, Reload = 1.2, Recoil = 0.7, AimFov = 62, MoveMult = 1.06, Color = c(120, 220, 120), Crosshair = "cross", Tracer = "line", Desc = "Pistola rápida y precisa. Gran cargador." },
	Mamba = { Id = "Mamba", Name = "MAMBA SMG", Category = "Subfusiles", Mode = "auto", Damage = 21, HeadMult = 1.4, FireRate = 12.5, Spread = 2.4, AimSpread = 0.9, Range = 210, Mag = 30, Reload = 1.5, Recoil = 0.55, AimFov = 62, MoveMult = 1.06, Color = c(255, 90, 160), Crosshair = "circle", Tracer = "line", Desc = "Subfusil compacto con buen control." },
	Centinela = { Id = "Centinela", Name = "CENTINELA R7", Category = "Rifles", Mode = "auto", Damage = 27, HeadMult = 1.5, FireRate = 8.5, Spread = 1.5, AimSpread = 0.35, Range = 380, Mag = 25, Reload = 2.1, Recoil = 0.85, AimFov = 52, MoveMult = 0.97, Color = c(200, 200, 90), Crosshair = "cross", Tracer = "thick", Desc = "Rifle de batalla: pega fuerte y llega lejos." },
	Rompeolas = { Id = "Rompeolas", Name = "ROMPEOLAS 12", Category = "Escopetas", Mode = "pellet", Damage = 13, HeadMult = 1.2, FireRate = 3, Pellets = 8, Spread = 5.5, AimSpread = 4, Range = 65, Mag = 8, Reload = 2.4, Recoil = 2, AimFov = 64, MoveMult = 1, Color = c(90, 200, 255), Crosshair = "ring", Tracer = "line", Desc = "Escopeta semiautomática de ritmo rápido." },
	Cuchillos = { Id = "Cuchillos", Name = "CUCHILLOS DOBLES", Category = "Desafío final", Mode = "knives", Damage = 100, HeadMult = 1, FireRate = 2, Spread = 0, AimSpread = 0, Range = 7.5, Mag = 1, Reload = 0, Recoil = 1.2, AimFov = 70, MoveMult = 1.12, Color = c(255, 215, 90), Crosshair = "dot", Tracer = "none", Desc = "Un ataque a cada mano. La baja te da la victoria y hace retroceder al rival." },
}

-- Orden de la progresión (25 niveles): alterna ritmos y dificultades. El último SIEMPRE son los cuchillos.
local Order = {
	"Chispa", "Avispa", "Rafaga", "Martillo", "Tornado",
	"Vibora", "Lince", "Colibri", "Prisma", "Bisonte",
	"Centinela", "Trueno", "Pulsar", "Mamba", "Halcon",
	"Zumbido", "Petardo", "Rompeolas", "Tridente", "Nebula",
	"Cobalto", "Arpon", "Bengala", "PulsoFinal", "Cuchillos",
}

local WeaponConfig = {
	Defs = Defs,
	Order = Order,
	Levels = {} :: { Weapon },
}

for i, id in Order do
	local def = Defs[id]
	assert(def, "WeaponConfig: falta la definición " .. id)
	WeaponConfig.Levels[i] = def
end

function WeaponConfig.Count(): number
	return #WeaponConfig.Levels
end

function WeaponConfig.Get(level: number): Weapon
	local n = #WeaponConfig.Levels
	return WeaponConfig.Levels[math.clamp(level, 1, n)]
end

-- Escalera activa (modo de partida, ver Ladders). El servidor la publica en el atributo "Ladder" de la
-- carpeta GunGame ("Id1,Id2,…"); servidor y clientes reconstruyen `Levels` igual. Una lista inválida
-- (Id desconocido o sin cuchillos al final) vuelve a la escalera clásica `Order`.
WeaponConfig.Changed = {} :: { () -> () }

function WeaponConfig.SetLadder(ids: { string }?): boolean
	local list: { Weapon }? = {}
	if ids then
		for _, id in ids do
			local def = Defs[id]
			if not def then
				list = nil
				break
			end
			table.insert(list :: { Weapon }, def)
		end
	end
	local ok = list ~= nil and #list >= 2 and list[#list].Mode == "knives"
	table.clear(WeaponConfig.Levels)
	if ok then
		for i, def in list :: { Weapon } do
			WeaponConfig.Levels[i] = def
		end
	else
		for i, id in Order do
			WeaponConfig.Levels[i] = Defs[id]
		end
	end
	for _, cb in WeaponConfig.Changed do
		pcall(cb)
	end
	return ok
end

function WeaponConfig.LadderIds(): { string }
	local out = {}
	for i, w in WeaponConfig.Levels do
		out[i] = w.Id
	end
	return out
end

if game then
	local folder = script.Parent.Parent
	local function apply()
		local s = folder:GetAttribute("Ladder")
		WeaponConfig.SetLadder(if type(s) == "string" and s ~= "" then string.split(s, ",") else nil)
	end
	folder:GetAttributeChangedSignal("Ladder"):Connect(apply)
	if folder:GetAttribute("Ladder") ~= nil then
		apply()
	end
end

-- Intervalo mínimo entre acciones de disparo (se usa en cliente y servidor)
function WeaponConfig.Interval(w: Weapon): number
	return 1 / w.FireRate
end

return WeaponConfig
