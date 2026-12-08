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
		Lighting = { ClockTime = 17.85, Brightness = 2.6, Ambient = Color3.fromRGB(82, 76, 78), OutdoorAmbient = Color3.fromRGB(140, 128, 128), FogColor = Color3.fromRGB(214, 160, 120), FogEnd = 1500, Density = 0.3, Haze = 1.8, AtmoColor = Color3.fromRGB(235, 190, 150), Exposure = 0.05, Bloom = 0.4, Tint = Color3.fromRGB(255, 240, 226), Contrast = 0.1, Saturation = 0.12, Specular = 0.75 },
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
		Lighting = { ClockTime = 14.2, Brightness = 2.8, Ambient = Color3.fromRGB(95, 85, 75), OutdoorAmbient = Color3.fromRGB(150, 135, 120), FogColor = Color3.fromRGB(235, 200, 160), FogEnd = 900, Density = 0.38, Haze = 2.2, AtmoColor = Color3.fromRGB(255, 220, 180), Exposure = -0.1, Bloom = 0.3, Tint = Color3.fromRGB(255, 246, 232), Contrast = 0.06, Saturation = 0.12, Specular = 0.4 },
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
		Lighting = { ClockTime = 18.3, Brightness = 2.2, Ambient = Color3.fromRGB(90, 70, 70), OutdoorAmbient = Color3.fromRGB(140, 110, 100), FogColor = Color3.fromRGB(220, 150, 110), FogEnd = 1100, Density = 0.35, Haze = 2.4, AtmoColor = Color3.fromRGB(255, 180, 140), Exposure = 0, Bloom = 0.25, Tint = Color3.fromRGB(255, 236, 222), Contrast = 0.12, Saturation = 0.04, Specular = 0.35 },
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
