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

-- Distribución de las referencias: DISPARAR grande, APUNTAR arriba a su izquierda, SALTAR a su
-- derecha y RECARGAR / ABAJO / CORRER / CUCHILLO en arco por debajo. Botones oscuros con texto.
TouchLayout.Buttons = {
	{ name = "Fire", side = "R", dx = 150, y = -160, size = 92, icon = 0, accent = true, label = "Disparar" },
	{ name = "Aim", side = "R", dx = 232, y = -232, size = 54, icon = 1, toggle = true, label = "Apuntar" },
	{ name = "Jump", side = "R", dx = 62, y = -222, size = 50, icon = 6, label = "Saltar" },
	{ name = "Reload", side = "R", dx = 228, y = -112, size = 48, icon = 2, label = "Recargar" },
	{ name = "Crouch", side = "R", dx = 168, y = -56, size = 46, icon = 5, toggle = true, label = "Abajo" },
	{ name = "Sprint", side = "R", dx = 240, y = -46, size = 44, icon = 4, toggle = true, label = "Correr" },
	{ name = "Melee", side = "R", dx = 294, y = -88, size = 46, icon = 3, label = "Cuchillo" },
	{ name = "Fire2", side = "L", dx = 250, y = -150, size = 52, icon = 0, accent = true, label = "Disparar" },
	{ name = "Board", side = "L", dx = 165, y = 92, size = 40, icon = 7, label = "Tabla" },
	{ name = "Pause", side = "L", dx = 165, y = 140, size = 40, icon = 8, label = "Menú" },
} :: { Button }

-- Factor de escala para una pantalla de w x h puntos. Limitado también por el ancho (referencia
-- 16:9) para que en tabletas 4:3 el grupo no ocupe media pantalla; 0,85–1,8.
function TouchLayout.Scale(w: number, h: number): number
	return math.clamp(math.min(h / TouchLayout.REF_H, w / (TouchLayout.REF_H * 16 / 9)), 0.85, 1.8)
end

return TouchLayout
