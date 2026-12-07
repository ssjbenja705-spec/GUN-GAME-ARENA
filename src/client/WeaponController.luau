-- WeaponController: equipamiento en primera persona y movimiento arcade del jugador local.
--  * Modelo de vista (viewmodel) con brazos, balanceo, retroceso, apuntado, animación de equipar,
--    de recarga, de contacto y de cambio de nivel (procedurales: no requieren subir animaciones).
--  * Disparo por modo: semi, auto, ráfaga, perdigones, carga, haz, proyectil y desafío final.
--    El cliente detecta impactos para respuesta inmediata; el servidor valida y decide el daño.
--  * Correr, aceleración arcade, aterrizajes y recuperación tras reaparecer.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Root = ReplicatedStorage:WaitForChild("GunGame")
local Shared = Root:WaitForChild("Shared")
local GameConfig = require(Shared.GameConfig)
local WeaponConfig = require(Shared.WeaponConfig)
local Remotes = require(Shared.Remotes)
local State = require(script.Parent.State)
local Cam = require(script.Parent.CameraController)
local Input = require(script.Parent.InputController)
local Audio = require(script.Parent.AudioController)
local Effects = require(script.Parent.EffectsController)
local Chars = require(script.Parent.Chars)

local Weapon = {}
Weapon.Changed = State.Signal.new() -- (def, level)
Weapon.AmmoChanged = State.Signal.new() -- (ammo, mag, reloading, reloadTime)
Weapon.Charge = State.Signal.new() -- (0..1)
Weapon.Fired = State.Signal.new()
Weapon.Def = WeaponConfig.Get(1)
Weapon.Level = 1
Weapon.Ammo = Weapon.Def.Mag
Weapon.Spread = 2

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local vm: Model? = nil
local arms: Model? = nil
local seq = 0
local lastShot = 0
local reloadUntil = 0
local burstLeft = 0
local nextBurst = 0
local chargeStart: number? = nil
local lastMelee = 0
local equipT = 1
local meleeT = 1
local kickZ, kickRot = 0, 0
local swayX, swayY = 0, 0
local lastYaw, lastPitchLook = 0, Vector3.zero
local aimBlend = 0
local active = false
local speedNow = GameConfig.WalkSpeed
local airborneSince: number? = nil
local triggerArmed = true
local pendingShot = false -- pulsación guardada: dispara aunque el botón se suelte en el mismo fotograma

local function weaponsFolder(): Instance
	return Root:WaitForChild("Assets"):WaitForChild("Weapons")
end

local function buildArms(): Model
	local m = Instance.new("Model")
	m.Name = "GGArms"
	local skin = Color3.fromRGB(205, 160, 125)
	local char = player.Character
	local bc = char and char:FindFirstChildOfClass("BodyColors")
	if bc then
		skin = bc.RightArmColor3
	end
	for _, side in { "R", "L" } do
		local sleeve = Instance.new("Part")
		sleeve.Name = "Sleeve" .. side
		sleeve.Size = Vector3.new(0.3, 0.3, 1.6)
		sleeve.Color = Color3.fromRGB(45, 52, 40)
		sleeve.Material = Enum.Material.Fabric
		local hand = Instance.new("Part")
		hand.Name = "Hand" .. side
		hand.Size = Vector3.new(0.36, 0.34, 0.42)
		hand.Color = skin
		hand.Material = Enum.Material.SmoothPlastic
		local glove = Instance.new("Part")
		glove.Name = "Glove" .. side
		glove.Size = Vector3.new(0.4, 0.38, 0.2)
		glove.Color = Color3.fromRGB(30, 30, 32)
		glove.Material = Enum.Material.Fabric
		for _, p in { sleeve, hand, glove } do
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.CastShadow = false
			p.Parent = m
		end
	end
	return m
end

local vmL: Model? = nil -- segundo modelo (mano izquierda) para los cuchillos dobles
local swingSide = 1 -- 1 = derecha, -1 = izquierda
local swingT = 1

local function clearVM()
	if vm then
		vm:Destroy()
		vm = nil
	end
	if vmL then
		vmL:Destroy()
		vmL = nil
	end
end

local function prepVM(template: Model, name: string): Model
	local m = template:Clone()
	m.Name = name
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.CastShadow = false
		end
	end
	m.Parent = camera
	return m
end

local function buildVM(def: any)
	clearVM()
	local template = weaponsFolder():FindFirstChild(def.Id) :: Model?
	if not template then
		return
	end
	vm = prepVM(template, "GGViewModel")
	if def.Mode == "knives" then
		vmL = prepVM(template, "GGViewModelL")
	end
	if not arms then
		arms = buildArms()
	end
	(arms :: Model).Parent = camera
end

local function muzzleCF(): CFrame
	if vm then
		local att = vm:FindFirstChild("Muzzle", true) :: Attachment?
		if att then
			return att.WorldCFrame
		end
		return vm:GetPivot() * CFrame.new(0, 0.1, -2)
	end
	return camera.CFrame * CFrame.new(0.5, -0.4, -2)
end
Weapon.MuzzleCF = muzzleCF

local function setAmmo(a: number)
	Weapon.Ammo = a
	Weapon.AmmoChanged:Fire(a, Weapon.Def.Mag, os.clock() < reloadUntil, Weapon.Def.Reload)
end

function Weapon.SetLevel(level: number, ammo: number?, isLevelUp: boolean?)
	local def = WeaponConfig.Get(level)
	local changed = def.Id ~= Weapon.Def.Id or not vm
	Weapon.Def = def
	Weapon.Level = level
	reloadUntil = 0
	burstLeft = 0
	chargeStart = nil
	Weapon.Charge:Fire(0)
	if changed and active then
		buildVM(def)
		equipT = 0
		Audio.Play("Equip")
		if isLevelUp then
			Effects.LevelUpFlash(def.Color)
		end
	end
	Cam.AimFov = def.AimFov
	setAmmo(ammo or def.Mag)
	Weapon.Changed:Fire(def, level)
end

local function rayParams(): RaycastParams
	local p = RaycastParams.new()
	p.FilterType = Enum.RaycastFilterType.Exclude
	local list: { Instance } = { camera }
	if player.Character then
		table.insert(list, player.Character)
	end
	local fx = workspace:FindFirstChild("EffectsContainer")
	if fx then
		table.insert(list, fx)
	end
	p.FilterDescendantsInstances = list
	p.IgnoreWater = true
	return p
end

local function isCharacterPart(inst: Instance): (boolean, Model?)
	local m = inst:FindFirstAncestorOfClass("Model")
	if m and m:FindFirstChildOfClass("Humanoid") and (Players:GetPlayerFromCharacter(m) or Chars.IsBot(m)) then
		return true, m
	end
	return false, nil
end

local function spreadDir(base: CFrame, deg: number, rng: Random): Vector3
	if deg <= 0 then
		return base.LookVector
	end
	local r = math.rad(deg) * math.sqrt(rng:NextNumber())
	local a = rng:NextNumber() * math.pi * 2
	return (base * CFrame.Angles(math.sin(a) * r, math.cos(a) * r, 0)).LookVector
end

local rng = Random.new()

local function currentSpread(): number
	local def = Weapon.Def
	local s = (def.Spread + (def.AimSpread - def.Spread) * aimBlend) * (if Cam.Crouching then 0.7 else 1)
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hrp and hum then
		local v = hrp.AssemblyLinearVelocity
		if Vector3.new(v.X, 0, v.Z).Magnitude > 4 then
			s += 0.8 * (1 - aimBlend)
		end
		if hum.FloorMaterial == Enum.Material.Air then
			s += 2
		end
	end
	return s
end

local function canAct(): boolean
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	return active and hum ~= nil and hum.Health > 0 and State.Match.phase == "Playing" and not State.Paused
end

function Weapon.Reload()
	local def = Weapon.Def
	if not canAct() or os.clock() < reloadUntil or Weapon.Ammo >= def.Mag or def.Reload <= 0 then
		return
	end
	reloadUntil = os.clock() + def.Reload
	burstLeft = 0
	chargeStart = nil
	Weapon.Charge:Fire(0)
	Remotes.Event("Action"):FireServer("Reload")
	Audio.Play("Reload")
	Weapon.AmmoChanged:Fire(Weapon.Ammo, def.Mag, true, def.Reload)
	task.delay(def.Reload, function()
		if reloadUntil > 0 and os.clock() >= reloadUntil - 0.05 then
			reloadUntil = 0
			setAmmo(Weapon.Def.Mag)
		end
	end)
end

local function enemyHeads(): { BasePart }
	local out = {}
	for _, p in Players:GetPlayers() do
		if p ~= player and p.Character then
			local h = p.Character:FindFirstChild("Head") :: BasePart?
			local hum = p.Character:FindFirstChildOfClass("Humanoid")
			if h and hum and hum.Health > 0 then
				table.insert(out, h)
			end
		end
	end
	for _, m in Chars.Bots() do
		local h = m:FindFirstChild("Head") :: BasePart?
		local hum = m:FindFirstChildOfClass("Humanoid")
		if h and hum and hum.Health > 0 then
			table.insert(out, h)
		end
	end
	return out
end

-- ataque con los cuchillos dobles: alterna mano y deja un trazo de luz breve (sin efectos gráficos de daño)
local function knifeSwing(origin: Vector3, dir: Vector3)
	swingSide = -swingSide
	swingT = 0
	Effects.Slash(origin + dir * 3, dir, swingSide)
	Audio.Play("Melee", 1 + (math.random() - 0.5) * 0.1)
end

local function shoot(charge: number?)
	local def = Weapon.Def
	if Weapon.Ammo <= 0 then
		Audio.Play("Empty")
		Weapon.Reload()
		return
	end
	seq += 1
	lastShot = os.clock()
	Cam.Sprinting = false
	local camCF = camera.CFrame
	local origin = camCF.Position
	local count = if def.Mode == "pellet" then def.Pellets or 1 else 1
	local spread = currentSpread()
	local dirs = {}
	for i = 1, count do
		dirs[i] = spreadDir(camCF, if def.Mode == "pellet" or i > 1 then spread else spread, rng)
	end
	local hits = {}
	local ends = {}
	local params = rayParams()
	local muzzle = muzzleCF().Position
	if def.Mode ~= "projectile" and def.Mode ~= "final" and def.Mode ~= "knives" then
		for i, d in dirs do
			local from = origin
			local remaining = def.Range
			local pierced = 0
			ends[i] = origin + d * remaining
			local localParams = params
			while remaining > 0 do
				local r = workspace:Raycast(from, d * remaining, localParams)
				if not r then
					break
				end
				local isChar, model = isCharacterPart(r.Instance)
				if isChar and model then
					table.insert(hits, { i = i, p = r.Instance, x = r.Position })
					ends[i] = r.Position
					Effects.Impact(r.Position, r.Normal, def.Color, true)
					if not def.Pierce or pierced >= 3 then
						break
					end
					pierced += 1
					local list = localParams.FilterDescendantsInstances
					table.insert(list, model)
					localParams = RaycastParams.new()
					localParams.FilterType = Enum.RaycastFilterType.Exclude
					localParams.FilterDescendantsInstances = list
					remaining -= (r.Position - from).Magnitude
					from = r.Position
				else
					ends[i] = r.Position
					Effects.Impact(r.Position, r.Normal, def.Color, false)
					break
				end
			end
			Effects.Tracer(def, muzzle, ends[i], true)
		end
	elseif def.Mode == "knives" then
		knifeSwing(muzzle, dirs[1])
	elseif def.Mode == "final" then
		Effects.Pulse(muzzle, dirs[1], def.Color)
	end
	Remotes.Event("Fire"):FireServer({ s = seq, l = Weapon.Level, o = origin, d = dirs, h = hits, c = charge })
	setAmmo(Weapon.Ammo - 1)
	Effects.MuzzleFlash(muzzleCF(), def)
	Audio.Play("Fire_" .. def.Id, 1 + (rng:NextNumber() - 0.5) * 0.06)
	local ms = if State.Settings.ReducedMotion then 0.5 else 1
	Cam.Kick(def.Recoil * (1 - aimBlend * 0.45) * ms, (rng:NextNumber() - 0.5) * def.Recoil * 0.5 * ms)
	kickZ = math.min(kickZ + 0.12 * def.Recoil, 0.6)
	kickRot = math.min(kickRot + math.rad(2.5) * def.Recoil, math.rad(14))
	Weapon.Fired:Fire()
	if Weapon.Ammo <= 0 then
		task.delay(0.15, Weapon.Reload)
	end
end

local function melee()
	if not canAct() or os.clock() - lastMelee < GameConfig.MeleeCooldown then
		return
	end
	lastMelee = os.clock()
	meleeT = 0
	Audio.Play("Melee")
	Remotes.Event("Action"):FireServer("Melee", camera.CFrame.LookVector)
end

local function onAction(name: string, began: boolean)
	local def = Weapon.Def
	if name == "Reload" and began then
		Weapon.Reload()
	elseif name == "Melee" and began then
		melee()
	elseif name == "Crouch" then
		Cam.Crouching = began
		if began then
			Cam.Sprinting = false
		end
	elseif name == "Jump" and began then
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if hum and hum.Health > 0 then
			Cam.Crouching = false
			Input.SetHeld("Crouch", false)
			hum.Jump = true
		end
	elseif name == "Sprint" then
		Cam.Sprinting = began
		if began then
			Cam.Crouching = false
			Input.SetHeld("Crouch", false)
		end
	elseif name == "View" and began and GameConfig.AllowThirdPerson then
		Cam.ThirdPerson = not Cam.ThirdPerson
	elseif name == "Fire" then
		if not canAct() then
			return
		end
		if began then
			Cam.Sprinting = false
			triggerArmed = true
			pendingShot = true
			if def.Mode == "charge" then
				if os.clock() >= reloadUntil and Weapon.Ammo > 0 then
					chargeStart = os.clock()
					Audio.Play("Charge")
				elseif Weapon.Ammo <= 0 then
					Weapon.Reload()
				end
			elseif def.Mode == "burst" then
				if burstLeft == 0 and os.clock() - lastShot >= 1 / def.FireRate and os.clock() >= reloadUntil then
					burstLeft = def.Burst or 3
					nextBurst = 0
				end
			end
		else
			if def.Mode == "charge" and chargeStart then
				local held = os.clock() - chargeStart
				chargeStart = nil
				Weapon.Charge:Fire(0)
				if held >= (def.ChargeTime or 0) and os.clock() >= reloadUntil then
					shoot(held)
				end
			end
		end
	end
end

local function updateMovement(dt: number)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return
	end
	local def = Weapon.Def
	local moving = hum.MoveDirection.Magnitude > 0.1
	local sprint = Cam.Sprinting and moving and not Cam.Aiming and os.clock() >= reloadUntil
	if not moving then
		Cam.Sprinting = Cam.Sprinting and Input.IsHeld("Sprint")
	end
	local target = (if sprint then GameConfig.SprintSpeed else GameConfig.WalkSpeed) * def.MoveMult
	if Cam.Crouching then
		target *= 0.55
	end
	if Cam.Aiming then
		target *= GameConfig.AimWalkMultiplier
	end
	if not moving then
		speedNow = GameConfig.WalkSpeed * 0.55
	else
		speedNow = math.min(target, speedNow + target / GameConfig.AccelTime * dt)
		if speedNow > target then
			speedNow = target
		end
	end
	hum.WalkSpeed = speedNow
end

local function updateVM(dt: number)
	if not vm or not arms then
		return
	end
	local def = Weapon.Def
	local aiming = Cam.Aiming and os.clock() >= reloadUntil and meleeT >= 1
	aimBlend += ((if aiming then 1 else 0) - aimBlend) * math.min(1, dt * 14)
	equipT = math.min(1, equipT + dt / 0.35)
	meleeT = math.min(1, meleeT + dt / 0.35)
	kickZ += (0 - kickZ) * math.min(1, dt * 14)
	kickRot += (0 - kickRot) * math.min(1, dt * 12)
	-- balanceo por giro de cámara
	local look = camera.CFrame.LookVector
	local _, y = camera.CFrame:ToOrientation()
	local dyaw = y - lastYaw
	if dyaw > math.pi then
		dyaw -= 2 * math.pi
	elseif dyaw < -math.pi then
		dyaw += 2 * math.pi
	end
	lastYaw = y
	local dpitch = look.Y - lastPitchLook.Y
	lastPitchLook = look
	local ms = if State.Settings.ReducedMotion then 0.3 else 1
	swayX += (math.clamp(-dyaw * 3, -0.2, 0.2) * ms - swayX) * math.min(1, dt * 10)
	swayY += (math.clamp(-dpitch * 3, -0.2, 0.2) * ms - swayY) * math.min(1, dt * 10)
	local sightY = (vm:GetAttribute("SightY") :: number?) or 0.2
	local hip = CFrame.new(0.85, -0.8, -2.1)
	local ads = CFrame.new(0, -sightY, -1.6)
	local base = hip:Lerp(ads, aimBlend)
	local sway = CFrame.new(swayX * (1 - aimBlend * 0.8), swayY * (1 - aimBlend * 0.8), 0) * CFrame.Angles(swayY * 0.6, swayX * 0.8, 0)
	-- correr: bajar y girar el arma
	local sprintPose = if Cam.Sprinting and aimBlend < 0.1 then CFrame.new(0.1, -0.15, 0.1) * CFrame.Angles(math.rad(-12), math.rad(35), math.rad(10)) else CFrame.identity
	-- equipar: sube desde abajo
	local e = 1 - (1 - equipT) ^ 3
	local equipPose = CFrame.new(0, -1.2 * (1 - e), 0) * CFrame.Angles(math.rad(-50) * (1 - e), 0, 0)
	-- recarga: inclinación y bajada
	local reloadPose = CFrame.identity
	if os.clock() < reloadUntil then
		local total = def.Reload
		local t = 1 - (reloadUntil - os.clock()) / total
		local k = math.sin(math.clamp(t, 0, 1) * math.pi)
		reloadPose = CFrame.new(0, -0.35 * k, 0.1 * k) * CFrame.Angles(math.rad(-25) * k, 0, math.rad(35) * k)
	end
	-- contacto: empuje hacia delante
	local m = math.sin(meleeT * math.pi)
	local meleePose = CFrame.new(-0.3 * m, 0.1 * m, -0.9 * m) * CFrame.Angles(0, math.rad(25) * m, 0)
	-- carga: vibración
	local chargePose = CFrame.identity
	if chargeStart then
		local c = math.clamp((os.clock() - chargeStart) / (def.ChargeTime or 1), 0, 1)
		Weapon.Charge:Fire(c)
		chargePose = CFrame.new((math.random() - 0.5) * 0.01 * c, (math.random() - 0.5) * 0.01 * c, 0)
	end
	local kick = CFrame.new(0, 0, kickZ) * CFrame.Angles(kickRot, 0, 0)
	local a = arms :: any
	local final: CFrame
	local handR: CFrame
	local handL: CFrame
	if def.Mode == "knives" and vmL then
		-- cuchillos dobles: uno en cada mano, hoja hacia delante; cada ataque alterna de mano
		swingT = math.min(1, swingT + dt / 0.28)
		local s = math.sin(swingT * math.pi)
		local common = sway * sprintPose * equipPose
		local function pose(side: number): CFrame
			local active = side == swingSide and swingT < 1
			local k = if active then s else 0
			-- reposo: cuchillo bajo y algo girado; ataque: estocada en diagonal hacia el centro
			return camera.CFrame * CFrame.new(0.62 * side - 0.45 * side * k, -0.72 + 0.25 * k, -1.55 - 0.9 * k)
				* common
				* CFrame.Angles(math.rad(-8 - 25 * k), math.rad(12 * side + 30 * side * k), math.rad(-14 * side))
		end
		final = pose(1)
		local left = pose(-1)
		vm:PivotTo(final)
		vmL:PivotTo(left)
		handR = final * CFrame.new(0, -0.05, 0.05)
		handL = left * CFrame.new(0, -0.05, 0.05)
	else
		final = camera.CFrame * base * sway * sprintPose * equipPose * reloadPose * meleePose * chargePose * kick
		vm:PivotTo(final)
		-- brazos: de la empuñadura hacia la parte inferior de la pantalla
		local fore = vm:FindFirstChild("Fore", true) :: BasePart?
		local support = if fore then fore.CFrame else final * CFrame.new(0, -0.05, -0.9)
		handR = final * CFrame.new(0, -0.18, 0.05)
		handL = support * CFrame.new(0, -0.15, 0) * CFrame.Angles(0, 0, math.rad(-20))
		if meleeT < 1 then
			handL = final * CFrame.new(-0.5, 0, -0.6 - 0.6 * m)
		end
	end
	local elbowR = camera.CFrame * CFrame.new(1.15, -1.6, -0.6)
	local elbowL = camera.CFrame * CFrame.new(-0.9, -1.6, -0.7)
	local function limb(sleeve: BasePart, hand: BasePart, glove: BasePart, h: CFrame, elbow: CFrame)
		local mid = (h.Position + elbow.Position) / 2
		local len = (h.Position - elbow.Position).Magnitude
		sleeve.Size = Vector3.new(0.3, 0.3, math.max(0.5, len))
		sleeve.CFrame = CFrame.lookAt(mid, h.Position)
		hand.CFrame = h
		glove.CFrame = h * CFrame.new(0, 0, 0.25)
	end
	limb(a.SleeveR, a.HandR, a.GloveR, handR, elbowR)
	limb(a.SleeveL, a.HandL, a.GloveL, handL, elbowL)
	local hide = Cam.ThirdPerson
	for _, p in { a.SleeveR, a.HandR, a.GloveR, a.SleeveL, a.HandL, a.GloveL } do
		p.LocalTransparencyModifier = if hide then 1 else 0
	end
	for _, d in vm:GetDescendants() do
		if d:IsA("BasePart") then
			d.LocalTransparencyModifier = if hide then 1 else 0
		end
	end
end

local function step(dt: number)
	if not active then
		return
	end
	updateMovement(dt)
	Cam.Aiming = Input.IsHeld("Aim") and canAct() and not Cam.Sprinting
	updateVM(dt)
	Weapon.Spread = currentSpread()
	if not canAct() then
		return
	end
	local def = Weapon.Def
	local now = os.clock()
	if Input.IsHeld("Aim") or Input.IsHeld("Fire") then
		Cam.Assist(dt, enemyHeads())
	end
	if now < reloadUntil then
		return
	end
	local interval = 1 / def.FireRate
	if def.Mode == "burst" then
		if burstLeft > 0 and now >= nextBurst then
			if Weapon.Ammo <= 0 then
				burstLeft = 0
				Weapon.Reload()
			else
				burstLeft -= 1
				nextBurst = now + 1 / (def.BurstRate or 12)
				shoot()
			end
		end
	elseif def.Mode == "auto" or def.Mode == "beam" then
		if (Input.IsHeld("Fire") or pendingShot) and now - lastShot >= interval then
			pendingShot = false
			shoot()
		end
	elseif def.Mode == "semi" or def.Mode == "pellet" or def.Mode == "projectile" or def.Mode == "final" or def.Mode == "knives" then
		-- semiautomático: un disparo por pulsación (hay que soltar el gatillo)
		if (Input.IsHeld("Fire") or pendingShot) and triggerArmed and now - lastShot >= interval then
			pendingShot = false
			triggerArmed = false
			shoot()
		end
	end
end

function Weapon.Activate(v: boolean)
	active = v
	if v then
		buildVM(Weapon.Def)
		equipT = 0
		speedNow = GameConfig.WalkSpeed
	else
		clearVM()
		if arms then
			arms.Parent = nil
		end
		chargeStart = nil
		burstLeft = 0
		Weapon.Charge:Fire(0)
	end
end

function Weapon.Start()
	Input.Action:Connect(onAction)
	RunService:BindToRenderStep("GGWeapon", Enum.RenderPriority.Camera.Value + 2, step)
	State.GameEvent:Connect(function(e)
		if e.k == "Equip" then
			Weapon.SetLevel(e.level, e.ammo, e.level > Weapon.Level)
		elseif e.k == "Ammo" then
			reloadUntil = 0
			setAmmo(e.ammo)
		end
	end)
	player.CharacterAdded:Connect(function(char)
		local hum = char:WaitForChild("Humanoid") :: Humanoid
		arms = nil
		hum.StateChanged:Connect(function(_, new)
			if new == Enum.HumanoidStateType.Freefall then
				airborneSince = os.clock()
			elseif new == Enum.HumanoidStateType.Landed then
				local air = if airborneSince then os.clock() - airborneSince else 0
				airborneSince = nil
				if air > 0.25 then
					Cam.Land(math.min(0.5, air * 0.4))
					Audio.Play("Land", 1, math.min(1, air))
				end
			elseif new == Enum.HumanoidStateType.Jumping then
				Audio.Play("Jump")
			end
		end)
	end)
end

return Weapon
