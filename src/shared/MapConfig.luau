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
		Lighting = { ClockTime = 16.4, Brightness = 2.4, Ambient = Color3.fromRGB(80, 82, 90), OutdoorAmbient = Color3.fromRGB(135, 140, 150), FogColor = Color3.fromRGB(150, 180, 210), FogEnd = 3000, Density = 0.27, Haze = 0.9, AtmoColor = Color3.fromRGB(200, 215, 232), Decay = Color3.fromRGB(120, 140, 165), Glare = 0, Offset = 0.1, Exposure = 0.05, Bloom = 0.35, Tint = Color3.fromRGB(255, 250, 244), Contrast = 0.08, Saturation = 0.08, Specular = 0.75, DiffuseScale = 0.7, SunRays = 0.05, Clouds = { Cover = 0.55, Density = 0.6, Color = Color3.fromRGB(255, 255, 255) }, Depth = 0.08, Particles = "Sea" },
	},
	{
		Id = "Prueba59",
		Name = "PRUEBA 59",
		Subtitle = "Barrio de exhibición · Desierto",
		Desc = "Un barrio modelo retrofuturista construido para una feria de la era atómica. Tres casas, plaza circular y torre de observación.",
		Accent = Color3.fromRGB(255, 150, 60),
		Ambient = "AmbDesert",
		Size = "Grande",
		Tips = { "Es el mapa más rápido: muévete sin parar.", "La torre central da altura, pero se ve desde todas partes.", "Los garajes conectan los jardines traseros." },
		Desat = 0.45,
		Lighting = { ClockTime = 10.6, Brightness = 2.1, Ambient = Color3.fromRGB(78, 76, 72), OutdoorAmbient = Color3.fromRGB(128, 124, 116), FogColor = Color3.fromRGB(196, 182, 160), FogEnd = 700, Density = 0.42, Haze = 2.6, AtmoColor = Color3.fromRGB(214, 200, 178), Exposure = -0.15, Bloom = 0.2, Tint = Color3.fromRGB(244, 240, 230), Contrast = 0.14, Saturation = -0.18, Specular = 0.4, SunRays = 0.06, Clouds = { Cover = 0.25, Density = 0.4, Color = Color3.fromRGB(255, 244, 230) }, Depth = 0.08, Particles = "Dust" },
	},
	{
		Id = "Frontera",
		Name = "FRONTERA",
		Subtitle = "Pueblo fronterizo · Atardecer",
		Desc = "Un pueblo polvoriento junto al paso fronterizo: calle principal, plaza con fuente, gasolinera, tiendas, callejones y almacén.",
		Accent = Color3.fromRGB(230, 90, 70),
		Ambient = "AmbTown",
		Size = "Muy grande",
		Tips = { "Los callejones rodean la calle principal.", "Las segundas plantas dominan la plaza; flanquea por los patios.", "El almacén es una ruta segura entre ambos extremos." },
		Desat = 0.35,
		Lighting = { ClockTime = 17.6, Brightness = 2.0, Ambient = Color3.fromRGB(80, 70, 68), OutdoorAmbient = Color3.fromRGB(125, 110, 102), FogColor = Color3.fromRGB(190, 150, 125), FogEnd = 850, Density = 0.4, Haze = 2.5, AtmoColor = Color3.fromRGB(220, 175, 145), Exposure = -0.05, Bloom = 0.2, Tint = Color3.fromRGB(250, 234, 220), Contrast = 0.16, Saturation = -0.12, Specular = 0.35, SunRays = 0.08, Clouds = { Cover = 0.45, Density = 0.5, Color = Color3.fromRGB(255, 214, 190) }, Depth = 0.08, Particles = "Dust" },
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
