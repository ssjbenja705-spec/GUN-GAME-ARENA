--!strict
-- RealWeaponsData: armas con modelo y texturas reales (BlendSwap, CC0 / CC-BY; ver CREDITS.md).
-- Cada entrada sustituye al modelo del nivel indicado. Coordenadas en studs, relativas a la mano
-- (Grip en el origen, cañón hacia -Z, arriba +Y), igual que los demás modelos de arma.
--   Model   id del modelo FBX subido (contiene una MeshPart)
--   Maps    calcomanías de las texturas (Color / Normal / Metal / Rough), se resuelven a imágenes
--   Size    tamaño de la malla · Rot giro de la malla (grados X, Y, Z) · Offset centro de la malla
--   Muzzle  boca del cañón · Fore apoyo de la otra mano · SightY altura de la mira

export type Def = {
	Source: string,
	Model: number,
	Maps: { Color: number?, Normal: number?, Metal: number?, Rough: number? },
	Size: { number },
	Rot: { number },
	Offset: { number },
	Muzzle: { number },
	Fore: { number },
	SightY: number,
}

local Data: { [string]: Def } = {
	-- nivel 1: pistola (Beretta M9 · MazenYasser · CC-BY)
	Chispa = {
		Source = "Beretta",
		Model = 110284763058489,
		Maps = { Color = 106719651731904, Normal = 124986116604389, Rough = 96402399474112 },
		Size = { 0.193, 0.837, 1.25 },
		Rot = { 0, 180, 0 },
		Offset = { 0, 0.156, -0.406 },
		Muzzle = { 0, 0.366, -0.969 },
		Fore = { 0, 0.05, -0.3 },
		SightY = 0.47,
	},
	-- nivel 2: subfusil (Game-Ready MP5 · fakeblenderman · CC-BY)
	Avispa = {
		Source = "MP5",
		Model = 125253793008330,
		Maps = { Color = 112608513279667, Normal = 107858209455421, Metal = 93147480307718, Rough = 120706798338720 },
		Size = { 0.216, 0.948, 2.4 },
		Rot = { 0, 0, 0 },
		Offset = { 0, 0.15, -0.24 },
		Muzzle = { 0, 0.39, -1.38 },
		Fore = { 0, 0.225, -0.84 },
		SightY = 0.54,
	},
	-- nivel 3: fusil de asalto (Weathered AKM · LonesomeDucky · CC0)
	Rafaga = {
		Source = "AKM",
		Model = 84042126780377,
		Maps = { Color = 77662735865962, Normal = 112769574653368, Metal = 80191491926968, Rough = 112982978182515 },
		Size = { 0.183, 0.929, 3.3 },
		Rot = { 0, 0, 0 },
		Offset = { 0, 0.04, -0.64 },
		Muzzle = { 0, 0.33, -2.21 },
		Fore = { 0, 0.29, -1.3 },
		SightY = 0.47,
	},
	-- nivel final: cuchillos dobles (Combat Knife · 5thElement · CC0)
	Cuchillos = {
		Source = "CuchilloCombate",
		Model = 123976065703110,
		Maps = { Color = 115511632166619, Normal = 104821343360470, Metal = 122522957219393, Rough = 100150686055553 },
		Size = { 0.258, 0.083, 1.4 },
		Rot = { 0, 180, 90 },
		Offset = { 0, 0, -0.385 },
		Muzzle = { 0, 0, -1.05 },
		Fore = { 0, 0, -0.2 },
		SightY = 0,
	},
}

-- Repuesto: Hunting Knife · kananav · CC0 (modelo 136096618132700; texturas en GameConfig si se usa)

return Data
