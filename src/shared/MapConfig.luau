--!strict
-- MapConfig: metadatos de los mapas. La geometría vive en ServerStorage.Maps.<Id> (generada con Blender).
-- Para añadir un mapa: crearlo en assets/blender/maps/, reconstruir y añadir aquí su entrada.

export type MapInfo = {
	Id: string,
	Name: string,
	Subtitle: string,
	Desc: string,
	Accent: Color3,
	Ambient: string, -- clave de AudioConfig
	Size: string,
	Tips: { string },
	-- zonas con nombre para la navegación del minimapa: rectángulos { nombre, x0, z0, x1, z1 } en
	-- coordenadas de Roblox (X, Z); gana la primera que contiene al jugador
	Zones: { { any } }?,
	Desat: number?, -- 0..1: cuánto se apagan los colores del mapa al cargarlo (aspecto realista)
	Lighting: {
		ClockTime: number,
		Brightness: number,
		Ambient: Color3,
		OutdoorAmbient: Color3,
		FogColor: Color3,
		FogEnd: number,
		Density: number, -- Atmosphere
		Haze: number,
		AtmoColor: Color3,
		Exposure: number,
		Bloom: number?,
		Tint: Color3?,
		Contrast: number?,
		Saturation: number?,
		Specular: number?,
		-- identidad ambiental (opcionales)
		Decay: Color3?, -- color de la atmósfera lejana (por defecto FogColor)
		Glare: number?,
		Offset: number?,
		DiffuseScale: number?,
		SunRays: number?, -- intensidad de los rayos de sol (0 = sin rayos)
		Clouds: { Cover: number, Density: number, Color: Color3 }?,
		-- luz clave cálida y rebote frío (guía de iluminación: clave, relleno y contorno)
		KeyTint: Color3?, -- Lighting.ColorShift_Top
		Bounce: Color3?, -- Lighting.ColorShift_Bottom
		Latitude: number?, -- Lighting.GeographicLatitude: sol inclinado, no cenital
		Depth: number?, -- desenfoque solo a gran distancia (0 = nada); se apaga en calidad baja
		Particles: string?, -- partículas ambientales del cliente: "Sea" | "Dust"
	},
}

local Maps: { MapInfo } = {
	{
		Id = "MareaNegra",
		Name = "MAREA NEGRA",
		Subtitle = "Yate privado · Mar abierto",
		Desc = "Un mega yate de lujo al atardecer. Piscina de popa con escalera iluminada, salón interior, pasillos bajo voladizo, salón superior, puente de mando y sala de máquinas.",
		Accent = Color3.fromRGB(64, 170, 255),
		Ambient = "AmbOcean",
		Size = "Grande",
		Tips = { "La sala de máquinas conecta proa y popa por debajo.", "El puente tiene dos escaleras exteriores: vigila ambas.", "El vestíbulo comunica las tres cubiertas.", "Caer al mar elimina sin dar progreso a nadie." },
		-- tarde luminosa y marítima: cielo azul con nubes, mar azul profundo, luz cálida suave
		Lighting = { ClockTime = 16.4, Brightness = 2.4, Ambient = Color3.fromRGB(80, 82, 90), OutdoorAmbient = Color3.fromRGB(135, 140, 150), FogColor = Color3.fromRGB(150, 180, 210), FogEnd = 3000, Density = 0.27, Haze = 0.9, AtmoColor = Color3.fromRGB(200, 215, 232), Decay = Color3.fromRGB(120, 140, 165), Glare = 0, Offset = 0.1, Exposure = 0.05, Bloom = 0.35, Tint = Color3.fromRGB(255, 250, 244), Contrast = 0.08, Saturation = 0.08, Specular = 0.75, DiffuseScale = 0.7, SunRays = 0.05, KeyTint = Color3.fromRGB(255, 214, 172), Bounce = Color3.fromRGB(70, 92, 122), Latitude = 35, Clouds = { Cover = 0.55, Density = 0.6, Color = Color3.fromRGB(255, 255, 255) }, Depth = 0.08, Particles = "Sea" },
	},
	{
		Id = "Prueba59",
		Name = "PRUEBA 59",
		Subtitle = "Barrio de pruebas · Amanecer en el desierto",
		Desc = "Un barrio de ensayo en un valle árido: cuatro casas amuebladas (dos de dos plantas) enfrentadas sobre una calle en U con autobús averiado, camión de mudanzas, garajes abiertos, patios traseros vallados y un puesto de observación de hormigón.",
		Accent = Color3.fromRGB(255, 150, 60),
		Ambient = "AmbDesert",
		Size = "Mediano",
		Zones = {
			{ "CASA OESTE", -52, -26, -26, 8 }, { "CASA PEQUEÑA OESTE", -50, -86, -26, -58 }, { "CASA ESTE", 26, -26, 52, 8 },
			{ "CASA PEQUEÑA ESTE", 26, 40, 50, 68 }, { "GARAJE OESTE", -42, 34, -26, 48 }, { "GARAJE ESTE", 26, -52, 42, -38 },
			{ "PUESTO DE OBSERVACIÓN", -12, 90, 12, 110 }, { "ROTONDA", -24, -84, 24, -36 }, { "CALLE", -18, -60, 18, 112 },
			{ "PATIO OESTE", -98, -98, -50, 98 }, { "PATIO ESTE", 50, -98, 98, 98 }, { "JARDINES", -98, -112, 98, 98 },
		},
		Tips = { "Las ventanas de la segunda planta dominan toda la calle.", "Los garajes abiertos unen el jardín delantero con el trasero.", "El autobús y el camión son la única cobertura en el centro.", "Rodea por los patios traseros para flanquear." },
		-- primera hora de la mañana: sol bajo y cálido, calima del desierto
		Lighting = { ClockTime = 8.2, Brightness = 2.2, Ambient = Color3.fromRGB(90, 84, 78), OutdoorAmbient = Color3.fromRGB(150, 140, 128), FogColor = Color3.fromRGB(220, 196, 165), FogEnd = 800, Density = 0.36, Haze = 2.2, AtmoColor = Color3.fromRGB(235, 210, 180), Decay = Color3.fromRGB(170, 130, 100), Glare = 0.1, Offset = 0.1, Exposure = -0.05, Bloom = 0.25, Tint = Color3.fromRGB(255, 244, 228), Contrast = 0.1, Saturation = -0.08, Specular = 0.35, SunRays = 0.08, KeyTint = Color3.fromRGB(255, 202, 150), Bounce = Color3.fromRGB(118, 90, 62), Latitude = 25, Clouds = { Cover = 0.35, Density = 0.45, Color = Color3.fromRGB(255, 236, 214) }, Depth = 0.08, Particles = "Dust" },
	},
	{
		Id = "Frontera",
		Name = "FRONTERA",
		Subtitle = "Pueblo industrial · Estación de carga",
		Desc = "Un pueblo industrial partido por un patio ferroviario: tres vías con vagones cisterna y de carga, andén cubierto, pasarela sobre las vías, pórtico grúa, almacén de ladrillo con entreplanta, depósito de agua, contenedores y una calle con hotel, tiendas, gasolinera y taller.",
		Accent = Color3.fromRGB(120, 170, 140),
		Ambient = "AmbTown",
		Size = "Muy grande",
		Zones = {
			{ "ALMACÉN 3", -80, -96, -16, -34 }, { "OFICINA DE CARGAS", 2, -70, 32, -39 }, { "DEPÓSITO DE AGUA", 48, -90, 72, -66 },
			{ "CONTENEDORES", 74, -104, 140, -28 }, { "PASARELA", -104, -66, -96, 66 }, { "ANDÉN", -70, -13, 40, 3 },
			{ "ESTACIÓN", -40, 32, 0, 46 }, { "VÍAS", -160, -30, 160, 30 }, { "HOTEL LA RAYA", -152, 82, -118, 112 },
			{ "GASOLINERA", -10, 78, 50, 112 }, { "TALLER", 66, 84, 110, 112 }, { "CALLE MAYOR", -160, 44, 160, 82 },
			{ "PATIO NORTE", -160, -112, 160, -30 }, { "PUEBLO", -160, 30, 160, 118 },
		},
		Tips = { "Los huecos entre vagones son los únicos pasos a nivel: vigílalos.", "La pasarela domina las tres vías, pero queda al descubierto.", "La entreplanta del almacén controla el muelle de carga.", "Sube a la azotea del taller por su escalera exterior." },
		-- cielo cubierto gris verdoso, niebla húmeda y colores apagados (como las referencias)
		Lighting = { ClockTime = 14.6, Brightness = 1.5, Ambient = Color3.fromRGB(86, 92, 88), OutdoorAmbient = Color3.fromRGB(140, 148, 142), FogColor = Color3.fromRGB(162, 172, 165), FogEnd = 650, Density = 0.42, Haze = 2.8, AtmoColor = Color3.fromRGB(188, 198, 190), Decay = Color3.fromRGB(118, 128, 122), Glare = 0, Offset = 0.05, Exposure = 0.05, Bloom = 0.2, Tint = Color3.fromRGB(232, 242, 234), Contrast = 0.14, Saturation = -0.18, Specular = 0.3, DiffuseScale = 0.85, SunRays = 0.02, KeyTint = Color3.fromRGB(236, 234, 224), Bounce = Color3.fromRGB(58, 70, 66), Latitude = 40, Clouds = { Cover = 0.88, Density = 0.8, Color = Color3.fromRGB(196, 202, 198) }, Depth = 0.1, Particles = "Dust" },
	},
	{
		Id = "Mirador",
		Name = "MIRADOR",
		Subtitle = "Pueblo de montaña · Tres carriles",
		Desc = "Un pueblo de montaña compacto alrededor de una plaza con fuente y torre del reloj. Calle alta estrecha al norte, mercado en la plaza y una terraza elevada sobre el valle al sur; el café, el hostal y la escalinata conectan los tres carriles.",
		Accent = Color3.fromRGB(214, 112, 72),
		Ambient = "AmbTown",
		Size = "Pequeño",
		Zones = {
			{ "TORRE DEL RELOJ", -7, -40, 7, -26 }, { "CAFÉ DEL RELOJ", -74, -42, -22, -24 }, { "FARMACIA", 22, -42, 74, -24 },
			{ "HOSTAL ALBA", -74, 24, -16, 42 }, { "TALLER", 16, 24, 74, 42 }, { "GLORIETA", -9, 51, 9, 69 },
			{ "ESCALINATA", -12, 22, 12, 44 }, { "ACCESO OESTE", -108, -62, -88, 44 }, { "ACCESO ESTE", 88, -62, 108, 44 },
			{ "MIRADOR", -108, 44, 108, 76 }, { "CALLE ALTA", -108, -62, 108, -43 }, { "PLAZA", -30, -22, 30, 22 },
			{ "MERCADO", -108, -24, 108, 24 },
		},
		Tips = { "La planta alta del hostal sale directa a la terraza del mirador.", "El lavadero corta la calle alta: rodéalo por cualquiera de los dos lados.", "La glorieta cubre el centro del mirador; se llega por la escalinata y por los accesos.", "Las ventanas del café vigilan a la vez la plaza y la calle alta." },
		-- tarde de montaña: sol cálido desde el sur (cruza los carriles), relleno azul frío y aire limpio
		Lighting = { ClockTime = 14.8, Brightness = 2.0, Ambient = Color3.fromRGB(78, 82, 96), OutdoorAmbient = Color3.fromRGB(128, 134, 150), FogColor = Color3.fromRGB(176, 190, 210), FogEnd = 1400, Density = 0.3, Haze = 1.4, AtmoColor = Color3.fromRGB(205, 214, 230), Decay = Color3.fromRGB(150, 128, 118), Glare = 0.15, Offset = 0.15, Exposure = 0, Bloom = 0.3, Tint = Color3.fromRGB(255, 248, 240), Contrast = 0.1, Saturation = 0.02, Specular = 0.4, DiffuseScale = 0.6, SunRays = 0.06, KeyTint = Color3.fromRGB(255, 196, 140), Bounce = Color3.fromRGB(60, 78, 110), Latitude = 50, Clouds = { Cover = 0.5, Density = 0.55, Color = Color3.fromRGB(255, 240, 228) }, Depth = 0.06 },
	},
}

local ById: { [string]: MapInfo } = {}
for _, m in Maps do
	ById[m.Id] = m
end

return {
	List = Maps,
	ById = ById,
}
