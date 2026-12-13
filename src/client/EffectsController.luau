-- EffectsController: efectos visuales ligeros y con vida limitada (reutilizados desde un pool):
-- trazadoras, destellos, impactos, haz de energía, pulsos, proyectiles arcade y su estallido de
-- confeti, eliminaciones estilizadas (sin violencia gráfica), aparición, cambio de nivel y la
-- corrección de color de la cuenta regresiva. Respeta la calidad y el modo de bajo rendimiento.

local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("GunGame"):WaitForChild("Shared")
local WeaponConfig = require(Shared.WeaponConfig)
local State = require(script.Parent.State)
local Audio = require(script.Parent.AudioController)
local Chars = require(script.Parent.Chars)

local Effects = {}
Effects.Cam = nil :: any -- se asigna desde Main (evita dependencia circular)
Effects.LevelFlash = State.Signal.new()

local player = Players.LocalPlayer
local SPARK = "rbxasset://textures/particles/sparkles_main.dds"
local SQUARE = "rbxasset://textures/particles/SquareParticle.png"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"

local pool: { Part } = {}
local cc: ColorCorrectionEffect
local blur: BlurEffect

local function container(): Instance
	return workspace:FindFirstChild("EffectsContainer") or workspace
end

local function quality(): number
	local s = State.Settings
	if s.LowPerf or s.Quality == "Baja" then
		return 0.35
	elseif s.Quality == "Media" then
		return 0.7
	end
	return 1
end

local function getPart(): Part
	local p = table.remove(pool)
	if not p then
		p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Material = Enum.Material.Neon
	end
	p.Transparency = 0
	p.Shape = Enum.PartType.Block
	p.Parent = container()
	return p
end

local function release(p: Part, after: number)
	task.delay(after, function()
		p.Parent = nil
		if #pool < 80 then
			table.insert(pool, p)
		else
			p:Destroy()
		end
	end)
end

local function burst(pos: Vector3, color: Color3, count: number, speed: number, tex: string?, size: number?, life: number?)
	local n = math.floor(count * quality())
	if n <= 0 then
		return
	end
	local a = Instance.new("Attachment")
	a.WorldPosition = pos
	a.Parent = workspace.Terrain
	local e = Instance.new("ParticleEmitter")
	e.Texture = tex or SPARK
	e.Color = ColorSequence.new(color)
	e.LightEmission = 0.8
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size or 0.4), NumberSequenceKeypoint.new(1, 0) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) })
	e.Lifetime = NumberRange.new((life or 0.4) * 0.6, life or 0.4)
	e.Speed = NumberRange.new(speed * 0.5, speed)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-200, 200)
	e.Drag = 4
	e.Enabled = false
	e.Parent = a
	e:Emit(n)
	Debris:AddItem(a, (life or 0.4) + 0.2)
end

function Effects.Tracer(def: any, from: Vector3, to: Vector3, mine: boolean)
	if def.Tracer == "none" then
		return
	end
	local dist = (to - from).Magnitude
	if dist < 1 then
		return
	end
	local width = if def.Tracer == "thick" then 0.12 elseif def.Tracer == "beam" then 0.28 else 0.07
	local p = getPart()
	p.Color = def.Color
	p.Size = Vector3.new(width, width, dist)
	p.CFrame = CFrame.lookAt((from + to) / 2, to)
	p.Transparency = if mine then 0.2 else 0.35
	local life = if def.Tracer == "beam" then 0.22 else 0.07
	TweenService:Create(p, TweenInfo.new(life), { Transparency = 1, Size = Vector3.new(width * 0.2, width * 0.2, dist) }):Play()
	release(p, life + 0.02)
end

function Effects.MuzzleFlash(cf: CFrame, def: any)
	if def.Mode == "final" or def.Mode == "knives" then
		return
	end
	local p = getPart()
	p.Color = def.Color
	p.Size = Vector3.new(0.35, 0.35, 0.6)
	p.CFrame = cf * CFrame.new(0, 0, -0.25) * CFrame.Angles(0, 0, math.random() * math.pi)
	p.Transparency = 0.15
	local light = p:FindFirstChildOfClass("PointLight") or Instance.new("PointLight")
	light.Color = def.Color
	light.Range = 10
	light.Brightness = 3 * quality()
	light.Enabled = quality() > 0.5
	light.Parent = p
	TweenService:Create(p, TweenInfo.new(0.05), { Transparency = 1 }):Play()
	task.delay(0.05, function()
		light.Enabled = false
	end)
	release(p, 0.07)
	-- "casquillos" estilizados: fragmentos de luz que saltan del costado
	if quality() >= 0.7 and def.Mode ~= "beam" and def.Mode ~= "charge" and def.Mode ~= "projectile" then
		burst((cf * CFrame.new(0.15, 0.05, 0.6)).Position, def.Color:Lerp(Color3.new(1, 1, 1), 0.5), 1, 8, SQUARE, 0.08, 0.35)
	end
end

-- tono del impacto según la superficie (metal agudo, madera y tierra graves)
local IMPACT_PITCH: { [Enum.Material]: number } = {
	[Enum.Material.Metal] = 1.3,
	[Enum.Material.CorrodedMetal] = 1.2,
	[Enum.Material.DiamondPlate] = 1.3,
	[Enum.Material.Glass] = 1.45,
	[Enum.Material.Wood] = 0.82,
	[Enum.Material.WoodPlanks] = 0.82,
	[Enum.Material.Grass] = 0.7,
	[Enum.Material.Ground] = 0.7,
	[Enum.Material.Sand] = 0.68,
	[Enum.Material.Fabric] = 0.75,
}

function Effects.Impact(pos: Vector3, normal: Vector3, color: Color3, onCharacter: boolean, mat: Enum.Material?)
	if not onCharacter then
		-- el acierto en personajes lo confirma el servidor (sonido del HUD); aquí solo superficies
		local soft = mat == Enum.Material.Grass or mat == Enum.Material.Ground or mat == Enum.Material.Sand
		Audio.PlayAt("Impact", pos, if mat then IMPACT_PITCH[mat] or 1 else 1, if soft then 0.6 else 1)
	end
	if onCharacter then
		burst(pos, Color3.fromRGB(255, 255, 255), 6, 10, SPARK, 0.3, 0.25)
	else
		burst(pos + normal * 0.1, color, 5, 12, SPARK, 0.25, 0.3)
		if quality() >= 0.7 then
			burst(pos + normal * 0.2, Color3.fromRGB(180, 180, 180), 2, 3, SMOKE, 0.8, 0.6)
		end
	end
end

function Effects.Pulse(pos: Vector3, dir: Vector3, color: Color3)
	local p = getPart()
	p.Shape = Enum.PartType.Ball
	p.Color = color
	p.Size = Vector3.new(1, 1, 1)
	p.CFrame = CFrame.new(pos + dir * 2)
	p.Transparency = 0.2
	TweenService:Create(p, TweenInfo.new(0.25, Enum.EasingStyle.Quad), { Size = Vector3.new(9, 9, 9), Transparency = 1, CFrame = CFrame.new(pos + dir * 7) }):Play()
	release(p, 0.27)
	burst(pos + dir * 4, color, 18, 25, SPARK, 0.5, 0.35)
end

-- trazo de luz del ataque con cuchillos (arco breve, sin efectos de daño)
function Effects.Slash(pos: Vector3, dir: Vector3, side: number)
	local cam = workspace.CurrentCamera
	local base = CFrame.lookAt(pos, pos + dir) * CFrame.Angles(0, 0, math.rad(35 * side))
	for i = 0, 4 do
		local p = getPart()
		p.Color = Color3.fromRGB(255, 235, 170)
		p.Size = Vector3.new(0.05, 0.05, 0.9)
		p.CFrame = base * CFrame.Angles(0, math.rad((i - 2) * 14 * side), 0) * CFrame.new(0, 0, -0.4)
		p.Transparency = 0.25 + i * 0.1
		TweenService:Create(p, TweenInfo.new(0.16), { Transparency = 1 }):Play()
		release(p, 0.18)
	end
	local _ = cam
end

function Effects.Explosion(pos: Vector3, radius: number, color: Color3)
	local p = getPart()
	p.Shape = Enum.PartType.Ball
	p.Color = color
	p.Size = Vector3.new(1, 1, 1)
	p.CFrame = CFrame.new(pos)
	p.Transparency = 0.1
	TweenService:Create(p, TweenInfo.new(0.35, Enum.EasingStyle.Quad), { Size = Vector3.one * radius * 2, Transparency = 1 }):Play()
	release(p, 0.37)
	-- confeti multicolor en lugar de una explosión realista
	for _, c in { color, Color3.fromRGB(255, 230, 80), Color3.fromRGB(80, 200, 255), Color3.fromRGB(255, 255, 255) } do
		burst(pos, c, 10, radius * 3, SQUARE, 0.35, 0.9)
	end
	Audio.PlayAt("Explosion", pos)
	local cam = workspace.CurrentCamera
	local d = (cam.CFrame.Position - pos).Magnitude
	if Effects.Cam and d < radius * 4 then
		Effects.Cam.Shake(math.clamp(1 - d / (radius * 4), 0, 1) * 3)
	end
end

-- proyectil visual simulado localmente (el servidor decide el impacto real)
function Effects.Projectile(def: any, origin: Vector3, vel: Vector3, grav: number)
	local p = getPart()
	p.Shape = Enum.PartType.Ball
	p.Color = def.Color
	p.Size = Vector3.new(0.7, 0.7, 0.7)
	p.CFrame = CFrame.new(origin)
	local pos, v = origin, vel
	local t0 = os.clock()
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { container(), workspace.CurrentCamera }
	local conn
	conn = game:GetService("RunService").Heartbeat:Connect(function(dt)
		v -= Vector3.new(0, grav * dt, 0)
		local stepv = v * dt
		local r = workspace:Raycast(pos, stepv, params)
		if r or os.clock() - t0 > 5 then
			conn:Disconnect()
			release(p, 0)
			return
		end
		pos += stepv
		p.CFrame = CFrame.new(pos)
	end)
end

-- Eliminación: el cuerpo cae como ragdoll (servidor) y, antes de reaparecer, se desvanece con un
-- destello suave. Sin sangre ni desmembramiento.
function Effects.Eliminated(char: Model)
	local hrp = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hrp then
		return
	end
	burst(hrp.Position, Color3.fromRGB(255, 176, 32), 6, 4, SPARK, 0.4, 0.4)
	task.delay(1.9, function()
		if not char.Parent then
			return
		end
		local torso = (char:FindFirstChild("UpperTorso") or hrp) :: BasePart
		burst(torso.Position, Color3.fromRGB(255, 255, 255), 10, 6, SQUARE, 0.2, 0.7)
		for _, d in char:GetDescendants() do
			if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" then
				TweenService:Create(d, TweenInfo.new(0.9), { Transparency = 1 }):Play()
			elseif d:IsA("Decal") then
				TweenService:Create(d, TweenInfo.new(0.9), { Transparency = 1 }):Play()
			end
		end
	end)
end

function Effects.Spawned(char: Model)
	local hrp = char:WaitForChild("HumanoidRootPart", 3) :: BasePart?
	if hrp then
		burst(hrp.Position, Color3.fromRGB(120, 220, 255), 14, 6, SPARK, 0.5, 0.7)
	end
end

function Effects.LevelUpFlash(color: Color3)
	Effects.LevelFlash:Fire(color)
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if hrp then
		local ring = getPart()
		ring.Shape = Enum.PartType.Cylinder
		ring.Color = color
		ring.Size = Vector3.new(0.2, 2, 2)
		ring.CFrame = CFrame.new(hrp.Position - Vector3.new(0, 2.8, 0)) * CFrame.Angles(0, 0, math.rad(90))
		ring.Transparency = 0.2
		TweenService:Create(ring, TweenInfo.new(0.5), { Size = Vector3.new(0.2, 14, 14), Transparency = 1 }):Play()
		release(ring, 0.52)
	end
end

-- Cuenta regresiva: 0 = blanco y negro, 1 = color completo
local lastSat = 1
function Effects.SetSaturation(v: number, t: number?)
	if math.abs(v - lastSat) < 0.01 then
		return
	end
	lastSat = v
	TweenService:Create(cc, TweenInfo.new(t or 0.4), { Saturation = -1 + v, Contrast = 0.15 * (1 - v), Brightness = -0.05 * (1 - v) }):Play()
end

function Effects.SetBlur(size: number, t: number?)
	TweenService:Create(blur, TweenInfo.new(t or 0.4), { Size = size }):Play()
end

local function worldMuzzle(uid: number): Vector3?
	local char = Chars.ByUserId(uid)
	local w = char and char:FindFirstChild("WorldWeapon")
	local att = w and w:FindFirstChild("Muzzle", true) :: Attachment?
	return if att then att.WorldPosition else nil
end

local function onFx(e: any)
	local mine = e.u == player.UserId
	if e.t == "shot" and not mine then
		local def = WeaponConfig.Defs[e.w]
		if not def then
			return
		end
		local from = worldMuzzle(e.u) or e.o
		for i, to in e.e do
			Effects.Tracer(def, from, to, false)
			if i == 1 then
				-- bala ajena que golpea cerca: se oye el impacto (sensación de fuego de supresión)
				Audio.PlayAt("Impact", to, 1, 0.7, true)
			end
		end
		Audio.PlayAt("Fire_" .. def.Id, from, 1, 1, true)
	elseif e.t == "proj" then
		local def = WeaponConfig.Defs[e.w]
		if def then
			Effects.Projectile(def, if mine then e.o else (worldMuzzle(e.u) or e.o), e.v, e.g)
			if not mine then
				Audio.PlayAt("Fire_" .. def.Id, e.o, 1, 1, true)
			end
		end
	elseif e.t == "boom" then
		local def = WeaponConfig.Defs[e.w]
		Effects.Explosion(e.x, e.r, if def then def.Color else Color3.new(1, 0.5, 0))
	elseif e.t == "pulse" and not mine then
		Effects.Pulse(e.o, e.d, Color3.fromRGB(255, 215, 90))
		Audio.PlayAt("Fire_PulsoFinal", e.o, 1, 1, true)
	elseif e.t == "knife" and not mine then
		Effects.Slash(e.o + e.d * 2, e.d, 1)
		Audio.PlayAt("Melee", e.o, 1, 1, true)
	elseif e.t == "melee" and not mine then
		local ch = Chars.ByUserId(e.u)
		local hrp = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
		if hrp then
			Audio.PlayAt("Melee", hrp.Position)
		end
	elseif e.t == "reload" and not mine then
		local ch = Chars.ByUserId(e.u)
		local hrp = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
		if hrp then
			Audio.PlayAt("Reload", hrp.Position, 1, 0.6)
		end
	end
end

local function watchCharacter(p: Player?, char: Model)
	if p ~= player then
		task.spawn(Effects.Spawned, char)
	end
	local hum = char:WaitForChild("Humanoid", 5) :: Humanoid?
	if hum then
		hum.Died:Connect(function()
			Effects.Eliminated(char)
			local hrp = char:FindFirstChild("HumanoidRootPart") :: BasePart?
			if hrp then
				Audio.PlayAt("Death", hrp.Position)
			end
		end)
	end
end

function Effects.Start()
	cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "GGGrade"
	cc.Parent = Lighting
	-- poca vida (< 30): tinte rojo suave y menos color, se quita al curarse o morir
	local low = Instance.new("ColorCorrectionEffect")
	low.Name = "GGLowHP"
	low.Parent = Lighting
	local lowOn = false
	task.spawn(function()
		while true do
			task.wait(0.2)
			local hum = Players.LocalPlayer.Character and Players.LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
			local want = hum ~= nil and hum.Health > 0 and hum.Health < 30
			if want ~= lowOn then
				lowOn = want
				TweenService:Create(low, TweenInfo.new(0.35), {
					TintColor = if want then Color3.fromRGB(255, 175, 170) else Color3.new(1, 1, 1),
					Saturation = if want then -0.3 else 0,
				}):Play()
			end
		end
	end)
	blur = Instance.new("BlurEffect")
	blur.Name = "GGBlur"
	blur.Size = 0
	blur.Parent = Lighting
	State.Fx:Connect(onFx)
	for _, p in Players:GetPlayers() do
		if p.Character then
			task.spawn(watchCharacter, p, p.Character)
		end
		p.CharacterAdded:Connect(function(c)
			watchCharacter(p, c)
		end)
	end
	Players.PlayerAdded:Connect(function(p)
		p.CharacterAdded:Connect(function(c)
			watchCharacter(p, c)
		end)
	end)
	-- personajes de los bots (no son Players)
	Chars.OnBotCharacter(function(c)
		watchCharacter(nil, c)
	end)
	local function applyPerf()
		local low = State.Settings.LowPerf or State.Settings.Quality == "Baja"
		Lighting.GlobalShadows = State.Settings.Shadows and not State.Settings.LowPerf
		-- en bajo rendimiento se apaga el bloom SOLO en este dispositivo (cambio local)
		local bloom = Lighting:FindFirstChild("GGBloom") :: BloomEffect?
		if bloom then
			bloom.Enabled = not low
		end
	end
	State.SettingsChanged:Connect(applyPerf)
	Lighting.ChildAdded:Connect(function(c)
		if c.Name == "GGBloom" then
			task.defer(applyPerf)
		end
	end)
	-- primera vez en un teléfono o tableta: calidad media y sin sombras para mantener los FPS estables
	local UIS = game:GetService("UserInputService")
	local tuned = false
	State.ProfileChanged:Connect(function(p)
		if tuned or not p.Loaded then
			return
		end
		tuned = true
		if UIS.TouchEnabled and not UIS.KeyboardEnabled and p.Stats and p.Stats.Matches == 0 and State.Settings.Quality == "Alta" then
			State.SetSetting("Quality", "Media")
			State.SetSetting("Shadows", false)
		end
	end)
	applyPerf()
end

return Effects
