--!strict
-- TouchLayout: distribución de los botones táctiles (la usa InputController y la comprueban los tests).
-- Medidas en puntos para una pantalla de REF_H puntos de alto (teléfono horizontal); el cliente las
-- escala con la altura real (más grande en tabletas, sin bajar de 0,85 en teléfonos pequeños).
--   side: lado de la pantalla ("R"/"L"; se invierte en modo zurdo)
--   dx:   distancia del centro del botón a ese borde
--   y:    negativo = desde abajo, positivo = desde arriba
--   size: diámetro; icon = celda de la hoja de iconos 4 x 3
-- Grupo alrededor de DISPARAR abajo a la derecha; la munición va arriba a la derecha (AMMO_W x AMMO_H).

export type Button = {
	name: string,
	side: string,
	dx: number,
	y: number,
	size: number,
	icon: number,
	accent: boolean?,
	toggle: boolean?,
	label: string?,
}

local TouchLayout = {}

TouchLayout.REF_H = 400
-- zona reservada ARRIBA a la derecha para la tarjeta de munición (como en las referencias)
TouchLayout.AMMO_W = 240
TouchLayout.AMMO_H = 75
-- franja izquierda reservada al joystick nativo (desde abajo)
TouchLayout.STICK_H = 200

-- Grupo compacto en la esquina inferior derecha alrededor de DISPARAR (74): APUNTAR encima a su
-- izquierda, SALTAR arriba en el borde, CUCHILLO a la izquierda, RECARGAR debajo y CORRER / ABAJO en la esquina.
-- Nada pasa del 40 % del ancho: el centro (mira y enemigos) queda libre. Tabla y Menú, pequeños,
-- junto al minimapa. Un solo botón de disparo (el segundo, a la izquierda, tapaba la vista).
TouchLayout.Buttons = {
	{ name = "Fire", side = "R", dx = 100, y = -118, size = 74, icon = 0, accent = true, label = "Disparar" },
	{ name = "Aim", side = "R", dx = 180, y = -188, size = 48, icon = 1, toggle = true, label = "Apuntar" },
	{ name = "Jump", side = "R", dx = 40, y = -200, size = 42, icon = 6, label = "Saltar" },
	{ name = "Reload", side = "R", dx = 168, y = -60, size = 42, icon = 2, label = "Recargar" },
	{ name = "Melee", side = "R", dx = 226, y = -118, size = 42, icon = 3, toggle = true, label = "Cuchillo" },
	{ name = "Crouch", side = "R", dx = 36, y = -40, size = 40, icon = 5, toggle = true, label = "Abajo" },
	{ name = "Sprint", side = "R", dx = 100, y = -30, size = 40, icon = 4, toggle = true, label = "Correr" },
	{ name = "Board", side = "L", dx = 165, y = 92, size = 34, icon = 7, label = "Tabla" },
	{ name = "Pause", side = "L", dx = 165, y = 134, size = 34, icon = 8, label = "Menú" },
} :: { Button }

-- Factor de escala para una pantalla de w x h puntos. Limitado también por el ancho (referencia
-- 16:9) para que en tabletas 4:3 el grupo no ocupe media pantalla; 0,85–1,8.
function TouchLayout.Scale(w: number, h: number): number
	return math.clamp(math.min(h / TouchLayout.REF_H, w / (TouchLayout.REF_H * 16 / 9)), 0.85, 1.8)
end

return TouchLayout
