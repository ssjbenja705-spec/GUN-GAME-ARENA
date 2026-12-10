--!strict
-- SoundscapeController: ambientación sonora según el lugar donde está el jugador (solo en este cliente).
--   · Interior / exterior: rayos hacia arriba y a los lados estiman si hay techo y el tamaño del espacio.
--     Interior pequeño → reverberación de sala; nave grande → nave; pasillo estrecho → pasillo;
--     exterior → campo abierto. El ambiente exterior (viento, ciudad, mar) se amortigua dentro de los
--     edificios con un ecualizador, con transiciones suaves.
--   · Pasos: el sonido de correr del personaje pasa por un grupo propio cuyo timbre cambia con el
--     material del suelo (metal más brillante, madera más grave, tierra/hierba más apagada) y con una
--     ligera variación aleatoria de tono para que no se repita igual.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Soundscape = {}

local player = Players.LocalPlayer
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.IgnoreWater = true

-- material del suelo → (tono, ganancia de agudos dB, ganancia de graves dB, volumen)
local STEP: { [Enum.Material]: { number } } = {
	[Enum.Material.Metal] = { 1.12, 4, -2, 1.0 },
	[Enum.Material.DiamondPlate] = { 1.15, 5, -2, 1.0 },
	[Enum.Material.CorrodedMetal] = { 1.08, 3, -1, 1.0 },
	[Enum.Material.Wood] = { 0.88, -4, 2, 0.9 },
	[Enum.Material.WoodPlanks] = { 0.86, -4, 3, 0.95 },
	[Enum.Material.Grass] = { 0.9, -10, -2, 0.55 },
	[Enum.Material.Ground] = { 0.92, -8, 0, 0.6 },
	[Enum.Material.Sand] = { 0.9, -9, -1, 0.55 },
	[Enum.Material.Pebble] = { 1.0, 2, -2, 0.8 },
	[Enum.Material.Fabric] = { 0.9, -10, -3, 0.5 },
}
local STEP_DEFAULT = { 1.0, 0, 0, 0.85 } -- hormigón, asfalto, ladrillo...

local stepGroup: SoundGroup? = nil
local stepEq: EqualizerSoundEffect? = nil
local stepPitch: PitchShiftSoundEffect? = nil
local ambEq: EqualizerSoundEffect? = nil
local indoorBlend = 0
local currentReverb: Enum.ReverbType? = nil

local function setup()
	local sfx = SoundService:FindFirstChild("GG_SFX") :: SoundGroup?
	local g = Instance.new("SoundGroup")
	g.Name = "GG_Steps"
	g.Volume = 0.8
	g.Parent = sfx or SoundService
	local eq = Instance.new("EqualizerSoundEffect")
	eq.Parent = g
	local ps = Instance.new("PitchShiftSoundEffect")
	ps.Octave = 1
	ps.Parent = g
	stepGroup, stepEq, stepPitch = g, eq, ps
	local amb = SoundService:FindFirstChild("GG_Ambient") :: SoundGroup?
	if amb then
		local e = Instance.new("EqualizerSoundEffect")
		e.Name = "GGIndoorMuffle"
		e.Parent = amb
		ambEq = e
	end
end

local function hookCharacter(char: Model)
	-- el sonido de correr lo crea el script de sonidos de Roblox dentro de la raíz del personaje
	task.spawn(function()
		local root = char:WaitForChild("HumanoidRootPart", 10)
		if not root then
			return
		end
		local running = root:WaitForChild("Running", 10) :: Sound?
		if running and running:IsA("Sound") and stepGroup then
			running.SoundGroup = stepGroup
		end
	end)
end

-- estima si hay techo y lo amplio que es el espacio
local function probe(head: Vector3): (boolean, number, number)
	local up = workspace:Raycast(head, Vector3.new(0, 45, 0), params)
	if not up then
		return false, 0, 0
	end
	local height = up.Distance
	local sum, n = 0, 0
	for i = 0, 7 do
		local a = i * math.pi / 4
		local hit = workspace:Raycast(head, Vector3.new(math.cos(a), 0, math.sin(a)) * 60, params)
		sum += if hit then hit.Distance else 60
		n += 1
	end
	return true, height, sum / n
end

local function reverbFor(indoor: boolean, height: number, width: number): Enum.ReverbType
	if not indoor then
		return Enum.ReverbType.Plain
	end
	if height > 16 or width > 35 then
		return Enum.ReverbType.Hangar
	elseif width < 7 then
		return Enum.ReverbType.Hallway
	elseif width < 16 then
		return Enum.ReverbType.Room
	end
	return Enum.ReverbType.StoneRoom
end

function Soundscape.Start()
	setup()
	if player.Character then
		hookCharacter(player.Character)
	end
	player.CharacterAdded:Connect(hookCharacter)
	local acc, stepAcc = 0, 0
	RunService.Heartbeat:Connect(function(dt)
		local char = player.Character
		local head = char and char:FindFirstChild("Head") :: BasePart?
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		acc += dt
		stepAcc += dt
		-- pasos: timbre según el suelo y leve variación de tono cada ~0,3 s
		if hum and stepEq and stepPitch and stepAcc >= 0.3 then
			stepAcc = 0
			local s = STEP[hum.FloorMaterial] or STEP_DEFAULT
			stepPitch.Octave = s[1] * (0.97 + math.random() * 0.06)
			stepEq.HighGain = s[2]
			stepEq.LowGain = s[3]
			if stepGroup then
				stepGroup.Volume = 0.8 * s[4]
			end
		end
		if acc < 0.5 or not head or not char then
			return
		end
		acc = 0
		params.FilterDescendantsInstances = { char, workspace.CurrentCamera }
		local indoor, height, width = probe(head.Position)
		local rv = reverbFor(indoor, height, width)
		if rv ~= currentReverb then
			currentReverb = rv
			SoundService.AmbientReverb = rv
		end
		local target = if indoor then 1 else 0
		if target ~= indoorBlend and ambEq then
			indoorBlend = target
			TweenService:Create(ambEq, TweenInfo.new(0.8, Enum.EasingStyle.Sine), {
				HighGain = -18 * target,
				MidGain = -7 * target,
				LowGain = -2 * target,
			}):Play()
		end
	end)
end

return Soundscape
