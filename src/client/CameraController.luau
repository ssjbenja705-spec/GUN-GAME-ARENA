-- CameraController: cámara propia (Scriptable) para todos los modos:
--   Menu (cinemática del escenario del menú), Intro (sobrevuelo del mapa), FPS (primera persona),
--   Death (mira al rival que te eliminó), Spectate (sigue a un participante).
-- En FPS: sensibilidad X/Y separadas, FOV configurable, retroceso con recuperación, balanceo,
-- inclinación lateral y vibración moderados (y casi nulos con "Reducir movimiento").

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("GunGame"):WaitForChild("Shared")
local GameConfig = require(Shared.GameConfig)
local State = require(script.Parent.State)

local Cam = {}
Cam.Mode = "Menu"
Cam.Aiming = false
Cam.AimFov = 55
Cam.Sprinting = false
Cam.Crouching = false
Cam.CustomCF = CFrame.new() -- modo "Custom": la cámara la controla una cinemática
local crouchBlend = 0
Cam.ThirdPerson = false
Cam.SpectateTarget = nil :: Player?
Cam.DeathFocus = nil :: Player?
Cam.InputType = "MouseKeyboard" -- MouseKeyboard | Touch | Gamepad

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local yaw, pitch = 0, 0
local recoilP, recoilY = 0, 0
local shake = 0
local bobT = 0
local tilt = 0
local fov = 80
local landDip = 0
local menuT = 0
local introT0 = 0
local smoothCF: CFrame? = nil

local function motionScale(): number
	return if State.Settings.ReducedMotion then 0.2 else 1
end

function Cam.AddLook(dxDeg: number, dyDeg: number)
	local s = State.Settings
	local aimMul = if Cam.Aiming then s.AimSens else 1
	local inv = if s.InvertY then -1 else 1
	yaw -= math.rad(dxDeg * s.SensX * aimMul)
	pitch = math.clamp(pitch - math.rad(dyDeg * s.SensY * aimMul * inv), math.rad(-85), math.rad(85))
end

function Cam.Kick(up: number, side: number)
	recoilP += math.rad(up)
	recoilY += math.rad(side)
end

function Cam.Shake(amount: number)
	shake = math.max(shake, amount * motionScale())
end

function Cam.Land(force: number)
	landDip = math.min(0.6, force) * motionScale()
end

function Cam.Look(): CFrame
	return camera.CFrame
end

function Cam.SetYawFromCharacter()
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if hrp then
		local _, y = hrp.CFrame:ToOrientation()
		yaw = y
		pitch = 0
	end
end

function Cam.SetMode(mode: string)
	Cam.Mode = mode
	camera.CameraType = Enum.CameraType.Scriptable
	smoothCF = nil
	if mode == "Intro" then
		introT0 = os.clock()
	elseif mode == "FPS" then
		Cam.SetYawFromCharacter()
	end
	Cam.UpdateMouse()
end

function Cam.UpdateMouse()
	local lock = Cam.Mode == "FPS" and not State.Paused and not State.BoardOpen and Cam.InputType == "MouseKeyboard"
	UserInputService.MouseBehavior = if lock then Enum.MouseBehavior.LockCenter else Enum.MouseBehavior.Default
	UserInputService.MouseIconEnabled = not lock
end

local function lobbyCF(dt: number): CFrame
	menuT += dt
	local stage = workspace:FindFirstChild("LobbyPresentation")
	local focus = stage and stage:FindFirstChild("Focus", true) :: BasePart?
	local center = if focus then focus.Position else Vector3.new(0, 5, 0)
	local r = 26
	local a = menuT * 0.06 * motionScale() + 0.6
	local pos = center + Vector3.new(math.cos(a) * r, 7 + math.sin(menuT * 0.2) * 1.2 * motionScale(), math.sin(a) * r)
	return CFrame.lookAt(pos, center + Vector3.new(0, 1.5, 0))
end

local function introCF(): CFrame
	local map = workspace:FindFirstChild("ActiveMap")
	local m = map and map:FindFirstChildOfClass("Model")
	local b = m and m:FindFirstChild("Bounds") :: BasePart?
	local center = if b then b.Position else Vector3.zero
	local size = if b then b.Size else Vector3.new(200, 50, 200)
	local t = math.clamp((os.clock() - introT0) / GameConfig.IntroFlyover, 0, 1)
	local e = 1 - (1 - t) ^ 2
	local r = math.max(size.X, size.Z) * (0.75 - 0.35 * e)
	local a = 0.8 + e * 1.3
	local pos = center + Vector3.new(math.cos(a) * r, size.Y * 0.4 + 60 * (1 - e) + 15, math.sin(a) * r)
	local cf = CFrame.lookAt(pos, center)
	-- últimos instantes: descender hacia los ojos del personaje
	local char = player.Character
	local head = char and char:FindFirstChild("Head") :: BasePart?
	if head and t > 0.75 then
		local k = (t - 0.75) / 0.25
		k = k * k * (3 - 2 * k)
		local eye = CFrame.new(head.Position + Vector3.new(0, 0.2, 0)) * head.CFrame.Rotation
		cf = cf:Lerp(eye, k)
	end
	return cf
end

local function hideCharacter(char: Model, hidden: boolean)
	for _, d in char:GetDescendants() do
		if d:IsA("BasePart") or d:IsA("Decal") then
			(d :: any).LocalTransparencyModifier = if hidden then 1 else 0
		end
	end
end

local function fpsCF(dt: number): CFrame?
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not char or not hrp or not hum then
		return nil
	end
	-- rotar el cuerpo con la cámara (el cliente tiene la propiedad de red de su personaje)
	hum.AutoRotate = false
	if hum.Health > 0 then
		hrp.CFrame = CFrame.new(hrp.Position) * CFrame.Angles(0, yaw, 0)
	end
	hideCharacter(char, not Cam.ThirdPerson)
	-- recuperación del retroceso
	local rec = math.min(1, dt * 9)
	local dp, dy = recoilP * rec, recoilY * rec
	recoilP -= dp
	recoilY -= dy
	pitch = math.clamp(pitch + dp * 0.35, math.rad(-85), math.rad(85))
	yaw += dy * 0.35
	-- balanceo al caminar
	local vel = hrp.AssemblyLinearVelocity
	local speed = Vector3.new(vel.X, 0, vel.Z).Magnitude
	local ms = motionScale()
	local grounded = hum.FloorMaterial ~= Enum.Material.Air
	if grounded and speed > 1 then
		bobT += dt * speed * 0.55
	end
	local bobAmt = math.min(speed / 22, 1) * (if Cam.Aiming then 0.15 else 1) * ms
	local bob = CFrame.new(math.sin(bobT) * 0.06 * bobAmt, math.abs(math.cos(bobT)) * 0.08 * bobAmt, 0)
	local localVel = hrp.CFrame:VectorToObjectSpace(vel)
	tilt += ((-localVel.X / 22) * math.rad(1.6) * ms - tilt) * math.min(1, dt * 8)
	landDip += (0 - landDip) * math.min(1, dt * 7)
	shake *= math.max(0, 1 - dt * 7)
	local sh = if shake > 0.001 then CFrame.Angles((math.random() - 0.5) * shake * 0.04, (math.random() - 0.5) * shake * 0.04, 0) else CFrame.identity
	crouchBlend += ((if Cam.Crouching then 1 else 0) - crouchBlend) * math.min(1, dt * 12)
	local eye = hrp.Position + Vector3.new(0, 1.55 - landDip - 1.25 * crouchBlend, 0)
	local rot = CFrame.Angles(0, yaw, 0) * CFrame.Angles(pitch + recoilP, recoilY, 0) * CFrame.Angles(0, 0, tilt)
	local cf = CFrame.new(eye) * rot * bob * sh
	if Cam.ThirdPerson then
		local params = RaycastParams.new()
		params.FilterDescendantsInstances = { char }
		params.FilterType = Enum.RaycastFilterType.Exclude
		local back = rot:VectorToWorldSpace(Vector3.new(2, 0.6, 8))
		local hit = workspace:Raycast(eye, back, params)
		local dist = if hit then (hit.Position - eye).Magnitude - 0.5 else back.Magnitude
		cf = CFrame.new(eye + back.Unit * dist) * rot
	end
	-- campo de visión
	local base = State.Settings.Fov or 80
	local target = base
	if Cam.Aiming then
		target = base * (Cam.AimFov / 70)
	elseif Cam.Sprinting and speed > 10 then
		target = base + 5 * ms
	end
	if os.clock() < ((Cam :: any).SlideUntil or 0) then
		target += 4 * ms -- impulso del deslizamiento
	end
	fov += (target - fov) * math.min(1, dt * 12)
	camera.FieldOfView = fov
	return cf
end

local function followCF(target: Player?, dt: number): CFrame?
	local char = target and target.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hrp then
		return nil
	end
	local look = hrp.CFrame.LookVector
	local pos = hrp.Position - look * 10 + Vector3.new(0, 5, 0)
	local cf = CFrame.lookAt(pos, hrp.Position + Vector3.new(0, 2, 0))
	smoothCF = if smoothCF then smoothCF:Lerp(cf, math.min(1, dt * 5)) else cf
	return smoothCF
end

local function deathCF(dt: number): CFrame?
	local char = player.Character
	local head = char and char:FindFirstChild("Head") :: BasePart?
	local from = if head then head.Position + Vector3.new(0, 2.5, 0) else camera.CFrame.Position
	local killerChar = Cam.DeathFocus and Cam.DeathFocus.Character
	local kh = killerChar and killerChar:FindFirstChild("Head") :: BasePart?
	if char then
		hideCharacter(char, false)
	end
	local cf = if kh then CFrame.lookAt(from, kh.Position) else CFrame.new(from) * camera.CFrame.Rotation * CFrame.Angles(math.rad(-20) * dt, 0, 0)
	smoothCF = if smoothCF then smoothCF:Lerp(cf, math.min(1, dt * 4)) else camera.CFrame
	return smoothCF
end

local function step(dt: number)
	camera.CameraType = Enum.CameraType.Scriptable
	local cf: CFrame? = nil
	if Cam.Mode == "Menu" then
		cf = lobbyCF(dt)
		camera.FieldOfView = 60
	elseif Cam.Mode == "Custom" then
		cf = Cam.CustomCF
		camera.FieldOfView = Cam.CustomFov or 50
	elseif Cam.Mode == "Intro" then
		cf = introCF()
		camera.FieldOfView = 70
	elseif Cam.Mode == "FPS" then
		Cam.UpdateMouse() -- reafirmar el bloqueo del ratón (otros scripts pueden cambiarlo)
		cf = fpsCF(dt)
	elseif Cam.Mode == "Death" then
		cf = deathCF(dt)
	elseif Cam.Mode == "Spectate" then
		cf = followCF(Cam.SpectateTarget, dt) or lobbyCF(dt)
		camera.FieldOfView = 70
	end
	if cf then
		camera.CFrame = cf
		camera.Focus = cf * CFrame.new(0, 0, -10)
	end
end

function Cam.Yaw(): number
	return yaw
end

-- Asistencia de apuntado (solo táctil/mando): leve atracción hacia la cabeza rival más cercana al centro
function Cam.Assist(dt: number, targets: { BasePart })
	if Cam.InputType == "MouseKeyboard" or not State.Settings.AimAssist or not GameConfig.AimAssist.Enabled then
		return
	end
	local cfg = GameConfig.AimAssist
	local cf = camera.CFrame
	local best, bestAng = nil, math.rad(cfg.ConeDegrees)
	for _, h in targets do
		local to = h.Position - cf.Position
		if to.Magnitude < cfg.MaxDistance then
			local ang = math.acos(math.clamp(cf.LookVector:Dot(to.Unit), -1, 1))
			if ang < bestAng then
				best, bestAng = h, ang
			end
		end
	end
	if best then
		local localDir = cf:VectorToObjectSpace((best.Position - cf.Position).Unit)
		local dyaw = math.atan2(-localDir.X, -localDir.Z)
		local dpitch = math.asin(math.clamp(localDir.Y, -1, 1))
		local k = math.min(1, cfg.Strength * dt * 6)
		yaw += dyaw * k
		pitch = math.clamp(pitch + dpitch * k, math.rad(-85), math.rad(85))
	end
end

function Cam.Start()
	RunService:BindToRenderStep("GGCamera", Enum.RenderPriority.Camera.Value + 1, step)
	camera.CameraType = Enum.CameraType.Scriptable
end

return Cam
