-- UIKit: biblioteca de interfaz común (tipografía, paleta, botones con estados, paneles, barras,
-- tarjetas cosméticas, escalado automático por resolución, tema y accesibilidad).
-- Todas las pantallas se construyen con esto para mantener un estilo coherente.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local GuiService = game:GetService("GuiService")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("GunGame"):WaitForChild("Shared")
local UIConfig = require(Shared.UIConfig)
local State = require(script.Parent.State)

local UI = {}
UI.C = table.clone(UIConfig.Color)
UI.F = UIConfig.Font
UI.Accent = UIConfig.Color.Accent
UI.AccentChanged = State.Signal.new()
UI.Sound = nil :: ((string) -> ())?

local player = Players.LocalPlayer
local gui = player:WaitForChild("PlayerGui")
local scales: { UIScale } = {}
local accentObjs: { { inst: Instance, prop: string } } = {}

function UI.New(class: string, props: { [string]: any }?, children: { Instance }?): any
	local inst = Instance.new(class)
	local parent
	for k, v in props or {} do
		if k == "Parent" then
			parent = v
		elseif k == "Accent" then
			table.insert(accentObjs, { inst = inst, prop = v })
			;(inst :: any)[v] = UI.Accent
		else
			(inst :: any)[k] = v
		end
	end
	for _, c in children or {} do
		c.Parent = inst
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

function UI.Tween(inst: Instance, t: number, props: { [string]: any }, style: Enum.EasingStyle?, dir: Enum.EasingDirection?): Tween
	local tw = TweenService:Create(inst, TweenInfo.new(t, style or Enum.EasingStyle.Quart, dir or Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end

function UI.Corner(r: number?): UICorner
	return UI.New("UICorner", { CornerRadius = UDim.new(0, r or 6) })
end

function UI.Stroke(color: Color3?, th: number?, tr: number?): UIStroke
	return UI.New("UIStroke", { Color = color or UI.C.Line, Thickness = th or 1, Transparency = tr or 0, ApplyStrokeMode = Enum.ApplyStrokeMode.Border })
end

function UI.Pad(px: number): UIPadding
	local u = UDim.new(0, px)
	return UI.New("UIPadding", { PaddingLeft = u, PaddingRight = u, PaddingTop = u, PaddingBottom = u })
end

function UI.List(dir: Enum.FillDirection?, gap: number?, align: Enum.HorizontalAlignment?): UIListLayout
	return UI.New("UIListLayout", { FillDirection = dir or Enum.FillDirection.Vertical, Padding = UDim.new(0, gap or 6), SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = align or Enum.HorizontalAlignment.Left })
end

local function viewportScale(): number
	local cam = workspace.CurrentCamera
	local vp = if cam then cam.ViewportSize else Vector2.new(1280, 720)
	return math.clamp(math.min(vp.X / 1280, vp.Y / 720), 0.5, 1.3)
end

-- ScreenGui escalado automáticamente; `hud` aplica también la escala/opacidad del HUD de ajustes
function UI.Screen(name: string, order: number, hud: boolean?): ScreenGui
	local old = gui:FindFirstChild(name)
	if old then
		old:Destroy()
	end
	local sg = UI.New("ScreenGui", { Name = name, ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = order, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = gui })
	local sc = UI.New("UIScale", { Parent = sg })
	sc:SetAttribute("Hud", hud == true)
	table.insert(scales, sc)
	UI.RefreshScale()
	return sg
end

function UI.RefreshScale()
	local base = viewportScale()
	for _, sc in scales do
		if sc.Parent then
			local hud = sc:GetAttribute("Hud")
			sc.Scale = base * (if hud then State.Settings.HudScale else 1)
		end
	end
end

function UI.TextSize(n: number): number
	return math.floor(n * (State.Settings.TextScale or 1) + 0.5)
end

function UI.Text(props: { [string]: any }): TextLabel
	local p = {
		BackgroundTransparency = 1,
		Font = UI.F.Medium,
		TextColor3 = UI.C.Text,
		TextSize = UI.TextSize(props.Size or 16),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
		Size = UDim2.new(1, 0, 0, (props.Size or 16) + 6),
		RichText = true,
	}
	for k, v in props do
		if k ~= "Size" then
			p[k] = v
		end
	end
	if props.Box then
		p.Size = props.Box
		p.Box = nil
	end
	local t = UI.New("TextLabel", p)
	t:SetAttribute("BaseSize", props.Size or 16)
	return t
end

-- Botón con estados: normal, seleccionado (hover/foco de mando), presionado, deshabilitado y cargando
function UI.Button(props: { Text: string, Size: UDim2?, Position: UDim2?, Style: string?, OnClick: (() -> ())?, Parent: Instance?, Icon: string?, TextSize: number?, LayoutOrder: number?, AnchorPoint: Vector2? }): TextButton
	local style = props.Style or "primary"
	local bg = if style == "primary" then UI.Accent elseif style == "danger" then UI.C.Bad else UI.C.Panel2
	local fg = if style == "primary" then UI.C.Bg else UI.C.Text
	local b = UI.New("TextButton", {
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = bg,
		BackgroundTransparency = if style == "ghost" then 0.35 else 0,
		Size = props.Size or UDim2.new(0, 220, 0, 46),
		Position = props.Position or UDim2.new(),
		AnchorPoint = props.AnchorPoint or Vector2.zero,
		LayoutOrder = props.LayoutOrder or 0,
		Selectable = true,
		Parent = props.Parent,
	}, { UI.Corner(6) })
	if style == "primary" then
		table.insert(accentObjs, { inst = b, prop = "BackgroundColor3" })
	end
	local stroke = UI.Stroke(UI.Accent, 2, 1)
	stroke.Parent = b
	local label = UI.New("TextLabel", {
		Name = "Label",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Text = (if props.Icon then props.Icon .. "  " else "") .. props.Text,
		Font = UI.F.Bold,
		TextColor3 = fg,
		TextSize = UI.TextSize(props.TextSize or 18),
		TextScaled = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = b,
	})
	local state = { disabled = false, loading = false }
	local function visual(kind: string)
		if state.disabled then
			b.BackgroundColor3 = UI.C.Disabled
			label.TextColor3 = UI.C.Dim
			stroke.Transparency = 1
			return
		end
		b.BackgroundColor3 = if style == "primary" then UI.Accent elseif style == "danger" then UI.C.Bad else UI.C.Panel2
		label.TextColor3 = fg
		if kind == "hover" then
			stroke.Transparency = 0
			UI.Tween(b, 0.12, { Size = (props.Size or UDim2.new(0, 220, 0, 46)) + UDim2.fromOffset(6, 2) })
		elseif kind == "press" then
			stroke.Transparency = 0
			b.BackgroundColor3 = b.BackgroundColor3:Lerp(Color3.new(1, 1, 1), 0.25)
			UI.Tween(b, 0.08, { Size = (props.Size or UDim2.new(0, 220, 0, 46)) - UDim2.fromOffset(4, 2) })
		else
			stroke.Transparency = 1
			UI.Tween(b, 0.12, { Size = props.Size or UDim2.new(0, 220, 0, 46) })
		end
	end
	b.MouseEnter:Connect(function()
		if not state.disabled then
			visual("hover")
			if UI.Sound then
				UI.Sound("UiHover")
			end
		end
	end)
	b.MouseLeave:Connect(function()
		visual("normal")
	end)
	b.SelectionGained:Connect(function()
		visual("hover")
	end)
	b.SelectionLost:Connect(function()
		visual("normal")
	end)
	b.MouseButton1Down:Connect(function()
		visual("press")
	end)
	b.MouseButton1Up:Connect(function()
		visual("hover")
	end)
	b.Activated:Connect(function()
		if state.disabled or state.loading then
			if UI.Sound then
				UI.Sound("UiError")
			end
			return
		end
		if UI.Sound then
			UI.Sound(if style == "ghost" then "UiBack" else "UiClick")
		end
		if props.OnClick then
			props.OnClick()
		end
	end)
	local api = b :: any
	b:SetAttribute("Text", props.Text)
	function UI.SetDisabled(btn: TextButton, v: boolean)
		(btn :: any):SetAttribute("Disabled", v)
	end
	b:GetAttributeChangedSignal("Disabled"):Connect(function()
		state.disabled = b:GetAttribute("Disabled") == true
		visual("normal")
	end)
	b:GetAttributeChangedSignal("Loading"):Connect(function()
		state.loading = b:GetAttribute("Loading") == true
		label.Text = if state.loading then "CARGANDO..." else (b:GetAttribute("Text") :: string)
	end)
	b:GetAttributeChangedSignal("Text"):Connect(function()
		if not state.loading then
			label.Text = (if props.Icon then props.Icon .. "  " else "") .. (b:GetAttribute("Text") :: string)
		end
	end)
	return api
end

function UI.Panel(props: { [string]: any }): Frame
	local p = { BackgroundColor3 = UI.C.Panel, BackgroundTransparency = 0.08, BorderSizePixel = 0 }
	for k, v in props do
		p[k] = v
	end
	local f = UI.New("Frame", p)
	UI.Corner(8).Parent = f
	UI.Stroke(UI.C.Line, 1, 0.4).Parent = f
	return f
end

function UI.Bar(parent: Instance, size: UDim2, pos: UDim2, color: Color3?): (Frame, (number) -> ())
	local back = UI.New("Frame", { Size = size, Position = pos, BackgroundColor3 = UI.C.Panel2, BorderSizePixel = 0, Parent = parent }, { UI.Corner(4) })
	local fill = UI.New("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = color or UI.Accent, BorderSizePixel = 0, Parent = back }, { UI.Corner(4) })
	if not color then
		table.insert(accentObjs, { inst = fill, prop = "BackgroundColor3" })
	end
	return back, function(v: number)
		UI.Tween(fill, 0.25, { Size = UDim2.fromScale(math.clamp(v, 0, 1), 1) })
	end
end

function UI.Scroll(props: { [string]: any }): ScrollingFrame
	local p = {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = UI.C.Line,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ScrollingDirection = Enum.ScrollingDirection.Y,
	}
	for k, v in props do
		p[k] = v
	end
	return UI.New("ScrollingFrame", p)
end

-- "Imagen" de un cosmético generada por la interfaz: degradado + glifo + rareza
function UI.CosmeticArt(item: any, parent: Instance, size: UDim2): Frame
	local f = UI.New("Frame", { Size = size, BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Parent = parent, ClipsDescendants = true }, {
		UI.Corner(6),
		UI.New("UIGradient", { Color = ColorSequence.new(item.A, item.B), Rotation = 35 }),
	})
	if item.Type == "Title" then
		UI.Text({ Text = item.Name, Font = UI.F.Title, Size = 18, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = Color3.new(1, 1, 1), Box = UDim2.fromScale(1, 1), Parent = f })
		f.BackgroundColor3 = UI.C.Panel2
		;(f :: any).UIGradient.Color = ColorSequence.new(UI.C.Panel2, UI.C.Bg)
		local t = f:FindFirstChildOfClass("TextLabel") :: TextLabel
		t.TextColor3 = item.A
	elseif item.Type == "Frame" then
		local inner = UI.New("Frame", { Size = UDim2.new(1, -12, 1, -12), Position = UDim2.fromOffset(6, 6), BackgroundColor3 = UI.C.Bg, Parent = f }, { UI.Corner(4) })
		UI.Text({ Text = "◎", Font = UI.F.Title, Size = 26, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = item.A, Box = UDim2.fromScale(1, 1), Parent = inner })
	elseif item.Type == "Theme" then
		UI.Text({ Text = "■ ■ ■", Font = UI.F.Title, Size = 20, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = UI.C.Bg, Box = UDim2.fromScale(1, 1), Parent = f })
	else
		UI.Text({ Text = item.Glyph, Font = UI.F.Title, Size = 34, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = Color3.new(1, 1, 1), TextStrokeTransparency = 0.6, Box = UDim2.fromScale(1, 1), Parent = f })
	end
	return f
end

-- Anillo de progreso hecho de segmentos (no necesita imágenes subidas). Devuelve el marco y set(0..1)
function UI.Ring(parent: Instance, diameter: number, color: Color3?, segments: number?): (Frame, (number, number?) -> ())
	local n = segments or 72
	local f = UI.New("Frame", { Size = UDim2.fromOffset(diameter, diameter), BackgroundTransparency = 1, Parent = parent })
	local segs = {}
	local r = diameter / 2
	for i = 1, n do
		local a = (i - 1) / n * math.pi * 2
		local s = UI.New("Frame", {
			Size = UDim2.fromOffset(3, math.max(6, diameter * 0.055)),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, math.sin(a) * (r - 6), 0.5, -math.cos(a) * (r - 6)),
			Rotation = math.deg(a),
			BorderSizePixel = 0,
			BackgroundColor3 = UI.C.Line,
			BackgroundTransparency = 0.5,
			Parent = f,
		})
		segs[i] = s
	end
	local col = color or UI.C.Gold
	local current = 0
	local function set(v: number, animate: number?)
		v = math.clamp(v, 0, 1)
		local target = math.floor(v * n + 0.5)
		local from = current
		current = target
		local function paint(k: number)
			for i, s in segs do
				local on = i <= k
				s.BackgroundColor3 = if on then col else UI.C.Line
				s.BackgroundTransparency = if on then 0 else 0.55
			end
		end
		if animate and animate > 0 and target > from then
			task.spawn(function()
				local steps = target - from
				for k = from + 1, target do
					paint(k)
					task.wait(animate / steps)
				end
			end)
		else
			paint(target)
		end
	end
	return f, set
end

-- Icono 3D de un equipamiento (ViewportFrame con el modelo real, visto de lado)
function UI.WeaponIcon(parent: Instance, weaponId: string, size: UDim2): ViewportFrame
	local vp = UI.New("ViewportFrame", { Size = size, BackgroundTransparency = 1, Ambient = Color3.fromRGB(200, 200, 205), LightColor = Color3.new(1, 1, 1), LightDirection = Vector3.new(-0.3, -1, -0.5), Parent = parent })
	local folder = game:GetService("ReplicatedStorage"):WaitForChild("GunGame"):WaitForChild("Assets"):FindFirstChild("Weapons")
	local tmpl = folder and folder:FindFirstChild(weaponId) :: Model?
	if tmpl then
		local m = tmpl:Clone()
		m.Parent = vp
		local cf, sz = m:GetBoundingBox()
		local cam = Instance.new("Camera")
		cam.FieldOfView = 30
		local dist = math.max(sz.X, sz.Y, sz.Z) * 2.1
		-- de perfil: el cañón apunta a la derecha de la imagen
		cam.CFrame = CFrame.lookAt(cf.Position + cf.RightVector * dist +Vector3.new(0, dist * 0.05, 0), cf.Position)
		cam.Parent = vp
		vp.CurrentCamera = cam
	end
	return vp
end

function UI.SetAccent(c: Color3)
	UI.Accent = c
	for i = #accentObjs, 1, -1 do
		local o = accentObjs[i]
		if o.inst.Parent then
			(o.inst :: any)[o.prop] = c
		else
			table.remove(accentObjs, i)
		end
	end
	UI.AccentChanged:Fire(c)
end

function UI.Clear(f: Instance)
	for _, c in f:GetChildren() do
		if not c:IsA("UIListLayout") and not c:IsA("UIPadding") and not c:IsA("UIGridLayout") and not c:IsA("UICorner") and not c:IsA("UIStroke") then
			c:Destroy()
		end
	end
end

function UI.Start()
	local cam = workspace.CurrentCamera
	if cam then
		cam:GetPropertyChangedSignal("ViewportSize"):Connect(UI.RefreshScale)
	end
	State.SettingsChanged:Connect(function(k)
		if k == "HudScale" or k == "TextScale" then
			UI.RefreshScale()
		end
		if k == "HighContrast" then
			local hc = State.Settings.HighContrast
			UI.C.Panel = if hc then Color3.new(0, 0, 0) else UIConfig.Color.Panel
			UI.C.Dim = if hc then Color3.fromRGB(220, 225, 230) else UIConfig.Color.Dim
		end
	end)
	State.ProfileChanged:Connect(function(p)
		local theme = p.Equipped and p.Equipped.Theme
		local c = theme and UIConfig.Themes[theme]
		if c and c ~= UI.Accent then
			UI.SetAccent(c)
		end
	end)
	GuiService.AutoSelectGuiEnabled = true
end

return UI
