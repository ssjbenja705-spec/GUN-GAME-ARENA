--!strict
-- AmbienceController: detalles ambientales locales de cada mapa. El servidor decide la identidad
-- (Lighting: atributo "Particles", GGSunRays, GGDepth, Terrain.GGClouds); este dispositivo solo
-- decide cuánto mostrar según sus ajustes:
--   · "Detalles ambientales" (AmbientFx) apaga partículas y nubes.
--   · Calidad baja / bajo rendimiento: sin partículas, sin nubes, sin rayos ni profundidad.
--   · Calidad media: la mitad de partículas y sin profundidad.
-- Las partículas salen de una caja invisible que sigue a la cámara: cuestan lo mismo en todo el mapa.

local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local State = require(script.Parent.State)

local Ambience = {}

local SMOKE = "rbxasset://textures/particles/smoke_main.dds"

type Preset = { Color: ColorSequence, Rate: number, Size: NumberSequence, Transparency: NumberSequence, Speed: NumberRange, Drift: Vector3, Life: NumberRange, Light: number, Box: Vector3, Low: number }

-- "Sea": motas de brisa salina que cruzan el yate; "Dust": polvo cálido suspendido al sol
local PRESETS: { [string]: Preset } = {
	Sea = {
		Color = ColorSequence.new(Color3.fromRGB(235, 245, 255)),
		Rate = 26,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.05), NumberSequenceKeypoint.new(0.5, 0.12), NumberSequenceKeypoint.new(1, 0.05) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.25, 0.55), NumberSequenceKeypoint.new(0.75, 0.6), NumberSequenceKeypoint.new(1, 1) }),
		Speed = NumberRange.new(0.5, 1.5),
		Drift = Vector3.new(3.5, -0.2, 1.2),
		Life = NumberRange.new(5, 8),
		Light = 0.35,
		Box = Vector3.new(90, 30, 90),
		Low = -2,
	},
	Dust = {
		Color = ColorSequence.new(Color3.fromRGB(255, 226, 180)),
		Rate = 22,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.04), NumberSequenceKeypoint.new(0.5, 0.1), NumberSequenceKeypoint.new(1, 0.04) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.5), NumberSequenceKeypoint.new(0.7, 0.55), NumberSequenceKeypoint.new(1, 1) }),
		Speed = NumberRange.new(0.2, 0.8),
		Drift = Vector3.new(1.2, 0.15, 0.6),
		Life = NumberRange.new(6, 10),
		Light = 0.25,
		Box = Vector3.new(80, 24, 80),
		Low = -60,
	},
}

local box: Part? = nil
local emitter: ParticleEmitter? = nil
local current: string? = nil
local conn: RBXScriptConnection? = nil

-- si el dispositivo va lento (menos de ~28 FPS de media durante 8 s en un mapa) se bajan los
-- efectos solo en este dispositivo, sin cambiar los ajustes guardados del jugador
local autoLow = false

local function level(): string
	local s = State.Settings
	if s.LowPerf or s.Quality == "Baja" or autoLow then
		return "Baja"
	end
	return s.Quality or "Alta"
end

local function clear()
	if conn then
		conn:Disconnect()
		conn = nil
	end
	if box then
		box:Destroy()
		box = nil
		emitter = nil
	end
	current = nil
end

local function build(kind: string, preset: Preset)
	clear()
	local p = Instance.new("Part")
	p.Name = "GGAmbience"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = 1
	p.Size = preset.Box
	local e = Instance.new("ParticleEmitter")
	e.Texture = SMOKE
	e.Color = preset.Color
	e.Size = preset.Size
	e.Transparency = preset.Transparency
	e.Speed = preset.Speed
	e.Lifetime = preset.Life
	e.Drag = 0
	e.SpreadAngle = Vector2.new(180, 180)
	e.LightEmission = preset.Light
	e.LightInfluence = 1
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-20, 20)
	e.Shape = Enum.ParticleEmitterShape.Box
	e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	e.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	e.EmissionDirection = Enum.NormalId.Top
	e.Parent = p
	-- la deriva del viento se aplica moviendo las partículas con aceleración constante muy suave
	e.Acceleration = preset.Drift * 0.15
	p.Parent = workspace:FindFirstChild("EffectsContainer") or workspace
	box, emitter, current = p, e, kind
	-- seguir a la cámara a 10 Hz (suficiente: las partículas viven en el mundo, no en la caja)
	local acc = 0
	conn = RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.1 then
			return
		end
		acc = 0
		local cam = workspace.CurrentCamera
		if cam and box then
			local pos = cam.CFrame.Position
			box.CFrame = CFrame.new(pos.X, math.max(pos.Y, preset.Low + preset.Box.Y / 2), pos.Z)
		end
	end)
end

-- aplica los ajustes de este dispositivo a lo que mandó el servidor
local function refresh()
	local lv = level()
	local ambient = State.Settings.AmbientFx ~= false
	local inMap = Lighting:GetAttribute("MapId") ~= nil
	-- rayos de sol y profundidad: solo en calidad alta/media (profundidad solo alta)
	local rays = Lighting:FindFirstChild("GGSunRays") :: SunRaysEffect?
	if rays then
		rays.Enabled = inMap and lv ~= "Baja" and rays.Intensity > 0
	end
	local depth = Lighting:FindFirstChild("GGDepth") :: DepthOfFieldEffect?
	if depth then
		depth.Enabled = false -- sin profundidad de campo en partida: emborrona a los rivales lejanos
	end
	local clouds = workspace.Terrain:FindFirstChild("GGClouds") :: Clouds?
	if clouds then
		clouds.Enabled = inMap and ambient and lv ~= "Baja"
	end
	-- objetos detallados (Props) y luces interiores del mapa: en calidad baja sin sombras proyectadas;
	-- las luces conservan su valor de diseño (atributo GGShadowsDefault) en media/alta
	local holder = workspace:FindFirstChild("ActiveMap")
	local map = holder and holder:FindFirstChildOfClass("Model")
	if map then
		local shadows = lv ~= "Baja" and State.Settings.Shadows ~= false
		local props = map:FindFirstChild("Props")
		if props then
			for _, p in props:GetChildren() do
				if p:IsA("BasePart") and (string.sub(p.Name, -5) == "_Main" or string.sub(p.Name, -6) == "_Paint") then
					p.CastShadow = shadows
				end
			end
		end
		local lights = map:FindFirstChild("Lights")
		if lights then
			for _, l in lights:GetDescendants() do
				if l:IsA("Light") then
					local def = l:GetAttribute("GGShadowsDefault")
					if def == nil then
						def = l.Shadows
						l:SetAttribute("GGShadowsDefault", def)
					end
					l.Shadows = def == true and shadows
				end
			end
		end
	end
	-- partículas
	local kind = Lighting:GetAttribute("Particles")
	local preset = type(kind) == "string" and PRESETS[kind] or nil
	if not (inMap and ambient and lv ~= "Baja" and preset) then
		clear()
		return
	end
	if current ~= kind or not box then
		build(kind :: string, preset :: Preset)
	end
	if emitter then
		emitter.Rate = preset.Rate * (if lv == "Media" then 0.5 else 1)
	end
end

function Ambience.Refresh()
	-- el servidor cambia propiedades y atributos en el mismo paso: esperar a que todo llegue
	task.defer(refresh)
	task.delay(0.5, refresh)
end

function Ambience.Start()
	State.SettingsChanged:Connect(Ambience.Refresh)
	Lighting:GetAttributeChangedSignal("MapId"):Connect(Ambience.Refresh)
	Lighting:GetAttributeChangedSignal("Particles"):Connect(Ambience.Refresh)
	Lighting.ChildAdded:Connect(function(c)
		if c.Name == "GGSunRays" or c.Name == "GGDepth" then
			Ambience.Refresh()
		end
	end)
	workspace.Terrain.ChildAdded:Connect(function(c)
		if c.Name == "GGClouds" then
			Ambience.Refresh()
		end
	end)
	-- el modelo del mapa llega por partes después de MapId: volver a aplicar cuando aparezca
	task.spawn(function()
		local holder = workspace:WaitForChild("ActiveMap")
		holder.ChildAdded:Connect(function()
			task.delay(2, refresh)
			task.delay(8, refresh)
		end)
	end)
	Ambience.Refresh()
	-- vigilancia de rendimiento
	local frames, elapsed = 0, 0
	RunService.Heartbeat:Connect(function(dt)
		if autoLow or Lighting:GetAttribute("MapId") == nil then
			frames, elapsed = 0, 0
			return
		end
		frames += 1
		elapsed += dt
		if elapsed >= 8 then
			local fps = frames / elapsed
			frames, elapsed = 0, 0
			if fps < 28 then
				autoLow = true
				Lighting.GlobalShadows = false
				Ambience.Refresh()
			end
		end
	end)
end

return Ambience
