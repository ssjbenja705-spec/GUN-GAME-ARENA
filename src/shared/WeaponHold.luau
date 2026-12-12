--!strict
-- WeaponHold: cómo se sujeta y se recarga CADA arma en primera persona (no una pose universal).
--   Hip    = { x, y, z, guiñada°, alabeo° } posición de la empuñadura respecto a la cámara sin apuntar
--   AdsZ   = distancia de la empuñadura a la cámara al apuntar (la altura sale de SightY del modelo)
--   Reload = estilo de recarga según el mecanismo REAL del modelo:
--            "mag" cargador · "shell" cartuchos uno a uno + corredera · "break" escopeta basculante
--            "revolver" tambor · "rocket" carga por la boca
--   Fix    = { pitch°, yaw°, roll° } corrección de orientación del modelo si viniera girado (normalmente 0)
--   Fore   = { x, y, z } apoyo de la mano izquierda (espacio del arma) si el del modelo no toca el arma
--   LeftGrip = "fist" la izquierda agarra una empuñadura delantera vertical (puño) en vez de la palma abierta
-- Las armas sin entrada usan el perfil de su clase (pistola / larga), calculado por longitud.

export type Hold = {
	Hip: { number }?,
	AdsZ: number?,
	Reload: string?,
	Fix: { number }?,
	Fore: { number }?,
	LeftGrip: string?,
}

local PISTOL: Hold = { Hip = { 0.3, -0.6, -0.72, 8, 0 }, AdsZ = -1.2, Reload = "mag" }
local LONG: Hold = { Hip = { 0.5, -0.66, -1.05, 3, -2 }, AdsZ = -1.15, Reload = "mag" }

local BY_ID: { [string]: Hold } = {
	-- escopetas
	Martillo = { Hip = { 0.48, -0.64, -1.0, 3, -2 }, AdsZ = -1.1, Reload = "shell" }, -- REM 870 (corredera)
	Rompeolas = { Hip = { 0.48, -0.64, -1.0, 3, -2 }, AdsZ = -1.1, Reload = "shell" },
	Bisonte = { Hip = { 0.46, -0.62, -0.95, 4, -2 }, AdsZ = -1.15, Reload = "break" }, -- recortada basculante
	-- revólveres
	Cobalto = { Hip = { 0.3, -0.6, -0.75, 8, 0 }, AdsZ = -1.25, Reload = "revolver" },
	Bengala = { Hip = { 0.3, -0.6, -0.75, 8, 0 }, AdsZ = -1.25, Reload = "revolver" },
	-- lanzacohetes al hombro, más alto y pegado
	-- al hombro el tubo queda casi a la altura del ojo y la palma abierta se veía de lado, con los dedos
	-- al aire: la izquierda agarra en puño la empuñadura delantera, justo bajo el tubo (fondo en y=0.12)
	Petardo = { Hip = { 0.55, -0.5, -0.7, 2, 0 }, AdsZ = -0.8, Reload = "rocket", Fore = { 0, 0.02, -0.85 }, LeftGrip = "fist" },
	-- fusiles largos de precisión: algo más atrás para que el cañón no ocupe media pantalla
	Halcon = { Hip = { 0.5, -0.68, -0.95, 3, -2 }, AdsZ = -1.05, Reload = "mag" },
	Lince = { Hip = { 0.5, -0.68, -0.98, 3, -2 }, AdsZ = -1.08, Reload = "mag" },
	Arpon = { Hip = { 0.5, -0.68, -0.95, 3, -2 }, AdsZ = -1.05, Reload = "mag" },
	-- ametralladora ligera: más baja por el peso
	Trueno = { Hip = { 0.52, -0.7, -1.02, 3, -3 }, AdsZ = -1.15, Reload = "mag" },
}

local WeaponHold = {}

function WeaponHold.For(id: string, length: number): Hold
	local base = if length < 1.25 then PISTOL else LONG
	local h = BY_ID[id]
	if not h then
		return base
	end
	return {
		Hip = h.Hip or base.Hip,
		AdsZ = h.AdsZ or base.AdsZ,
		Reload = h.Reload or base.Reload,
		Fix = h.Fix,
		Fore = h.Fore,
		LeftGrip = h.LeftGrip,
	}
end

WeaponHold.ById = BY_ID
return WeaponHold
