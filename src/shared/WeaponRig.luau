--!strict
-- WeaponRig: monta un modelo de arma en la mano de un personaje y le da la pose de "brazos al frente".
--  * Las piezas del arma se unen al Grip con Weld y desplazamiento calculado (C0), no con
--    WeldConstraint: así el arma sigue a la mano aunque se clone fuera de workspace (con
--    WeldConstraint las mallas se quedaban en el origen del mundo y el arma no se veía).
--  * Motor6D.C0 es de solo lectura y los avatares nuevos usan AnimationConstraint en los hombros:
--    la pose se hace desactivando el hombro (de cualquiera de los dos tipos) y poniendo en su lugar
--    un Weld con el brazo levantado (si no, los brazos cuelgan y el arma apunta al suelo).
-- Convención de los modelos: Grip en el origen, cañón hacia -Z, arriba +Y.

local WeaponRig = {}

-- dónde queda el Grip respecto a la mano derecha (con el brazo al frente, el cañón mira adelante)
WeaponRig.HandOffset = CFrame.new(0, -0.35, 0) * CFrame.Angles(math.rad(-90), 0, 0)

-- Clona la plantilla y la suelda a la mano. Devuelve el modelo ya colocado (sin padre).
function WeaponRig.Mount(template: Model, hand: BasePart, name: string?): Model?
	local m = template:Clone()
	m.Name = name or template.Name
	local grip = (m.PrimaryPart or m:FindFirstChild("Grip")) :: BasePart?
	if not grip or not grip:IsA("BasePart") then
		m:Destroy()
		return nil
	end
	local gripCF = grip.CFrame
	for _, d in m:GetDescendants() do
		if d:IsA("JointInstance") or d:IsA("WeldConstraint") then
			d:Destroy()
		end
	end
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = false
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Massless = true
			d.CastShadow = false
			if d ~= grip then
				local w = Instance.new("Weld")
				w.Name = "GGWeaponWeld"
				w.Part0 = grip
				w.Part1 = d
				w.C0 = gripCF:ToObjectSpace(d.CFrame)
				w.Parent = d
			end
		end
	end
	local weld = Instance.new("Weld")
	weld.Name = "GGHandWeld"
	weld.Part0 = hand
	weld.Part1 = grip
	weld.C0 = WeaponRig.HandOffset
	weld.Parent = grip
	return m
end

-- Brazos al frente sujetando el arma (R15). Idempotente.
local ARMS = {
	{ Arm = "RightUpperArm", Joint = "RightShoulder", Yaw = 0 },
	{ Arm = "LeftUpperArm", Joint = "LeftShoulder", Yaw = 0.5 },
}
function WeaponRig.AimPose(char: Model)
	for _, a in ARMS do
		local arm = char:FindFirstChild(a.Arm)
		if not arm or arm:FindFirstChild("GGAim" .. a.Joint) then
			continue
		end
		-- los avatares nuevos usan AnimationConstraint (con adjuntos) en lugar de Motor6D
		local joint = arm:FindFirstChild(a.Joint)
		local p0: BasePart?, p1: BasePart?, c0: CFrame?, c1: CFrame?
		if joint and joint:IsA("Motor6D") then
			p0, p1, c0, c1 = joint.Part0, joint.Part1, joint.C0, joint.C1
		elseif joint and joint:IsA("AnimationConstraint") then
			local a0, a1 = joint.Attachment0, joint.Attachment1
			if a0 and a1 and a0.Parent and a1.Parent and a0.Parent:IsA("BasePart") and a1.Parent:IsA("BasePart") then
				p0, p1, c0, c1 = a0.Parent :: BasePart, a1.Parent :: BasePart, a0.CFrame, a1.CFrame
			end
		end
		if joint and p0 and p1 and c0 and c1 then
			local w = Instance.new("Weld")
			w.Name = "GGAim" .. a.Joint
			w.Part0 = p0
			w.Part1 = p1
			w.C0 = c0 * CFrame.Angles(math.rad(88), a.Yaw, 0)
			w.C1 = c1
			w:SetAttribute("BaseC0", c0)
			pcall(function()
				(joint :: any).Enabled = false
			end)
			w.Parent = arm
		end
	end
end

-- Pose de brazos en tercera persona. Modos:
--   "Aim"    brazos al frente, siguiendo la inclinación de la mirada (pitch, radianes, + arriba)
--   "Sprint" arma cruzada sobre el pecho, apuntando abajo (correr)
--   "Reload" arma baja e inclinada; la mano izquierda va y viene al cargador (t = segundos)
local poseState: { [Model]: { Pitch: number, Mode: string } } = setmetatable({}, { __mode = "k" }) :: any

local function weldFor(char: Model, a: any): Weld?
	local arm = char:FindFirstChild(a.Arm)
	local w = arm and arm:FindFirstChild("GGAim" .. a.Joint)
	return if w and w:IsA("Weld") then w else nil
end

function WeaponRig.Pose(char: Model, pitch: number?, mode: string?, t: number?)
	local st = poseState[char]
	if not st then
		st = { Pitch = 0, Mode = "Aim" }
		poseState[char] = st
	end
	if pitch and pitch == pitch then
		st.Pitch = math.clamp(pitch, -1.05, 1.05)
	end
	if mode then
		st.Mode = mode
	end
	local now = t or os.clock()
	for i, a in ARMS do
		local w = weldFor(char, a)
		local base = w and w:GetAttribute("BaseC0")
		if w and typeof(base) == "CFrame" then
			local x, y, z
			if st.Mode == "Sprint" then
				x = math.rad(if i == 1 then 42 else 50)
				y = if i == 1 then 0.55 else 0.95
				z = 0
			elseif st.Mode == "Reload" then
				x = math.rad(62) + st.Pitch * 0.3
				y = a.Yaw + (if i == 1 then 0.25 else 0.35)
				z = 0
				if i == 2 then
					x += math.rad(14) * math.sin(now * 8)
				end
			else
				x = math.rad(88) + st.Pitch
				y = a.Yaw
				z = 0
			end
			w.C0 = base * CFrame.Angles(x, y, z)
		end
	end
end

function WeaponRig.Mode(char: Model): string
	local st = poseState[char]
	return if st then st.Mode else "Aim"
end

-- Inclinación vertical de los brazos (compatibilidad): mantiene el modo actual.
function WeaponRig.SetPitch(char: Model, pitch: number)
	WeaponRig.Pose(char, pitch, nil)
end

-- Ragdoll al morir (sin desmembramiento): las articulaciones pasan a ser rótulas con límites,
-- así el cuerpo cae entero de forma natural. Funciona con Motor6D y con AnimationConstraint.
function WeaponRig.Ragdoll(char: Model)
	if char:GetAttribute("GGRagdoll") then
		return
	end
	char:SetAttribute("GGRagdoll", true)
	local joints = {}
	for _, d in char:GetDescendants() do
		if d:IsA("Weld") and string.sub(d.Name, 1, 5) == "GGAim" then
			d:Destroy()
		elseif d:IsA("Motor6D") or d:IsA("AnimationConstraint") then
			table.insert(joints, d)
		end
	end
	for _, j in joints do
		local a0: Attachment?, a1: Attachment?
		if j:IsA("Motor6D") then
			local p0, p1 = j.Part0, j.Part1
			if p0 and p1 then
				a0 = Instance.new("Attachment")
				a0.Name = "GGRag0"
				a0.CFrame = j.C0
				a0.Parent = p0
				a1 = Instance.new("Attachment")
				a1.Name = "GGRag1"
				a1.CFrame = j.C1
				a1.Parent = p1
			end
		elseif j:IsA("AnimationConstraint") then
			a0, a1 = j.Attachment0, j.Attachment1
		end
		if a0 and a1 then
			local isRoot = j.Name == "Root" or j.Name == "RootJoint"
			local s = Instance.new("BallSocketConstraint")
			s.Name = "GGRagdoll"
			s.Attachment0 = a0
			s.Attachment1 = a1
			s.LimitsEnabled = not isRoot
			s.TwistLimitsEnabled = not isRoot
			local neck = j.Name == "Neck"
			s.UpperAngle = if neck then 30 else 55
			s.TwistLowerAngle = if neck then -25 else -35
			s.TwistUpperAngle = if neck then 25 else 35
			s.Parent = j.Parent
			if isRoot then
				-- el raíz queda casi rígido con el torso
				s.LimitsEnabled = true
				s.UpperAngle = 5
				s.TwistLimitsEnabled = true
				s.TwistLowerAngle = -3
				s.TwistUpperAngle = 3
			end
			pcall(function()
				(j :: any).Enabled = false
			end)
		end
	end
	for _, d in char:GetDescendants() do
		if d:IsA("BasePart") then
			if d.Name == "HumanoidRootPart" then
				d.CanCollide = false
				d.Massless = true
			elseif d.Parent == char then
				d.CanCollide = true
			end
		end
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.AutoRotate = false
		hum.PlatformStand = true
	end
end

-- Camuflaje: recolorea el cuerpo del arma con dos tonos (A y B) y el material del camuflaje.
-- No toca miras, cristales, destellos ni piezas invisibles. Sin camuflaje (Mat nil) no cambia nada.
local SKIP = { "sight", "lens", "glass", "scope", "muzzle", "flash", "reticle", "dot" }
function WeaponRig.ApplyCamo(model: Instance, item: any)
	if not item or not item.Mat then
		return
	end
	local mat = (Enum.Material :: any)[item.Mat]
	local i = 0
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d.Transparency < 0.9 and d.Material ~= Enum.Material.Neon and d.Material ~= Enum.Material.Glass then
			local n = string.lower(d.Name)
			local skip = false
			for _, k in SKIP do
				if string.find(n, k, 1, true) then
					skip = true
					break
				end
			end
			if not skip then
				i += 1
				for _, c in d:GetChildren() do
					if c:IsA("SurfaceAppearance") or c:IsA("Decal") or c:IsA("Texture") then
						c:Destroy()
					end
				end
				if d:IsA("MeshPart") then
					pcall(function()
						d.TextureID = ""
					end)
				end
				d.Color = if i % 3 == 0 then item.B else item.A
				if mat then
					d.Material = mat
				end
			end
		end
	end
end

-- Uniforme: chaleco táctico con bolsillos y, si corresponde, casco. Piezas propias soldadas al
-- avatar (sin recursos externos), sin colisión ni masa. Reemplaza el uniforme anterior.
local function uPart(name: string, size: Vector3, color: Color3, mat: Enum.Material, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = mat
	p.Shape = shape or Enum.PartType.Block
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	return p
end

function WeaponRig.ApplyUniform(char: Model, item: any)
	local old = char:FindFirstChild("GGUniform")
	if old then
		old:Destroy()
	end
	if not item then
		return
	end
	local torso = (char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")) :: BasePart?
	local head = char:FindFirstChild("Head") :: BasePart?
	if not torso then
		return
	end
	local mat = (Enum.Material :: any)[item.Mat or "Fabric"] or Enum.Material.Fabric
	local f = Instance.new("Model")
	f.Name = "GGUniform"
	local function attach(p: BasePart, to: BasePart, off: CFrame)
		p.CFrame = to.CFrame * off
		local w = Instance.new("Weld")
		w.Part0 = to
		w.Part1 = p
		w.C0 = off
		w.Parent = p
		p.Parent = f
	end
	local ts = torso.Size
	attach(uPart("Vest", Vector3.new(ts.X * 1.06, ts.Y * 0.78, ts.Z * 1.28), item.A, mat), torso, CFrame.new(0, -ts.Y * 0.06, 0))
	for k = -1, 1 do
		attach(uPart("Pouch", Vector3.new(ts.X * 0.24, ts.Y * 0.28, ts.Z * 0.28), item.B, mat), torso, CFrame.new(k * ts.X * 0.3, -ts.Y * 0.2, -ts.Z * 0.72))
	end
	attach(uPart("Collar", Vector3.new(ts.X * 0.7, ts.Y * 0.12, ts.Z * 1.1), item.B, mat), torso, CFrame.new(0, ts.Y * 0.38, 0))
	if item.Helmet and head then
		local hs = head.Size
		local hm = uPart("Helmet", Vector3.new(hs.X * 1.16, hs.Y * 0.62, hs.Z * 1.2), item.A, mat)
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = hm
		attach(hm, head, CFrame.new(0, hs.Y * 0.3, 0.02))
		attach(uPart("Brim", Vector3.new(hs.X * 1.18, hs.Y * 0.08, hs.Z * 1.22), item.B, mat), head, CFrame.new(0, hs.Y * 0.08, 0.02))
		-- el pelo y los sombreros atravesarían el casco: se ocultan
		for _, a in char:GetChildren() do
			if a:IsA("Accessory") then
				local t = a.AccessoryType
				if t == Enum.AccessoryType.Hair or t == Enum.AccessoryType.Hat then
					local h = a:FindFirstChild("Handle") :: BasePart?
					if h then
						h.Transparency = 1
					end
				end
			end
		end
	end
	f.Parent = char
end

return WeaponRig
