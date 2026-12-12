--!strict
-- ReticleController: retículas de mira propias al apuntar (diseño original del juego, sin recursos externos).
--   Precisión            -> visor telescópico: lente circular, viñeta negra, cruz con postes y marcas
--   Rifles / Ráfagas      -> mira holográfica: ventana rectangular con anillo y punto
--   Automático/Subfusiles -> punto rojo: carcasa circular y punto
--   Energía               -> anillo cian segmentado
--   Resto (pistolas, escopetas, cuchillos) -> miras de hierro del propio modelo, sin superposición
-- Solo es visual y local: no toca daño, dispersión ni red. Todo se dimensiona con la altura de pantalla,
-- así se ve igual en PC, tableta y móvil.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Cam = require(script.Parent.CameraController)
local Weapon = require(script.Parent.WeaponController)

local Reticle = {}

export type Optic = "scope" | "holo" | "reddot" | "energy" | "none"

local BY_CATEGORY: { [string]: Optic } = {
	["Precisión"] = "scope",
	["Rifles"] = "holo",
	["Ráfagas"] = "holo",
	["Automático"] = "reddot",
	["Subfusiles"] = "reddot",
	["Energía"] = "energy",
}

function Reticle.OpticFor(def: any): Optic
	if def.Optic then
		return def.Optic
	end
	return BY_CATEGORY[def.Category or ""] or "none"
end

local RED = Color3.fromRGB(255, 52, 40)
local CYAN = Color3.fromRGB(80, 230, 255)
local HOUSING = Color3.fromRGB(18, 19, 21)

local function new(class: string, props: { [string]: any }, parent: Instance?): any
	local i = Instance.new(class)
	for k, v in props do
		(i :: any)[k] = v
	end
	i.Parent = parent
	return i
end

local function circle(parent: Instance, size: number, color: Color3, transp: number, z: number): Frame
	local f = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(size, size),
		BackgroundColor3 = color,
		BackgroundTransparency = transp,
		BorderSizePixel = 0,
		ZIndex = z,
	}, parent)
	new("UIAspectRatioConstraint", {}, f)
	new("UICorner", { CornerRadius = UDim.new(0.5, 0) }, f)
	return f
end

local function ring(parent: Instance, size: number, color: Color3, thick: number, z: number): (Frame, UIStroke)
	local f = circle(parent, size, color, 1, z)
	local s = new("UIStroke", { Color = color, Thickness = thick, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, f)
	return f, s
end

local function bar(parent: Instance, ax: number, ay: number, px: number, py: number, sx: UDim, sy: UDim, color: Color3, z: number): Frame
	return new("Frame", {
		AnchorPoint = Vector2.new(ax, ay),
		Position = UDim2.fromScale(px, py),
		Size = UDim2.new(sx, sy),
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		ZIndex = z,
	}, parent)
end

-- cada óptica es un lienzo cuadrado centrado (alto = alto de pantalla) con sus piezas
type Layer = { Root: Frame, Strokes: { { Stroke: UIStroke, Base: number } }, Fade: { GuiObject } }

local function canvas(sg: ScreenGui, name: string): Frame
	local f = new("Frame", {
		Name = name,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Visible = false,
	}, sg)
	new("UIAspectRatioConstraint", { DominantAxis = Enum.DominantAxis.Height }, f)
	return f
end

local layers: { [Optic]: Layer } = {}
local blend = 0
local current: Optic = "none"

local function build(sg: ScreenGui)
	-- visor telescópico
	do
		local root = canvas(sg, "Scope")
		local strokes = {}
		-- viñeta: un anillo enorme alrededor de la lente tapa el resto de la pantalla
		local _, outer = ring(root, 0.9, HOUSING, 4000, 1)
		outer.Color = Color3.new(0, 0, 0)
		table.insert(strokes, { Stroke = outer, Base = 4000 })
		-- bisel de la lente y sombra interior
		local _, bezel = ring(root, 0.9, HOUSING, 10, 2)
		table.insert(strokes, { Stroke = bezel, Base = 10 })
		local _, inner = ring(root, 0.875, Color3.fromRGB(0, 0, 0), 6, 2)
		inner.Transparency = 0.45
		table.insert(strokes, { Stroke = inner, Base = 6 })
		circle(root, 0.9, Color3.fromRGB(30, 60, 50), 0.94, 1) -- tinte del cristal
		local k = Color3.fromRGB(8, 8, 8)
		-- hilos finos en el centro y postes gruesos hacia el borde
		bar(root, 0.5, 0.5, 0.5, 0.5, UDim.new(0.56, 0), UDim.new(0, 1), k, 3)
		bar(root, 0.5, 0.5, 0.5, 0.5, UDim.new(0, 1), UDim.new(0.56, 0), k, 3)
		for _, s in { -1, 1 } do
			bar(root, if s < 0 then 1 else 0, 0.5, 0.5 + s * 0.15, 0.5, UDim.new(0.3, 0), UDim.new(0.006, 0), k, 3)
			bar(root, 0.5, if s < 0 then 1 else 0, 0.5, 0.5 + s * 0.15, UDim.new(0.006, 0), UDim.new(0.3, 0), k, 3)
			-- marcas de distancia
			for i = 1, 4 do
				local d = s * i * 0.03
				circle(root, 0.006, k, 0, 3).Position = UDim2.fromScale(0.5 + d, 0.5)
				circle(root, 0.006, k, 0, 3).Position = UDim2.fromScale(0.5, 0.5 + d)
			end
		end
		circle(root, 0.004, RED, 0, 4) -- punto central iluminado
		layers.scope = { Root = root, Strokes = strokes, Fade = {} }
	end
	-- mira holográfica
	do
		local root = canvas(sg, "Holo")
		local strokes = {}
		local win = new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.52),
			Size = UDim2.fromScale(0.34, 0.24),
			BackgroundColor3 = Color3.fromRGB(150, 190, 200),
			BackgroundTransparency = 0.93,
			BorderSizePixel = 0,
			ZIndex = 1,
		}, root)
		new("UICorner", { CornerRadius = UDim.new(0.12, 0) }, win)
		local hs = new("UIStroke", { Color = HOUSING, Thickness = 14 }, win)
		table.insert(strokes, { Stroke = hs, Base = 14 })
		-- capucha superior de la carcasa
		local hood = bar(root, 0.5, 1, 0.5, 0.40, UDim.new(0.36, 0), UDim.new(0.035, 0), HOUSING, 2)
		new("UICorner", { CornerRadius = UDim.new(0.4, 0) }, hood)
		local _, rs = ring(root, 0.085, RED, 2.5, 3)
		table.insert(strokes, { Stroke = rs, Base = 2.5 })
		circle(root, 0.007, RED, 0, 3)
		for _, a in { 0, 90, 180, 270 } do
			local r = math.rad(a)
			local t = bar(root, 0.5, 0.5, 0.5 + math.sin(r) * 0.055, 0.5 - math.cos(r) * 0.055, UDim.new(0, 2), UDim.new(0.018, 0), RED, 3)
			t.Rotation = a
		end
		layers.holo = { Root = root, Strokes = strokes, Fade = {} }
	end
	-- punto rojo
	do
		local root = canvas(sg, "RedDot")
		local strokes = {}
		local _, hs = ring(root, 0.3, HOUSING, 16, 1)
		table.insert(strokes, { Stroke = hs, Base = 16 })
		circle(root, 0.3, Color3.fromRGB(170, 120, 110), 0.94, 1)
		local _, lip = ring(root, 0.285, Color3.fromRGB(45, 46, 50), 3, 2)
		table.insert(strokes, { Stroke = lip, Base = 3 })
		circle(root, 0.009, RED, 0, 3)
		circle(root, 0.02, RED, 0.75, 3) -- halo
		layers.reddot = { Root = root, Strokes = strokes, Fade = {} }
	end
	-- óptica de energía
	do
		local root = canvas(sg, "Energy")
		local strokes = {}
		for i = 0, 5 do
			local seg = bar(root, 0.5, 0.5, 0.5 + math.sin(math.rad(i * 60)) * 0.06, 0.5 - math.cos(math.rad(i * 60)) * 0.06, UDim.new(0.03, 0), UDim.new(0, 3), CYAN, 3)
			seg.Rotation = i * 60
		end
		local _, rs = ring(root, 0.2, CYAN, 1.5, 2)
		rs.Transparency = 0.5
		table.insert(strokes, { Stroke = rs, Base = 1.5 })
		local d = circle(root, 0.008, CYAN, 0, 3)
		d.Rotation = 45
		layers.energy = { Root = root, Strokes = strokes, Fade = {} }
	end
end

function Reticle.Start()
	local pg = Players.LocalPlayer:WaitForChild("PlayerGui")
	local sg = new("ScreenGui", {
		Name = "GGReticles",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 5, -- debajo del HUD (10): marcadores de impacto y avisos quedan encima
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, pg)
	build(sg)
	local camera = workspace.CurrentCamera
	RunService.RenderStepped:Connect(function(dt)
		local optic = Reticle.OpticFor(Weapon.Def)
		local want = if Cam.Aiming and optic ~= "none" then 1 else 0
		-- aparece cuando el arma ya casi llegó al ojo (el viewmodel tarda ~0.2 s)
		blend += (want - blend) * math.min(1, dt * 12)
		if optic ~= current then
			for _, l in layers do
				l.Root.Visible = false
			end
			current = optic
		end
		local l = layers[optic]
		if not l then
			return
		end
		local a = math.clamp((blend - 0.55) / 0.4, 0, 1)
		l.Root.Visible = a > 0.01
		if not l.Root.Visible then
			return
		end
		-- grosores en píxeles proporcionales a la altura de pantalla (diseñados a 720 px)
		local k = (camera.ViewportSize.Y / 720)
		for _, s in l.Strokes do
			s.Stroke.Thickness = s.Base * (if s.Base >= 1000 then 1 else k)
		end
		for _, d in l.Root:GetDescendants() do
			if d:IsA("GuiObject") then
				local base = d:GetAttribute("BT")
				if base == nil then
					base = d.BackgroundTransparency
					d:SetAttribute("BT", base)
				end
				d.BackgroundTransparency = 1 - (1 - (base :: number)) * a
			elseif d:IsA("UIStroke") then
				local base = d:GetAttribute("ST")
				if base == nil then
					base = d.Transparency
					d:SetAttribute("ST", base)
				end
				d.Transparency = 1 - (1 - (base :: number)) * a
			end
		end
	end)
end

return Reticle
