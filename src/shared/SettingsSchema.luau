--!strict
-- SettingsSchema: definición única de los ajustes del jugador. El cliente construye el menú con
-- ella y el servidor la usa para validar lo que se guarda (nunca se confía en el valor recibido).

export type Setting = {
	Key: string,
	Label: string,
	Section: string,
	Kind: "number" | "bool" | "enum" | "key",
	Default: any,
	Min: number?,
	Max: number?,
	Step: number?,
	Options: { string }?,
}

local List: { Setting } = {
	-- Cámara
	{ Key = "SensX", Label = "Sensibilidad horizontal", Section = "CÁMARA", Kind = "number", Default = 1, Min = 0.1, Max = 3, Step = 0.05 },
	{ Key = "SensY", Label = "Sensibilidad vertical", Section = "CÁMARA", Kind = "number", Default = 1, Min = 0.1, Max = 3, Step = 0.05 },
	{ Key = "AimSens", Label = "Sensibilidad al apuntar", Section = "CÁMARA", Kind = "number", Default = 0.7, Min = 0.2, Max = 1.5, Step = 0.05 },
	{ Key = "TouchSens", Label = "Sensibilidad táctil", Section = "CÁMARA", Kind = "number", Default = 1, Min = 0.3, Max = 3, Step = 0.05 },
	{ Key = "Fov", Label = "Campo de visión", Section = "CÁMARA", Kind = "number", Default = 80, Min = 70, Max = 100, Step = 1 },
	{ Key = "InvertY", Label = "Invertir eje vertical", Section = "CÁMARA", Kind = "bool", Default = false },
	{ Key = "AimAssist", Label = "Asistencia de apuntado (táctil/mando)", Section = "CÁMARA", Kind = "bool", Default = true },
	-- Audio
	{ Key = "Master", Label = "Volumen general", Section = "AUDIO", Kind = "number", Default = 0.9, Min = 0, Max = 1, Step = 0.05 },
	{ Key = "Music", Label = "Música", Section = "AUDIO", Kind = "number", Default = 0.6, Min = 0, Max = 1, Step = 0.05 },
	{ Key = "Ambient", Label = "Ambiente", Section = "AUDIO", Kind = "number", Default = 0.7, Min = 0, Max = 1, Step = 0.05 },
	{ Key = "SFX", Label = "Efectos", Section = "AUDIO", Kind = "number", Default = 0.9, Min = 0, Max = 1, Step = 0.05 },
	{ Key = "UI", Label = "Interfaz", Section = "AUDIO", Kind = "number", Default = 0.7, Min = 0, Max = 1, Step = 0.05 },
	{ Key = "Voice", Label = "Presentador", Section = "AUDIO", Kind = "number", Default = 1, Min = 0, Max = 1, Step = 0.05 },
	-- Gráficos
	{ Key = "Quality", Label = "Calidad de efectos", Section = "GRÁFICOS", Kind = "enum", Default = "Alta", Options = { "Baja", "Media", "Alta" } },
	{ Key = "LowPerf", Label = "Modo de bajo rendimiento", Section = "GRÁFICOS", Kind = "bool", Default = false },
	{ Key = "Shadows", Label = "Sombras", Section = "GRÁFICOS", Kind = "bool", Default = true },
	{ Key = "AmbientFx", Label = "Detalles ambientales", Section = "GRÁFICOS", Kind = "bool", Default = true },
	-- Interfaz
	{ Key = "HudScale", Label = "Escala del HUD", Section = "INTERFAZ", Kind = "number", Default = 1, Min = 0.75, Max = 1.3, Step = 0.05 },
	{ Key = "HudOpacity", Label = "Opacidad del HUD", Section = "INTERFAZ", Kind = "number", Default = 1, Min = 0.3, Max = 1, Step = 0.05 },
	{ Key = "BoardSide", Label = "Posición de la clasificación", Section = "INTERFAZ", Kind = "enum", Default = "Izquierda", Options = { "Izquierda", "Derecha" } },
	{ Key = "Crosshair", Label = "Color de la mira", Section = "INTERFAZ", Kind = "enum", Default = "Blanco", Options = { "Blanco", "Verde", "Amarillo", "Cian", "Rosa" } },
	{ Key = "CrosshairStyle", Label = "Estilo de la mira", Section = "INTERFAZ", Kind = "enum", Default = "Según arma", Options = { "Según arma", "Cruz", "Punto", "Círculo", "Anillo y punto", "Diamante" } },
	{ Key = "TouchScale", Label = "Tamaño de botones táctiles", Section = "INTERFAZ", Kind = "number", Default = 1, Min = 0.7, Max = 1.4, Step = 0.05 },
	{ Key = "TouchOpacity", Label = "Opacidad de botones táctiles", Section = "INTERFAZ", Kind = "number", Default = 0.85, Min = 0.3, Max = 1, Step = 0.05 },
	{ Key = "LeftHanded", Label = "Controles táctiles para zurdos", Section = "INTERFAZ", Kind = "bool", Default = false },
	-- Accesibilidad
	{ Key = "TextScale", Label = "Tamaño de textos", Section = "ACCESIBILIDAD", Kind = "number", Default = 1, Min = 0.85, Max = 1.35, Step = 0.05 },
	{ Key = "HighContrast", Label = "Alto contraste", Section = "ACCESIBILIDAD", Kind = "bool", Default = false },
	{ Key = "ColorBlind", Label = "Modo daltonismo", Section = "ACCESIBILIDAD", Kind = "enum", Default = "None", Options = { "None", "Deuteranopia", "Protanopia", "Tritanopia" } },
	{ Key = "ReducedMotion", Label = "Reducir movimiento de cámara", Section = "ACCESIBILIDAD", Kind = "bool", Default = false },
	{ Key = "Subtitles", Label = "Subtítulos del presentador", Section = "ACCESIBILIDAD", Kind = "bool", Default = true },
	{ Key = "SoundCues", Label = "Indicadores visuales de sonidos", Section = "ACCESIBILIDAD", Kind = "bool", Default = false },
	-- Controles (PC)
	{ Key = "KeyReload", Label = "Recargar", Section = "CONTROLES", Kind = "key", Default = "R" },
	{ Key = "KeyMelee", Label = "Cuchillo (sacar / guardar)", Section = "CONTROLES", Kind = "key", Default = "V" },
	{ Key = "KeySprint", Label = "Correr", Section = "CONTROLES", Kind = "key", Default = "LeftShift" },
	{ Key = "KeyBoard", Label = "Marcador", Section = "CONTROLES", Kind = "key", Default = "Tab" },
	{ Key = "KeyPause", Label = "Pausa", Section = "CONTROLES", Kind = "key", Default = "P" },
	{ Key = "KeyCrouch", Label = "Agacharse", Section = "CONTROLES", Kind = "key", Default = "C" },
	{ Key = "KeyView", Label = "Cambiar vista", Section = "CONTROLES", Kind = "key", Default = "T" },
}

local ByKey: { [string]: Setting } = {}
for _, s in List do
	ByKey[s.Key] = s
end

local Schema = { List = List, ByKey = ByKey, Sections = { "CÁMARA", "AUDIO", "GRÁFICOS", "INTERFAZ", "ACCESIBILIDAD", "CONTROLES" } }

function Schema.Defaults(): { [string]: any }
	local t = {}
	for _, s in List do
		t[s.Key] = s.Default
	end
	return t
end

-- Devuelve un valor válido o nil si el valor no es aceptable
function Schema.Clean(key: string, value: any): any
	local s = ByKey[key]
	if not s then
		return nil
	end
	if s.Kind == "number" then
		if type(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then
			return nil
		end
		return math.clamp(value, s.Min :: number, s.Max :: number)
	elseif s.Kind == "bool" then
		return if type(value) == "boolean" then value else nil
	elseif s.Kind == "enum" then
		if type(value) ~= "string" then
			return nil
		end
		for _, o in s.Options :: { string } do
			if o == value then
				return value
			end
		end
		return nil
	elseif s.Kind == "key" then
		if type(value) ~= "string" or #value > 32 then
			return nil
		end
		local ok, kc = pcall(function()
			return (Enum.KeyCode :: any)[value]
		end)
		return if ok and kc then value else nil
	end
	return nil
end

function Schema.Sanitize(t: any): { [string]: any }
	local out = Schema.Defaults()
	if type(t) == "table" then
		for k, v in t do
			if type(k) == "string" then
				local cv = Schema.Clean(k, v)
				if cv ~= nil then
					out[k] = cv
				end
			end
		end
	end
	return out
end

return Schema
