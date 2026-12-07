-- IntroScene: escena cinematográfica de entrada (diseño propio).
-- Tu propio avatar, en pose de combate con un arma, en blanco y negro, iluminado por un haz de luz
-- lateral; la cámara se acerca despacio. Al terminar la presentación, el color vuelve suavemente y
-- la figura se queda en el escenario como fondo del menú. Todo es local: cada jugador ve su avatar.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")
local Root = game:GetService("ReplicatedStorage"):WaitForChild("GunGame")
local Cam = require(script.Parent.CameraController)
local Effects = require(script.Parent.EffectsController)

local Intro = {}
local player = Players.LocalPlayer
local figure: Model? = nil
local beam: Part? = nil
local poseConn: RBXScriptConnection? = nil
local saved: { [string]: any } = {}
local t0 = 0

-- pose de "listo para el combate": arma en diagonal delante del pecho, cabeza algo baja
local POSE = {
	RightShoulder = CFrame.Angles(math.rad(75), math.rad(-10), math.rad(-15)),
	RightElbow = CFrame.Angles(math.rad(35), 0, 0),
	LeftShoulder = CFrame.Angles(math.rad(85), math.rad(35), math.rad(20)),
	LeftElbow = CFrame.Angles(math.rad(45), 0, 0),
	Neck = CFrame.Angles(math.rad(-12), math.rad(-15), 0),
	Waist = CFrame.Angles(0, math.rad(25), 0),
	RightHip = CFrame.Angles(math.rad(-10), 0, 0),
	LeftHip = CFrame.Angles(math.rad(12), 0, 0),
}

local function applyPose()
	if not figure then
		return
	end
	for _, d in figure:GetDescendants() do
		if d:IsA("Motor6D") then
			local p = POSE[d.Name]
			if p then
				pcall(function()
					d.Transform = p
				end)
			end
		end
	end
end

local function attachWeapon(model: Model)
	local folder = Root:WaitForChild("Assets"):WaitForChild("Weapons")
	local tmpl = folder:FindFirstChild("Centinela") or folder:FindFirstChildOfClass("Model")
	local hand = model:FindFirstChild("RightHand") :: BasePart?
	if not tmpl or not hand then
		return
	end
	local w = tmpl:Clone()
	local grip = w.PrimaryPart or w:FindFirstChild("Grip") :: BasePart?
	if not grip then
		w:Destroy()
		return
	end
	for _, d in w:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = false
			d.CanCollide = false
			d.Massless = true
			if d ~= grip then
				local wc = Instance.new("WeldConstraint")
				wc.Part0 = grip
				wc.Part1 = d
				wc.Parent = d
			end
		end
	end
	w:PivotTo(hand.CFrame * CFrame.new(0, -0.35, 0) * CFrame.Angles(math.rad(-90), 0, 0))
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = hand
	weld.Part1 = grip
	weld.Parent = grip
	w.Parent = model
end

function Intro.Start()
	local stage = workspace:FindFirstChild("LobbyPresentation")
	local focus = stage and stage:FindFirstChild("Focus", true) :: BasePart?
	if not stage or not focus then
		return
	end
	-- fuera el escenario de bloques: solo la figura, el arma y el haz de luz sobre negro (cambio local)
	for _, d in stage:GetDescendants() do
		if d:IsA("BasePart") and d ~= focus then
			d.LocalTransparencyModifier = 1
		end
	end
	-- iluminación dramática local (se restaura al pasar al menú)
	saved.Brightness = Lighting.Brightness
	saved.Ambient = Lighting.Ambient
	saved.OutdoorAmbient = Lighting.OutdoorAmbient
	Lighting.Brightness = 0.6
	Lighting.Ambient = Color3.fromRGB(12, 12, 14)
	Lighting.OutdoorAmbient = Color3.fromRGB(18, 18, 20)
	Effects.SetSaturation(0, 0)
	local base = focus.CFrame * CFrame.new(0, -3, 0)
	-- haz de luz diagonal desde arriba a la izquierda
	local light = Instance.new("Part")
	light.Name = "GGIntroBeam"
	light.Anchored = true
	light.CanCollide = false
	light.CanQuery = false
	light.CastShadow = false
	light.Material = Enum.Material.Neon
	light.Color = Color3.fromRGB(235, 235, 235)
	light.Transparency = 0.93
	light.Size = Vector3.new(3.5, 34, 3.5)
	light.CFrame = base * CFrame.new(-9, 13, -2) * CFrame.Angles(0, 0, math.rad(-35))
	light.Parent = stage
	local lamp = Instance.new("Part")
	lamp.Anchored = true
	lamp.Transparency = 1
	lamp.CanCollide = false
	lamp.Size = Vector3.new(1, 1, 1)
	lamp.CFrame = CFrame.lookAt((base * CFrame.new(-14, 22, 2)).Position, (base * CFrame.new(0, 3, 0)).Position)
	lamp.Parent = light
	local spot = Instance.new("SpotLight")
	spot.Angle = 35
	spot.Range = 45
	spot.Brightness = 9
	spot.Face = Enum.NormalId.Front
	spot.Shadows = true
	spot.Parent = lamp
	beam = light
	-- cámara: primer plano que se aleja despacio
	t0 = os.clock()
	Cam.SetMode("Custom")
	Cam.CustomFov = 38
	local eye = base * CFrame.new(0, 4.6, 0)
	Cam.CustomCF = CFrame.lookAt((eye * CFrame.new(2.5, 0.4, -4.5)).Position, eye.Position)
	-- avatar del jugador (lo crea el servidor; si tarda, la escena sigue sin él)
	task.spawn(function()
		local avatars = Root:WaitForChild("Avatars", 10)
		local tmpl = avatars and avatars:WaitForChild(tostring(player.UserId), 8) :: Model?
		if not tmpl then
			return
		end
		local m = tmpl:Clone()
		local hrp = m:FindFirstChild("HumanoidRootPart") :: BasePart?
		if hrp then
			hrp.Anchored = true
		end
		m:PivotTo(base * CFrame.new(0, 3, 0) * CFrame.Angles(0, math.rad(200), 0))
		m.Parent = stage
		figure = m
		attachWeapon(m)
		applyPose()
		poseConn = RunService.RenderStepped:Connect(applyPose)
	end)
	-- movimiento lento de la cámara (empuje cinematográfico)
	task.spawn(function()
		while Cam.Mode == "Custom" do
			local k = math.clamp((os.clock() - t0) / 7, 0, 1)
			local e = 1 - (1 - k) ^ 2
			Cam.CustomCF = CFrame.lookAt((eye * CFrame.new(2.5 + 3 * e, 0.4 - 0.8 * e, -4.5 - 5 * e)).Position, eye.Position + Vector3.new(0, -0.6 * e, 0))
			task.wait()
		end
	end)
end

-- Paso al menú: vuelve el color (no del todo: el menú mantiene un tono sobrio) y la cámara orbita
function Intro.ToMenu()
	for k, v in saved do
		TweenService:Create(Lighting, TweenInfo.new(1.5), { [k] = v }):Play()
	end
	saved = {}
	Effects.SetSaturation(0.45, 1.5)
	if beam then
		TweenService:Create(beam, TweenInfo.new(2), { Transparency = 0.97 }):Play()
	end
	Cam.SetMode("Menu")
end

function Intro.Clear()
	if poseConn then
		poseConn:Disconnect()
		poseConn = nil
	end
end

return Intro
