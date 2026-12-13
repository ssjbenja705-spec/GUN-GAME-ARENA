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
local Cosmetics = require(Shared.CosmeticsConfig)
local WeaponRig = require(Shared.WeaponRig)
local WeaponHold = require(Shared.WeaponHold)

-- cosmético equipado del propio jugador (lo confirma el servidor en el perfil)
local function myItem(kind: string): any
	local prof = State.Profile
	if (require(Shared.GameConfig) :: any).CosmeticsEnabled ~= true then
		return nil
	end
	local id = prof and prof.Equipped and prof.Equipped[kind]
	return if type(id) == "string" then Cosmetics.ById[id] else nil
end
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
-- retroceso aprendible: cada arma sigue siempre el mismo dibujo horizontal (85 %) con un 15 % de azar;
-- el dibujo empieza de nuevo tras 0,35 s sin disparar
local recoilN, recoilPrev = 0, 0
local function recoilPattern(id: string, n: number): number
	local seed = 0
	for i = 1, #id do
		seed += string.byte(id, i) * i
	end
	return math.sin(n * 0.85 + seed % 7) * 0.7 + math.sin(n * 0.31 + seed % 3) * 0.3
end
local slideUntil, slideReady = 0, 0
local reloadUntil = 0
local burstLeft = 0
local nextBurst = 0
local chargeStart: number? = nil
local lastMelee = 0
local equipT = 1
local meleeT = 1
local kickZ, kickRot, kickRoll = 0, 0, 0
local bobT = 0
local swayX, swayY = 0, 0
local lastYaw, lastPitchLook = 0, Vector3.zero
local aimBlend = 0
local vmLen = 1.5 -- distancia empuñadura → boca del arma actual (studs)
local wallBlend = 0 -- 0 libre · 1 arma recogida contra una pared
local strafeTilt = 0
local landKick = 0
local wasAir = false
local wallParams = RaycastParams.new()
wallParams.FilterType = Enum.RaycastFilterType.Exclude
wallParams.IgnoreWater = true
local active = false
local speedNow = GameConfig.WalkSpeed
local airborneSince: number? = nil
local triggerArmed = true
local pendingShot = false -- pulsación guardada: dispara aunque el botón se suelte en el mismo fotograma
-- cuchillo equipable (tecla de Ajustes / botón «Cuchillo»): se saca y se guarda; con él en la mano,
-- DISPARAR da un tajo validado por el servidor (mismo alcance, cono y regla de humillación)
Weapon.KnifeOut = false
local knifeVM: Model? = nil
local knifeT = 1 -- 0 → 1 al sacarlo
local knifeAtkT = 1 -- 0 → 1 durante un tajo
local knifeDir = 1 -- alterna tajo lateral y estocada
local setKnife: (boolean, boolean?) -> ()

local function weaponsFolder(): Instance
	return Root:WaitForChild("Assets"):WaitForChild("Weapons")
end

-- Brazos de primera persona hechos con piezas: antebrazo con manga arremangada, guante táctico con
-- protección de nudillos, dedos que rodean la empuñadura, pulgar, índice en el gatillo y reloj.
-- Cada pieza de la mano tiene un desplazamiento fijo respecto al punto de agarre (espacio de la mano:
-- -Z = hacia delante, +Y = arriba, +X = fuera; en la mano izquierda X se refleja).
type ArmPiece = { Part: BasePart, Offset: CFrame }
type FingerPiece = { Piece: ArmPiece, Chain: number, Index: number, Local: CFrame }
type ArmSide = { Hand: { ArmPiece }, Lower: BasePart, Upper: BasePart, Cuff: BasePart, Mag: BasePart?, Fingers: { FingerPiece }?, Sleeve: { ArmPiece }?, Real: { [string]: ArmPiece }? }

------------------------------------------------------------------ manos articuladas (Blender)
-- Assets.GGHands = mallas importadas de build/blender/hands/GGHands.glb (HandR_*/HandL_* + Hand_O/X/U).
-- HandRig (generado por build_hands.py) da las cadenas de articulaciones y las poses de agarre calculadas
-- para no atravesar la empuñadura. Cada falange se coloca por cinemática directa en cada fotograma.
local HandRig = require(Shared.HandRig)
-- Manos realistas (MPFB2/MakeHuman, build_real_hands.py): una malla posada por variante de agarre
-- (HandR_Real; HandL_Fore en guardamanos; HandL_Pistol envolviendo la pistola) + muñeca y eje del antebrazo.
local RealHands = require(Shared.RealHands) :: any
type HandTpl = { Part: BasePart, Rest: CFrame, Size: Vector3 }
local handTpl: { [string]: HandTpl }? = nil
local loggedHands = false
local function loadHandTemplates(): { [string]: HandTpl }?
	if handTpl ~= nil then
		return if next(handTpl) then handTpl else nil
	end
	local t: { [string]: HandTpl } = {}
	handTpl = t
	local assets = Root:FindFirstChild("Assets")
	local root = assets and assets:FindFirstChild("GGHands")
	if not root then
		return nil
	end
	local byName: { [string]: BasePart } = {}
	for _, d in root:GetDescendants() do
		if d:IsA("BasePart") then
			byName[d.Name] = d
		end
	end
	local o, x, u = byName.Hand_O, byName.Hand_X, byName.Hand_U
	if not (o and x and u) then
		return nil
	end
	local frame = CFrame.fromMatrix(o.Position, (x.Position - o.Position).Unit, (u.Position - o.Position).Unit)
	local unit = (x.Position - o.Position).Magnitude
	for name, mp in byName do
		if string.match(name, "^Hand[RL]_") then
			local rel = frame:ToObjectSpace(mp.CFrame)
			t[name] = { Part = mp, Rest = CFrame.new(rel.Position / unit) * rel.Rotation, Size = mp.Size / unit }
		end
	end
	return if next(t) then t else nil
end

-- marco de la primera articulación de una cadena (reflejado en X para la mano izquierda)
local function chainBase(ch: any, mirror: boolean): CFrame
	local b = ch.Base
	if mirror then
		return CFrame.fromMatrix(Vector3.new(-b[1], b[2], b[3]), Vector3.new(b[4], -b[5], -b[6]), Vector3.new(-b[7], b[8], b[9]), Vector3.new(-b[10], b[11], b[12]))
	end
	return CFrame.fromMatrix(Vector3.new(b[1], b[2], b[3]), Vector3.new(b[4], b[5], b[6]), Vector3.new(b[7], b[8], b[9]), Vector3.new(b[10], b[11], b[12]))
end

local function chainFrames(ch: any, mirror: boolean, ang: { number }): { CFrame }
	local out = {}
	local m = chainBase(ch, mirror)
	local sgn = if mirror then -1 else 1
	for i = 1, 3 do
		m = m * CFrame.Angles(0, (ang[i] or 0) * sgn, 0)
		out[i] = m
		m = m * CFrame.new(0, 0, -ch.Len[i])
	end
	return out
end
local armSides: { [string]: ArmSide } = {}

local GLOVE = Color3.fromRGB(38, 38, 40)
local PAD = Color3.fromRGB(62, 64, 66)
local SLEEVE = Color3.fromRGB(74, 80, 60)
local CUFF = Color3.fromRGB(60, 65, 48)
local CYL_Z = CFrame.Angles(0, math.pi / 2, 0) -- el eje del cilindro (X) pasa a ser Z

local function buildArms(): Model
	local uni = myItem("Uniform")
	local SLEEVE = if uni then uni.A:Lerp(Color3.fromRGB(74, 80, 60), 0.25) else SLEEVE
	local m = Instance.new("Model")
	m.Name = "GGArms"
	local function part(name: string, size: Vector3, color: Color3, mat: Enum.Material, shape: Enum.PartType?): Part
		local p = Instance.new("Part")
		p.Name = name
		if shape then
			p.Shape = shape
		end
		p.Size = size
		p.Color = color
		p.Material = mat
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Parent = m
		return p
	end
	local CYL = Enum.PartType.Cylinder
	local BALL = Enum.PartType.Ball
	local tpl = loadHandTemplates()
	if not loggedHands then
		loggedHands = true
		local n = 0
		for _ in tpl or {} do
			n += 1
		end
		print(string.format("[GunGame] Manos: %s (%d mallas)", if tpl then "guantes 3D" else "simples (sin plantillas GGHands)", n))
	end
	for _, side in { "R", "L" } do
		local s = if side == "R" then 1 else -1
		local hand: { ArmPiece } = {}
		local function add(p: BasePart, offset: CFrame)
			table.insert(hand, { Part = p, Offset = offset })
		end
		if tpl then
			-- guante modelado: palma/dorso y puño fijos; 15 falanges articuladas
			local fingers: { FingerPiece } = {}
			local function mesh(name: string): BasePart?
				local e = tpl[name]
				if not e then
					return nil
				end
				local c = e.Part:Clone()
				for _, ch in c:GetChildren() do
					if not ch:IsA("SurfaceAppearance") then
						ch:Destroy()
					end
				end
				c.Size = e.Size
				c.Anchored = true
				c.CanCollide = false
				c.CanQuery = false
				c.CanTouch = false
				c.CastShadow = false
				c.Parent = m
				return c
			end
			for _, nm in { "Palm", "Wrist" } do
				local c = mesh("Hand" .. side .. "_" .. nm)
				if c then
					add(c, tpl["Hand" .. side .. "_" .. nm].Rest)
				end
			end
			for ci, ch in HandRig.Chains do
				local rest = chainFrames(ch, side == "L", { 0, 0, 0 })
				for i = 1, 3 do
					local name = "Hand" .. side .. "_" .. ch.Mesh[i]
					local c = mesh(name)
					if c then
						local pc = { Part = c, Offset = tpl[name].Rest }
						table.insert(hand, pc)
						table.insert(fingers, { Piece = pc, Chain = ci, Index = i, Local = rest[i]:Inverse() * tpl[name].Rest })
					end
				end
			end
			-- manos realistas: variantes posadas completas (sustituyen palma y falanges)
			local real: { [string]: ArmPiece } = {}
			for _, nm in (if side == "R" then { "Real" } else { "Fore", "Pistol" }) do
				local full = "Hand" .. side .. "_" .. nm
				local c = mesh(full)
				if c then
					real[nm] = { Part = c, Offset = tpl[full].Rest }
				end
			end
			local sleeve: { ArmPiece } = {}
			for _, nm in { "Sleeve", "Watch" } do
				local c = mesh("Hand" .. side .. "_" .. nm)
				if c then
					table.insert(sleeve, { Part = c, Offset = tpl["Hand" .. side .. "_" .. nm].Rest })
				end
			end
			local hasSleeve = #sleeve > 0
			if side == "L" and not hasSleeve then
				add(part("Watch", Vector3.new(0.09, 0.2, 0.2), Color3.fromRGB(20, 20, 22), Enum.Material.SmoothPlastic, CYL), CFrame.new(-0.08, 0.07, 0.4) * CFrame.Angles(0, 0, math.rad(-60)))
			end
			local lower = part("Lower" .. side, Vector3.new(1, 0.34, 0.34), SLEEVE, Enum.Material.SmoothPlastic, CYL)
			local upper = part("Upper" .. side, Vector3.new(1, 0.42, 0.42), SLEEVE, Enum.Material.SmoothPlastic, CYL)
			local cuff = part("Cuff" .. side, Vector3.new(0.2, 0.47, 0.47), CUFF, Enum.Material.SmoothPlastic, CYL)
			if hasSleeve then
				lower.Name, upper.Name, cuff.Name = "Off" .. side .. "1", "Off" .. side .. "2", "Off" .. side .. "3"
			end
			local mag: BasePart? = nil
			if side == "L" then
				mag = part("Mag", Vector3.new(0.14, 0.42, 0.24), Color3.fromRGB(28, 28, 30), Enum.Material.Metal)
			end
			armSides[side] = { Hand = hand, Lower = lower, Upper = upper, Cuff = cuff, Mag = mag, Fingers = fingers, Sleeve = if hasSleeve then sleeve else nil, Real = if next(real) then real else nil }
			continue
		end
		-- dorso de la mano y protección de nudillos
		add(part("Back" .. side, Vector3.new(0.13, 0.36, 0.34), GLOVE, Enum.Material.SmoothPlastic), CFrame.new(0.12 * s, 0, 0.03))
		add(part("Pad" .. side, Vector3.new(0.05, 0.3, 0.14), PAD, Enum.Material.SmoothPlastic), CFrame.new(0.195 * s, 0.01, -0.07))
		-- palma (cierra el puño por detrás de la empuñadura)
		add(part("Palm" .. side, Vector3.new(0.24, 0.34, 0.1), GLOVE, Enum.Material.SmoothPlastic), CFrame.new(0.02 * s, 0, 0.13))
		-- dedos que rodean la empuñadura (cilindros horizontales delante) con las yemas curvadas
		local fingerYs = if side == "R" then { 0.05, -0.04, -0.13 } else { 0.13, 0.04, -0.05, -0.14 }
		for i, y in fingerYs do
			add(part("Finger" .. side .. i, Vector3.new(0.27, 0.095, 0.095), GLOVE, Enum.Material.SmoothPlastic, CYL), CFrame.new(0.03 * s, y, -0.13))
			add(part("Tip" .. side .. i, Vector3.new(0.1, 0.1, 0.1), GLOVE, Enum.Material.SmoothPlastic, BALL), CFrame.new(-0.1 * s, y, -0.07))
		end
		if side == "R" then
			-- índice estirado hacia el gatillo
			add(part("Index" .. side, Vector3.new(0.22, 0.085, 0.085), GLOVE, Enum.Material.SmoothPlastic, CYL), CFrame.new(0.0, 0.14, -0.2) * CYL_Z)
		end
		-- pulgar por el otro lado del agarre
		add(part("Thumb" .. side, Vector3.new(0.24, 0.1, 0.1), GLOVE, Enum.Material.SmoothPlastic, CYL), CFrame.new(-0.09 * s, 0.15, -0.02) * CYL_Z * CFrame.Angles(0, 0, math.rad(-12)))
		-- puño del guante
		add(part("Wrist" .. side, Vector3.new(0.16, 0.31, 0.31), GLOVE, Enum.Material.SmoothPlastic, CYL), CFrame.new(0.07 * s, -0.02, 0.26) * CYL_Z)
		if side == "L" then
			-- reloj en la muñeca izquierda
			add(part("Watch", Vector3.new(0.09, 0.2, 0.2), Color3.fromRGB(20, 20, 22), Enum.Material.SmoothPlastic, CYL), CFrame.new(-0.08, 0.07, 0.4) * CFrame.Angles(0, 0, math.rad(-60)))
		end
		local lower = part("Lower" .. side, Vector3.new(1, 0.34, 0.34), SLEEVE, Enum.Material.SmoothPlastic, CYL)
		local upper = part("Upper" .. side, Vector3.new(1, 0.42, 0.42), SLEEVE, Enum.Material.SmoothPlastic, CYL)
		local cuff = part("Cuff" .. side, Vector3.new(0.2, 0.47, 0.47), CUFF, Enum.Material.SmoothPlastic, CYL)
		local mag: BasePart? = nil
		if side == "L" then
			-- cargador que aparece en la mano durante la recarga
			mag = part("Mag", Vector3.new(0.14, 0.42, 0.24), Color3.fromRGB(28, 28, 30), Enum.Material.Metal)
		end
		armSides[side] = { Hand = hand, Lower = lower, Upper = upper, Cuff = cuff, Mag = mag }
	end
	-- luz de relleno suave para que brazos y arma no queden negros en mapas oscuros
	local lp = part("VMLight", Vector3.new(0.1, 0.1, 0.1), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic)
	lp.Transparency = 1
	local light = Instance.new("PointLight")
	light.Range = 6
	light.Brightness = 2.2
	light.Color = Color3.fromRGB(255, 236, 214)
	light.Shadows = false
	light.Parent = lp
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
	local mz = vm:FindFirstChild("Muzzle", true)
	local mzPos = if mz and mz:IsA("Attachment") then mz.WorldPosition elseif mz and mz:IsA("BasePart") then mz.Position else nil
	vmLen = if mzPos then math.clamp(math.abs(vm:GetPivot():PointToObjectSpace(mzPos).Z), 0.5, 4) else 1.5
	local camo = myItem("Camo")
	WeaponRig.ApplyCamo(vm :: Model, camo)
	if vmL then
		WeaponRig.ApplyCamo(vmL :: Model, camo)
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
		-- armas pesadas suenan más graves al sacarlas; las ligeras, más agudas
		Audio.Play("Equip", math.clamp(1.12 - (1 - (def.MoveMult or 1)) * 2.2, 0.82, 1.15))
		if isLevelUp then
			Effects.LevelUpFlash(def.Color)
		end
	end
	Cam.AimFov = def.AimFov
	if def.Mode == "knives" and Weapon.KnifeOut then
		setKnife(false) -- el nivel final ya son cuchillos
	end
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
	if Weapon.KnifeOut then
		return
	end
	local def = Weapon.Def
	if not canAct() or os.clock() < reloadUntil or Weapon.Ammo >= def.Mag or def.Reload <= 0 then
		return
	end
	reloadUntil = os.clock() + def.Reload
	burstLeft = 0
	chargeStart = nil
	Weapon.Charge:Fire(0)
	Remotes.Event("Action"):FireServer("Reload")
	-- el sonido de recarga se ajusta a la duración de la recarga de cada arma
	Audio.Play("Reload", math.clamp(1.6 / math.max(def.Reload, 0.5), 0.75, 1.25))
	-- chasquido al encajar el cargador, en el mismo instante que el golpe de la animación (74 %)
	if (WeaponHold.For(def.Id, 2).Reload or "mag") == "mag" then
		local started = reloadUntil
		task.delay(def.Reload * 0.74, function()
			if reloadUntil == started and Weapon.Def == def then
				Audio.Play("Equip", 1.35, 0.7)
			end
		end)
	end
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
	if Weapon.KnifeOut then
		return
	end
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
					Effects.Impact(r.Position, r.Normal, def.Color, false, r.Material)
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
	if Weapon.Ammo > 0 and Weapon.Ammo <= 3 and def.Mag >= 8 then
		-- aviso sonoro de cargador casi vacío (la cifra roja del HUD es su gemelo visual)
		Audio.Play("Empty", 1.6, 0.35)
	end
	Effects.MuzzleFlash(muzzleCF(), def)
	Audio.Play("Fire_" .. def.Id, 1 + (rng:NextNumber() - 0.5) * 0.1)
	local ms = if State.Settings.ReducedMotion then 0.5 else 1
	local nowR = os.clock()
	recoilN = if nowR - recoilPrev > 0.35 then 0 else recoilN + 1
	recoilPrev = nowR
	local side = recoilPattern(def.Id, recoilN) * 0.85 + (rng:NextNumber() - 0.5) * 2 * 0.15
	Cam.Kick(def.Recoil * (1 - aimBlend * 0.45) * ms, side * def.Recoil * 0.25 * ms)
	kickZ = math.min(kickZ + 0.12 * def.Recoil, 0.6)
	kickRot = math.min(kickRot + math.rad(2.5) * def.Recoil, math.rad(14))
	kickRoll = math.clamp(kickRoll + (rng:NextNumber() - 0.5) * math.rad(4) * def.Recoil, -math.rad(8), math.rad(8))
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

setKnife = function(on: boolean, silent: boolean?)
	if on and Weapon.Def.Mode == "knives" then
		return
	end
	if Weapon.KnifeOut == on then
		return
	end
	Weapon.KnifeOut = on
	;(Input :: any).KnifeOn = on
	if Input.RefreshTouch then
		Input.RefreshTouch()
	end
	if knifeVM then
		knifeVM:Destroy()
		knifeVM = nil
	end
	if on then
		local tpl = weaponsFolder():FindFirstChild(GameConfig.KnifeModel) :: Model?
		if tpl then
			knifeVM = prepVM(tpl, "GGKnifeVM")
		end
		knifeT, knifeAtkT = 0, 1
		Cam.Aiming = false
		chargeStart = nil
		burstLeft = 0
		Weapon.Charge:Fire(0)
	else
		equipT = 0
	end
	if not silent then
		Audio.Play("Equip", if on then 1.3 else 1)
		Remotes.Event("Action"):FireServer("Knife", on)
	end
end
Weapon.SetKnife = setKnife

local function knifeAttack()
	if not canAct() or knifeT < 0.8 or os.clock() - lastMelee < GameConfig.MeleeCooldown then
		return
	end
	lastMelee = os.clock()
	knifeAtkT = 0
	knifeDir = -knifeDir
	Audio.Play("Melee", 1 + (math.random() - 0.5) * 0.1)
	local look = camera.CFrame.LookVector
	local side = knifeDir
	task.delay(0.09, function()
		Effects.Slash(camera.CFrame.Position + camera.CFrame.LookVector * 3, camera.CFrame.LookVector, side)
	end)
	Remotes.Event("Action"):FireServer("Melee", look)
end

local function onAction(name: string, began: boolean)
	local def = Weapon.Def
	if name == "Reload" and began then
		Weapon.Reload()
	elseif name == "Melee" and began then
		if def.Mode == "knives" then
			melee()
		elseif canAct() then
			setKnife(not Weapon.KnifeOut)
		end
	elseif name == "Fire" and Weapon.KnifeOut then
		if began then
			knifeAttack()
		end
	elseif name == "Crouch" then
		if began then
			-- agacharse mientras se esprinta = deslizamiento corto (0,6 s) con enfriamiento
			local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
			local now = os.clock()
			if Cam.Sprinting and hum and hum.MoveDirection.Magnitude > 0.1 and hum.FloorMaterial ~= Enum.Material.Air and now >= slideReady then
				slideUntil = now + GameConfig.SlideTime
				slideReady = now + GameConfig.SlideTime + GameConfig.SlideCooldown
				speedNow = GameConfig.SprintSpeed * GameConfig.SlideBoost
				;(Cam :: any).SlideUntil = slideUntil
				Audio.Play("Land", 0.8)
			end
		end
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
	if os.clock() < slideUntil and moving then
		-- deslizamiento: parte rápido y frena hasta la velocidad agachado
		local k = (slideUntil - os.clock()) / GameConfig.SlideTime
		speedNow = target + (GameConfig.SprintSpeed * GameConfig.SlideBoost - target) * k
	elseif not moving then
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
	if not vm then
		return
	end
	-- los brazos se reconstruyen si faltan (p. ej. al reaparecer el personaje se destruyen)
	if not arms or not armSides.R then
		arms = buildArms()
	end
	if (arms :: Model).Parent ~= camera then
		(arms :: Model).Parent = camera
	end
	local def = Weapon.Def
	local aiming = Cam.Aiming and os.clock() >= reloadUntil and meleeT >= 1
	aimBlend += ((if aiming then 1 else 0) - aimBlend) * math.min(1, dt * 14)
	equipT = math.min(1, equipT + dt / 0.35)
	meleeT = math.min(1, meleeT + dt / 0.35)
	kickZ += (0 - kickZ) * math.min(1, dt * 14)
	kickRot += (0 - kickRot) * math.min(1, dt * 12)
	kickRoll += (0 - kickRoll) * math.min(1, dt * 10)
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
	local short = vmLen < 1.25
	local hold = WeaponHold.For(def.Id, vmLen)
	local hp = hold.Hip :: { number }
	local hip = if short
		then CFrame.Angles(0, math.rad(hp[4]), 0) * CFrame.new(hp[1], hp[2], hp[3])
		else CFrame.new(hp[1], hp[2], hp[3]) * CFrame.Angles(0, math.rad(hp[4]), math.rad(hp[5]))
	local ads = CFrame.new(0, -sightY, hold.AdsZ :: number)
	local fix = if hold.Fix then CFrame.Angles(math.rad(hold.Fix[1]), math.rad(hold.Fix[2]), math.rad(hold.Fix[3])) else CFrame.identity
	local style = hold.Reload or "mag"
	local base = hip:Lerp(ads, aimBlend)
	local sway = CFrame.new(swayX * (1 - aimBlend * 0.8), swayY * (1 - aimBlend * 0.8), 0) * CFrame.Angles(swayY * 0.6, swayX * 0.8, 0)
	-- correr: bajar y girar el arma
	local sprintPose = if Cam.Sprinting and aimBlend < 0.1 then CFrame.new(0.1, -0.15, 0.1) * CFrame.Angles(math.rad(-12), math.rad(35), math.rad(10)) else CFrame.identity
	-- equipar: sube desde abajo
	local e = 1 - (1 - equipT) ^ 3
	local equipPose = CFrame.new(0, -1.2 * (1 - e), 0) * CFrame.Angles(math.rad(-50) * (1 - e), 0, 0)
	-- balanceo al caminar y respiración (menos al apuntar)
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local speed = 0
	if hrp and hum and hum.FloorMaterial ~= Enum.Material.Air then
		local v = hrp.AssemblyLinearVelocity
		speed = Vector3.new(v.X, 0, v.Z).Magnitude
	end
	bobT += dt * speed * 0.55
	local amp = math.clamp(speed / 16, 0, 1.4) * (1 - aimBlend * 0.85) * ms
	-- paso en forma de ocho, más suave al apuntar
	local bob = CFrame.new(math.sin(bobT) * 0.022 * amp, -math.abs(math.cos(bobT)) * 0.028 * amp, 0) * CFrame.Angles(math.abs(math.cos(bobT)) * 0.012 * amp, math.sin(bobT) * 0.01 * amp, math.sin(bobT) * 0.02 * amp)
	-- inclinación al moverse de lado
	local side = 0
	if hrp then
		side = camera.CFrame.RightVector:Dot(hrp.AssemblyLinearVelocity) / 16
	end
	strafeTilt += (math.clamp(side, -1, 1) - strafeTilt) * math.min(1, dt * 8)
	local tilt = CFrame.new(-strafeTilt * 0.03 * (1 - aimBlend * 0.7), 0, 0) * CFrame.Angles(0, 0, -strafeTilt * math.rad(5) * (1 - aimBlend * 0.7))
	-- golpe al aterrizar
	local inAir = hum ~= nil and hum.FloorMaterial == Enum.Material.Air
	if wasAir and not inAir then
		landKick = 1
	end
	wasAir = inAir
	landKick = math.max(0, landKick - dt * 4)
	local lk = math.sin(landKick * math.pi) * landKick
	local landPose = CFrame.new(0, -0.07 * lk, 0.03 * lk) * CFrame.Angles(math.rad(-5) * lk, 0, 0)
	-- pared delante: el arma se recoge en vez de atravesarla
	wallParams.FilterDescendantsInstances = { char :: any, vm :: any, arms :: any, vmL :: any }
	local reach = vmLen + 1.1
	local hit = workspace:Raycast(camera.CFrame.Position, camera.CFrame.LookVector * reach, wallParams)
	local wallT = if hit then math.clamp((reach - hit.Distance) / (vmLen * 0.9), 0, 1) else 0
	wallBlend += (wallT - wallBlend) * math.min(1, dt * 10)
	local wb = wallBlend * wallBlend * (3 - 2 * wallBlend)
	local wallPose = CFrame.new(0.1 * wb, -0.12 * wb, 0.55 * wb) * CFrame.Angles(math.rad(38) * wb, math.rad(22) * wb, math.rad(-10) * wb)
	local clock = os.clock()
	local breathe = CFrame.new(0, math.sin(clock * 1.7) * 0.006 * (1 - aimBlend * 0.7), 0) * CFrame.Angles(math.sin(clock * 1.3) * 0.004 * (1 - aimBlend * 0.7), 0, 0)
	-- recarga: el arma se inclina hacia la izquierda y la mano izquierda cambia el cargador
	local reloadPose = CFrame.identity
	local rt: number? = nil
	if clock < reloadUntil and def.Reload > 0 then
		rt = math.clamp(1 - (reloadUntil - clock) / def.Reload, 0, 1)
		local k = math.sin((rt :: number) * math.pi)
		-- la inclinación depende del mecanismo: cargador (gira a la izquierda), cartuchos (de lado
		-- con la ventana hacia arriba), basculante (boca abajo), tambor (de lado) o cohete (bajado)
		if style == "shell" then
			reloadPose = CFrame.new(0.04 * k, -0.1 * k, 0.04 * k) * CFrame.Angles(math.rad(6) * k, math.rad(-4) * k, math.rad(-22) * k)
		elseif style == "break" then
			reloadPose = CFrame.new(0, -0.12 * k, 0.1 * k) * CFrame.Angles(math.rad(-38) * k, 0, math.rad(8) * k)
		elseif style == "revolver" then
			reloadPose = CFrame.new(-0.1 * k, 0.04 * k, 0.05 * k) * CFrame.Angles(math.rad(12) * k, 0, math.rad(55) * k)
		elseif style == "rocket" then
			reloadPose = CFrame.new(0.05 * k, -0.35 * k, 0.15 * k) * CFrame.Angles(math.rad(-18) * k, 0, math.rad(-6) * k)
		else
			reloadPose = CFrame.new(-0.05 * k, -0.22 * k, 0.08 * k) * CFrame.Angles(math.rad(-14) * k, math.rad(-8) * k, math.rad(28) * k)
		end
	end
	-- contacto: empuje hacia delante
	local m = math.sin(meleeT * math.pi)
	local meleePose = CFrame.new(-0.3 * m, 0.1 * m, -0.9 * m) * CFrame.Angles(0, math.rad(25) * m, 0)
	-- carga: vibración
	local chargePose = CFrame.identity
	if chargeStart then
		local c = math.clamp((clock - chargeStart) / (def.ChargeTime or 1), 0, 1)
		Weapon.Charge:Fire(c)
		chargePose = CFrame.new((math.random() - 0.5) * 0.01 * c, (math.random() - 0.5) * 0.01 * c, 0)
	end
	local kick = CFrame.new(0, 0, kickZ) * CFrame.Angles(kickRot, 0, kickRoll)
	local final: CFrame
	local handR: CFrame
	local handL: CFrame
	local showMag = false
	local knifeOn = Weapon.KnifeOut and knifeVM ~= nil
	if knifeOn then
		-- cuchillo: sacar (0,3 s, sube girando desde abajo), reposo con la hoja al frente y ataque en tres
		-- tiempos: preparación 0–20 %, tajo 20–45 %, recuperación 45–100 % (0,42 s en total)
		knifeT = math.min(1, knifeT + dt / 0.3)
		knifeAtkT = math.min(1, knifeAtkT + dt / 0.42)
		local ke = 1 - (1 - knifeT) ^ 3
		local kEquip = CFrame.new(0.25 * (1 - ke), -0.9 * (1 - ke), 0.2 * (1 - ke)) * CFrame.Angles(math.rad(-70) * (1 - ke), 0, math.rad(40) * (1 - ke))
		local idle = CFrame.new(0.52, -0.58, -1.0) * CFrame.Angles(math.rad(-6), math.rad(14), math.rad(-28))
		local wind, strike
		if knifeDir > 0 then
			-- tajo lateral de derecha a izquierda
			wind = CFrame.new(0.75, -0.35, -0.85) * CFrame.Angles(math.rad(10), math.rad(45), math.rad(-60))
			strike = CFrame.new(-0.25, -0.5, -1.45) * CFrame.Angles(math.rad(-15), math.rad(-35), math.rad(-10))
		else
			-- estocada al frente
			wind = CFrame.new(0.4, -0.8, -0.7) * CFrame.Angles(math.rad(-30), math.rad(10), math.rad(-18))
			strike = CFrame.new(0.08, -0.38, -1.7) * CFrame.Angles(math.rad(4), math.rad(-4), math.rad(-25))
		end
		local function ease(x: number): number
			x = math.clamp(x, 0, 1)
			return x * x * (3 - 2 * x)
		end
		local t = knifeAtkT
		local pose = if t < 0.2
			then idle:Lerp(wind, ease(t / 0.2))
			elseif t < 0.45 then wind:Lerp(strike, 1 - (1 - (t - 0.2) / 0.25) ^ 3)
			else strike:Lerp(idle, ease((t - 0.45) / 0.55))
		final = camera.CFrame * pose * sway * bob * breathe * sprintPose:Lerp(CFrame.identity, 0.5) * kEquip
		;(knifeVM :: Model):PivotTo(final)
		vm:PivotTo(final * CFrame.new(0, -40, 0)) -- el arma de fuego queda guardada
		handR = final * CFrame.new(0, 0.05, 0.2) * CFrame.Angles(math.rad(-6), 0, 0)
		-- izquierda baja y relajada, casi fuera de pantalla
		handL = camera.CFrame * CFrame.new(-0.75, -1.3, -0.75) * CFrame.Angles(math.rad(70), math.rad(-10), math.rad(25))
	elseif def.Mode == "knives" and vmL then
		-- cuchillos dobles: uno en cada mano, hoja hacia delante; cada ataque alterna de mano
		swingT = math.min(1, swingT + dt / 0.28)
		local s = math.sin(swingT * math.pi)
		local common = sway * bob * breathe * sprintPose * equipPose
		local function pose(side: number): CFrame
			local active = side == swingSide and swingT < 1
			local k = if active then s else 0
			-- reposo: cuchillo bajo y algo girado; ataque: estocada en diagonal hacia el centro
			return camera.CFrame * CFrame.new(0.5 * side - 0.36 * side * k, -0.6 + 0.2 * k, -1.2 - 0.7 * k)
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
		final = camera.CFrame * base * sway * bob * tilt * landPose * breathe * wallPose * sprintPose * equipPose * reloadPose * meleePose * chargePose * kick
		vm:PivotTo(final * fix)
		-- mano derecha en la empuñadura; izquierda en el guardamanos (Fore) con la palma por debajo
		local fore = vm:FindFirstChild("Fore", true) :: BasePart?
		local support = if fore then fore.CFrame else final * CFrame.new(0, -0.05, -0.9)
		if hold.Fore then
			local f = hold.Fore :: { number }
			support = final * fix * CFrame.new(f[1], f[2], f[3])
		end
		-- origen de la mano = centro de la empuñadura a la altura de los nudillos; la empuñadura cae
		-- hacia atrás (inclinación de pistola/rifle), así que la mano gira con ella
		handR = final * CFrame.new(0, 0.05, 0.2) * CFrame.Angles(math.rad(-6), 0, 0)
		if short then
			-- pistola: la izquierda envuelve los dedos de la derecha desde el lado izquierdo
			handL = handR * CFrame.new(-0.05, -0.07, -0.03) * CFrame.Angles(0, math.rad(-20), math.rad(4))
		else
			-- guardamanos horizontal: eje de agarre de la mano (Y) hacia delante, palma hacia arriba,
			-- dedos por debajo hacia la derecha y cerrándose por el lado derecho
			local fp = support.Position - final.UpVector * 0.02
			handL = CFrame.fromMatrix(fp, final.UpVector, -final.LookVector, -final.RightVector) * CFrame.Angles(0, 0, math.rad(-12)) * CFrame.Angles(0, math.rad(-90), 0)
			if hold.LeftGrip == "fist" then
				-- empuñadura delantera vertical: la izquierda se cierra como la derecha en la trasera
				handL = CFrame.new(support.Position) * final.Rotation * CFrame.Angles(math.rad(-6), 0, 0)
					* CFrame.new(-0.05, -0.07, -0.03) * CFrame.Angles(0, math.rad(-20), math.rad(4))
			end
		end
		local function ease(x: number): number
			x = math.clamp(x, 0, 1)
			return x * x * (3 - 2 * x)
		end
		if rt and style ~= "mag" then
			local t = rt :: number
			local rest = handL
			local pouch = final * CFrame.new(-0.35, -0.8, 0.15) * CFrame.Angles(math.rad(30), 0, 0)
			if style == "shell" then
				-- tres cartuchos por la ventana de carga (abajo) y golpe de corredera al final
				local port = final * CFrame.new(0.02, -0.2, -0.42) * CFrame.Angles(math.rad(-10), 0, math.rad(25))
				if t < 0.78 then
					local c = (t / 0.78 * 3) % 1
					handL = if c < 0.5 then pouch:Lerp(port, ease(c / 0.5)) else port:Lerp(pouch, ease((c - 0.5) / 0.5))
					if t < 0.08 then
						handL = rest:Lerp(pouch, ease(t / 0.08))
					end
				else
					-- corredera: la mano vuelve al guardamanos y tira hacia atrás y adelante
					local c = (t - 0.78) / 0.22
					local back = rest * CFrame.new(0, 0, 0.28)
					handL = if c < 0.35 then pouch:Lerp(rest, ease(c / 0.35)) elseif c < 0.65 then rest:Lerp(back, ease((c - 0.35) / 0.3)) else back:Lerp(rest, ease((c - 0.65) / 0.35))
				end
			elseif style == "break" then
				local breech = final * CFrame.new(-0.02, 0.08, -0.3) * CFrame.Angles(math.rad(-60), 0, 0)
				handL = if t < 0.3 then rest:Lerp(pouch, ease(t / 0.3)) elseif t < 0.6 then pouch:Lerp(breech, ease((t - 0.3) / 0.3)) else breech:Lerp(rest, ease((t - 0.6) / 0.4))
			elseif style == "revolver" then
				local cyl = final * CFrame.new(-0.1, 0.12, -0.28) * CFrame.Angles(0, 0, math.rad(-35))
				handL = if t < 0.25 then rest:Lerp(cyl, ease(t / 0.25)) elseif t < 0.5 then cyl:Lerp(pouch, ease((t - 0.25) / 0.25)) elseif t < 0.75 then pouch:Lerp(cyl, ease((t - 0.5) / 0.25)) else cyl:Lerp(rest, ease((t - 0.75) / 0.25))
			elseif style == "rocket" then
				local front = final * CFrame.new(0, 0.12, -vmLen * 0.92) * CFrame.Angles(math.rad(-80), 0, 0)
				local back = final * CFrame.new(-0.4, -0.9, -0.2)
				handL = if t < 0.35 then rest:Lerp(back, ease(t / 0.35)) elseif t < 0.7 then back:Lerp(front, ease((t - 0.35) / 0.35)) else front:Lerp(rest, ease((t - 0.7) / 0.3))
			end
		elseif rt then
			-- 0–18 % mano al cargador · 18–40 % lo saca hacia abajo · 40–50 % cargador nuevo
			-- 50–72 % lo sube · 72–80 % golpe para encajarlo · 80–100 % vuelve al guardamanos
			local well = final * CFrame.new(-0.02, -0.5, -0.32) * CFrame.Angles(0, 0, math.rad(-15))
			local away = well * CFrame.new(-0.25, -1.0, 0.35) * CFrame.Angles(math.rad(25), 0, 0)
			local function ease(x: number): number
				x = math.clamp(x, 0, 1)
				return x * x * (3 - 2 * x)
			end
			local t = rt :: number
			if t < 0.18 then
				handL = handL:Lerp(well, ease(t / 0.18))
			elseif t < 0.4 then
				handL = well:Lerp(away, ease((t - 0.18) / 0.22))
				showMag = true
			elseif t < 0.5 then
				handL = away
				showMag = true
			elseif t < 0.72 then
				handL = away:Lerp(well, ease((t - 0.5) / 0.22))
				showMag = true
			elseif t < 0.8 then
				handL = well * CFrame.new(0, 0.07 * math.sin((t - 0.72) / 0.08 * math.pi), 0)
			else
				handL = well:Lerp(handL, ease((t - 0.8) / 0.2))
			end
		end
		if meleeT < 1 then
			handL = final * CFrame.new(-0.5, 0, -0.6 - 0.6 * m)
		end
	end
	if aimBlend > 0.01 and not knifeOn then
		-- al apuntar la empuñadura apenas se ve y los nudillos asomaban sobre la mira: las manos bajan
		-- un poco (siguen solapando la empuñadura) para dejar la línea de mira despejada
		-- armas con la mira baja (escopetas sin pistolete: SightY < 0.6) tienen la empuñadura casi a la
		-- altura del ojo, así que la mano baja lo que falte hasta quedar por debajo de la línea de mira
		local need = (if short then 0.2 else 0.14) + math.max(0, 0.6 - sightY)
		local drop = camera.CFrame.UpVector * (-need * aimBlend)
		handR = handR + drop
		handL = handL + drop * (if short then 1 else 0.5)
	end
	local elbowR = (camera.CFrame * CFrame.new(0.95, -2.0, -0.75)).Position
	local elbowL = (camera.CFrame * CFrame.new(-0.45, -2.05, -0.85)).Position
	-- coloca guante (piezas fijas respecto a la mano) y antebrazo (de la muñeca al codo, fuera de pantalla)
	-- poses de los dedos: agarre, índice en el gatillo (se contrae al disparar y sale al correr),
	-- dedos abiertos al cambiar el cargador, cierre progresivo al sacar el arma y leve movimiento en reposo
	local function fingerPose(sd: ArmSide, side: string)
		local fingers = sd.Fingers
		if not fingers then
			return
		end
		local P = HandRig.Poses
		local open = 0
		if side == "L" and rt then
			local t = rt :: number
			open = if t < 0.18 then t / 0.18 elseif t < 0.8 then 0 else 1 - (t - 0.8) / 0.2
			open = math.clamp(open, 0, 1)
		end
		open = math.max(open, 1 - e)
		local shotPull = math.clamp(1 - (clock - lastShot) / 0.12, 0, 1)
		local frames: { [number]: { CFrame } } = {}
		for _, f in fingers do
			local fr = frames[f.Chain]
			if not fr then
				local ch = HandRig.Chains[f.Chain]
				local n = ch.Name
				local grip = (P.Grip :: any)[n]
				local relax = (P.Relax :: any)[n]
				local ang = { grip[1], grip[2], grip[3] }
				if side == "R" and n == "I" and def.Mode ~= "knives" and not knifeOn then
					local tr = (P.Trigger :: any).I
					local off = if Cam.Sprinting and aimBlend < 0.1 then 1 else 0
					ang = { tr[1] * (1 - 0.6 * off), tr[2] * (1 - 0.7 * off) + 0.35 * shotPull, tr[3] * (1 - 0.7 * off) + 0.2 * shotPull }
				end
				if side == "L" and not short and n ~= "T" then
					ang = { ang[1] * 0.72, ang[2] * 0.72, ang[3] * 0.72 }
				end
				local wob = math.sin(clock * 0.9 + f.Chain * 1.7) * 0.025 * (1 - aimBlend)
				for i = 1, 3 do
					ang[i] = ang[i] + (relax[i] - ang[i]) * open + wob
				end
				fr = chainFrames(ch, side == "L", ang)
				frames[f.Chain] = fr
			end
			f.Piece.Offset = fr[f.Index] * f.Local
		end
	end
	fingerPose(armSides.R, "R")
	fingerPose(armSides.L, "L")
	local function limb(sd: ArmSide, h: CFrame, elbow: Vector3, s: number)
		if sd.Real and aimBlend > 0.01 and not knifeOn then
			-- al apuntar el arma queda justo bajo el ojo y los antebrazos (que salen hacia la cámara)
			-- cruzaban la mira: se gira cada mano sobre su agarre hasta que su antebrazo apunte hacia
			-- abajo en pantalla. Funciona igual para cualquier malla porque usa la dirección real
			local want0 = if s > 0 then "Real" elseif vmLen < 1.25 or hold.LeftGrip == "fist" then "Pistol" else "Fore"
			local inf = RealHands["Hand" .. (if s > 0 then "R" else "L") .. "_" .. want0]
			if inf then
				local d = h:VectorToWorldSpace(Vector3.new(inf.Fore[1], inf.Fore[2], inf.Fore[3])).Unit
				local up = camera.CFrame.UpVector
				local d2 = (d - up * (1.4 * aimBlend)).Unit
				local axis = d:Cross(d2)
				if axis.Magnitude > 1e-4 then
					local ang = math.acos(math.clamp(d:Dot(d2), -1, 1))
					h = CFrame.new(h.Position) * CFrame.fromAxisAngle(axis.Unit, ang) * h.Rotation
				end
			end
		end
		for _, pc in sd.Hand do
			pc.Part.CFrame = h * pc.Offset
		end
		local wrist = (h * CFrame.new(0.07 * s, -0.02, 0.33)).Position
		local foreDir: Vector3? = nil
		if sd.Real then
			-- variante de agarre activa; las demás se esconden
			local want = if s > 0 then "Real" elseif vmLen < 1.25 or hold.LeftGrip == "fist" then "Pistol" else "Fore"
			if not sd.Real[want] then
				want = next(sd.Real) :: string
			end
			for k, pc in sd.Real do
				pc.Part.CFrame = if k == want then h * pc.Offset else CFrame.new(0, -1e4, 0)
			end
			local info = RealHands["Hand" .. (if s > 0 then "R" else "L") .. "_" .. want]
			if info then
				wrist = (h * CFrame.new(info.Wrist[1], info.Wrist[2], info.Wrist[3])).Position
				foreDir = h:VectorToWorldSpace(Vector3.new(info.Fore[1], info.Fore[2], info.Fore[3]))
			end
		end
		local dir = if foreDir then foreDir * 2 else elbow - wrist
		local len = math.max(dir.Magnitude, 0.5)
		local u = if dir.Magnitude > 0.01 then dir.Unit else Vector3.new(0, -1, 0)
		local function seg(p: BasePart, a0: number, a1: number)
			local p0 = wrist + u * len * a0
			local p1 = wrist + u * len * a1
			p.Size = Vector3.new((p1 - p0).Magnitude, p.Size.Y, p.Size.Z)
			p.CFrame = CFrame.lookAt((p0 + p1) / 2, p1) * CYL_Z
		end
		if sd.Real then
			-- la mano realista ya trae su antebrazo: sin mangas ni cilindros
			for _, pc in sd.Sleeve or {} do
				pc.Part.CFrame = CFrame.new(0, -1e4, 0)
			end
			sd.Lower.CFrame = CFrame.new(0, -1e4, 0)
			sd.Upper.CFrame = CFrame.new(0, -1e4, 0)
			sd.Cuff.CFrame = CFrame.new(0, -1e4, 0)
		elseif sd.Sleeve then
			local scf = CFrame.lookAt(wrist, wrist - u, h.UpVector)
			for _, pc in sd.Sleeve do
				pc.Part.CFrame = scf * pc.Offset
			end
			sd.Lower.CFrame = CFrame.new(0, -1e4, 0)
			sd.Upper.CFrame = CFrame.new(0, -1e4, 0)
			sd.Cuff.CFrame = CFrame.new(0, -1e4, 0)
		else
			seg(sd.Lower, 0, 0.55)
			seg(sd.Upper, 0.5, 1.2)
			local c = wrist + u * len * 0.52
			sd.Cuff.CFrame = CFrame.lookAt(c, c + u) * CYL_Z
		end
		if sd.Mag then
			sd.Mag.CFrame = h * CFrame.new(0.02, 0.3, -0.05) * CFrame.Angles(math.rad(-10), 0, 0)
		end
	end
	limb(armSides.R, handR, elbowR, 1)
	limb(armSides.L, handL, elbowL, -1)
	-- con mira telescópica la imagen la da la óptica: el arma y las manos no se dibujan dentro
	local scoped = aimBlend > 0.85 and not knifeOn and (def.Optic == "scope" or (def.Optic == nil and def.Category == "Precisión"))
	local hide = Cam.ThirdPerson or scoped
	local lp = (arms :: Model):FindFirstChild("VMLight") :: BasePart?
	if lp then
		lp.CFrame = camera.CFrame * CFrame.new(0.3, 0.5, -0.6)
		local light = lp:FindFirstChildOfClass("PointLight")
		if light then
			light.Enabled = not hide
		end
	end
	for _, p in (arms :: Model):GetChildren() do
		if p:IsA("BasePart") and p.Name ~= "VMLight" then
			local hidden = hide or (p.Name == "Mag" and not showMag)
			p.LocalTransparencyModifier = if hidden then 1 else 0
		end
	end
	for _, d in vm:GetDescendants() do
		if d:IsA("BasePart") then
			d.LocalTransparencyModifier = if hide or knifeOn then 1 else 0
		end
	end
	if knifeVM then
		for _, d in knifeVM:GetDescendants() do
			if d:IsA("BasePart") then
				d.LocalTransparencyModifier = if hide then 1 else 0
			end
		end
	end
end

-- envía la inclinación de la mirada al servidor (pose de brazos que ven los demás)
local lookSentAt, lookSent = 0, 0
local function sendLook()
	local now = os.clock()
	if now - lookSentAt < 0.1 then
		return
	end
	local pitch = math.asin(math.clamp(camera.CFrame.LookVector.Y, -1, 1))
	if math.abs(pitch - lookSent) < 0.04 then
		return
	end
	lookSentAt, lookSent = now, pitch
	Remotes.Unreliable("Look"):FireServer(pitch)
end

local function step(dt: number)
	if not active then
		return
	end
	sendLook()
	updateMovement(dt)
	Cam.Aiming = Input.IsHeld("Aim") and canAct() and not Cam.Sprinting and not Weapon.KnifeOut
	updateVM(dt)
	Weapon.Spread = currentSpread()
	if not canAct() then
		return
	end
	if Weapon.KnifeOut then
		if Input.IsHeld("Fire") then
			knifeAttack() -- mantener pulsado encadena tajos al ritmo del enfriamiento
		end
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
		setKnife(false, true)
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
	-- cambio de escalera (modo de partida o rotación): reequipar si el arma de este nivel cambió
	table.insert(WeaponConfig.Changed, function()
		local lv = math.clamp(Weapon.Level or 1, 1, WeaponConfig.Count())
		if WeaponConfig.Get(lv).Id ~= Weapon.Def.Id then
			Weapon.SetLevel(lv)
		else
			Weapon.Changed:Fire(Weapon.Def, lv)
		end
	end)
	-- al cambiar de camuflaje o uniforme, rehacer el arma y los brazos de primera persona
	local lastCosm = ""
	State.ProfileChanged:Connect(function(p)
		local e = p and p.Equipped
		local key = if e then tostring(e.Camo) .. "|" .. tostring(e.Uniform) else ""
		if key == lastCosm then
			return
		end
		local first = lastCosm == ""
		lastCosm = key
		if first or not vm or not Weapon.Def then
			return
		end
		if arms then
			(arms :: Model):Destroy()
			arms = nil
		end
		buildVM(Weapon.Def)
	end)
	RunService:BindToRenderStep("GGWeapon", Enum.RenderPriority.Camera.Value + 2, step)
	if RunService:IsStudio() then
		-- SOLO en Studio, para revisar cada arma en primera persona desde la barra de comandos del cliente:
		--   game.Players.LocalPlayer:SetAttribute("GGDebugLevel", 4)   -> muestra el arma del nivel 4
		--   game.Players.LocalPlayer:SetAttribute("GGDebugReload", os.clock()) -> reproduce su recarga
		player:GetAttributeChangedSignal("GGDebugLevel"):Connect(function()
			local lv = player:GetAttribute("GGDebugLevel")
			if type(lv) == "number" then
				Weapon.SetLevel(math.clamp(math.floor(lv), 1, WeaponConfig.Count()))
			end
		end)
		player:GetAttributeChangedSignal("GGDebugReload"):Connect(function()
			if Weapon.Def.Reload > 0 then
				reloadUntil = os.clock() + Weapon.Def.Reload
			end
		end)
		-- Recorrido de revisión (solo Studio): con workspace:SetAttribute("GGDebugTour", true) en modo
		-- edición, al jugar se muestra cada tipo de arma 15 s: reposo (0–5), apuntando (5–9) y recarga
		-- (9–15); al final, el cuchillo equipable (sacar y tajos). Sirve para revisar agarres y miras.
		if workspace:GetAttribute("GGDebugTour") then
			task.spawn(function()
				local list = { 4, 15, 10, 2, 17, 3, 21, 1, 5, 9, 11, 13 }
				-- workspace:SetAttribute("GGDebugTourList", "4,2") revisa solo esos niveles (sin cuchillo)
				local custom = workspace:GetAttribute("GGDebugTourList")
				local onlyList = false
				if type(custom) == "string" and custom ~= "" then
					list = {}
					for n in string.gmatch(custom, "%d+") do
						table.insert(list, tonumber(n) :: number)
					end
					onlyList = #list > 0
				end
				-- etiqueta de fase para saber qué pose se está viendo en cada captura
				local sg = Instance.new("ScreenGui")
				sg.Name = "GGTourLabel"
				sg.DisplayOrder = 100
				sg.Parent = player:WaitForChild("PlayerGui")
				local lab = Instance.new("TextLabel")
				lab.Size = UDim2.fromOffset(260, 30)
				lab.Position = UDim2.new(0.5, -130, 0, 70)
				lab.BackgroundTransparency = 0.3
				lab.BackgroundColor3 = Color3.new(0, 0, 0)
				lab.TextColor3 = Color3.new(1, 1, 0)
				lab.TextSize = 22
				lab.Parent = sg
				local cur = 1
				local function phase(t: string)
					-- al reaparecer el servidor vuelve a equipar el arma real: se recupera la del recorrido
					if Weapon.Level ~= cur then
						Weapon.SetLevel(cur)
					end
					lab.Text = string.format("TOUR %s · %s", Weapon.Def.Id, t)
				end
				while true do
					repeat
						task.wait(0.5)
					until canAct()
					for _, lv in list do
						cur = lv
						phase("REPOSO")
						task.wait(5)
						Input.SetHeld("Aim", true)
						phase("APUNTA")
						task.wait(2)
						phase("APUNTA")
						task.wait(2)
						Input.SetHeld("Aim", false)
						if Weapon.Def.Reload > 0 then
							reloadUntil = os.clock() + Weapon.Def.Reload
						end
						phase("RECARGA")
						task.wait(6)
					end
					if onlyList then
						continue
					end
					Weapon.SetLevel(4)
					phase("CUCHILLO")
					task.wait(1)
					setKnife(true)
					for _ = 1, 4 do
						task.wait(2.5)
						knifeAttack()
					end
					task.wait(3)
					setKnife(false)
				end
			end)
		end
	end
	State.GameEvent:Connect(function(e)
		if e.k == "Equip" then
			Weapon.SetLevel(e.level, e.ammo, e.level > Weapon.Level)
		elseif e.k == "Ammo" then
			reloadUntil = 0
			setAmmo(e.ammo)
		end
	end)
	player.CharacterAdded:Connect(function(char)
		setKnife(false, true) -- el personaje nuevo aparece con el arma de fuego
		local hum = char:WaitForChild("Humanoid") :: Humanoid
		if arms then
			arms:Destroy()
		end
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
