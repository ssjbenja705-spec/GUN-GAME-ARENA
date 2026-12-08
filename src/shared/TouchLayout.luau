--!strict
-- TouchLayout: distribución de los botones táctiles (la usa InputController y la comprueban los tests).
-- Medidas en puntos para una pantalla de REF_H puntos de alto (teléfono horizontal); el cliente las
-- escala con la altura real (más grande en tabletas, sin bajar de 0,85 en teléfonos pequeños).
--   side: lado de la pantalla ("R"/"L"; se invierte en modo zurdo)
--   dx:   distancia del centro del botón a ese borde
--   y:    negativo = desde abajo, positivo = desde arriba
--   size: diámetro; icon = celda de la hoja de iconos 4 x 3
-- Grupo compacto alrededor de DISPARAR en la esquina inferior derecha, por encima del panel de
-- munición (AMMO_W x AMMO_H, abajo a la derecha); el resto del lado derecho queda libre para la cámara.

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
-- zona reservada abajo a la derecha para el panel de munición en táctil (puntos de REF_H)
TouchLayout.AMMO_W = 180
TouchLayout.AMMO_H = 58
-- franja izquierda reservada al joystick nativo (desde abajo)
TouchLayout.STICK_H = 200

TouchLayout.Buttons = {
	{ name = "Fire", side = "R", dx = 78, y = -112, size = 80, icon = 0, accent = true },
	{ name = "Aim", side = "R", dx = 78, y = -198, size = 58, icon = 1, toggle = true },
	{ name = "Reload", side = "R", dx = 162, y = -96, size = 48, icon = 2 },
	{ name = "Melee", side = "R", dx = 152, y = -174, size = 48, icon = 3 },
	{ name = "Jump", side = "R", dx = 238, y = -82, size = 56, icon = 6 },
	{ name = "Crouch", side = "R", dx = 230, y = -156, size = 46, icon = 5, toggle = true },
	{ name = "Fire2", side = "L", dx = 64, y = -250, size = 56, icon = 0, accent = true },
	{ name = "Sprint", side = "L", dx = 140, y = -262, size = 46, icon = 4, toggle = true },
	{ name = "Board", side = "R", dx = 112, y = 36, size = 40, icon = 7 },
	{ name = "Pause", side = "R", dx = 62, y = 36, size = 40, icon = 8 },
} :: { Button }

-- Factor de escala para una pantalla de w x h puntos. Limitado también por el ancho (referencia
-- 16:9) para que en tabletas 4:3 el grupo no ocupe media pantalla; 0,85–1,8.
function TouchLayout.Scale(w: number, h: number): number
	return math.clamp(math.min(h / TouchLayout.REF_H, w / (TouchLayout.REF_H * 16 / 9)), 0.85, 1.8)
end

return TouchLayout
