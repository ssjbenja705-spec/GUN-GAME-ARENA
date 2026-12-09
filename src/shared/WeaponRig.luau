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
			pcall(function()
				(joint :: any).Enabled = false
			end)
			w.Parent = arm
		end
	end
end

return WeaponRig
