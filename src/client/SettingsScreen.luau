-- SettingsScreen: menú de ajustes generado desde SettingsSchema (cámara, audio, gráficos,
-- interfaz, accesibilidad y controles). Deslizadores con botones −/+ (cómodos en móvil),
-- interruptores, selectores y reasignación de teclas. Se guarda automáticamente en el perfil.

local UserInputService = game:GetService("UserInputService")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("GunGame"):WaitForChild("Shared")
local Schema = require(Shared.SettingsSchema)
local State = require(script.Parent.State)
local UI = require(script.Parent.UIKit)

local Settings = {}
local C = UI.C

local function fmt(s: any, v: any): string
	if s.Kind == "number" then
		if s.Max <= 1 and s.Key ~= "Fov" then
			return string.format("%d%%", math.floor(v * 100 + 0.5))
		elseif s.Key == "Fov" then
			return string.format("%d°", v)
		end
		return string.format("%.2f", v)
	elseif s.Kind == "bool" then
		return if v then "SÍ" else "NO"
	elseif s.Key == "ColorBlind" then
		return ({ None = "Desactivado", Deuteranopia = "Deuteranopía", Protanopia = "Protanopía", Tritanopia = "Tritanopía" })[v] or v
	end
	return tostring(v)
end

local function row(parent: Instance, s: any, order: number)
	local f = UI.New("Frame", { Size = UDim2.new(1, -8, 0, 44), BackgroundColor3 = C.Panel2, LayoutOrder = order, Parent = parent }, { UI.Corner(6) })
	UI.Text({ Text = s.Label, Font = UI.F.Medium, Size = 14, Position = UDim2.fromOffset(12, 0), Box = UDim2.new(0.45, -12, 1, 0), TextWrapped = true, Parent = f })
	local value = UI.Text({ Text = fmt(s, State.Settings[s.Key]), Font = UI.F.Bold, Size = 14, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Box = UDim2.fromOffset(110, 30), Parent = f })
	local function refresh()
		value.Text = fmt(s, State.Settings[s.Key])
	end
	if s.Kind == "number" then
		local track = UI.New("TextButton", { Text = "", AutoButtonColor = false, Size = UDim2.new(0.33, 0, 0, 8), AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0.45, 34, 0.5, 0), BackgroundColor3 = C.Bg, Parent = f }, { UI.Corner(4) })
		local fill = UI.New("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = UI.Accent, BorderSizePixel = 0, Parent = track }, { UI.Corner(4) })
		local function draw()
			local v = State.Settings[s.Key]
			fill.Size = UDim2.fromScale((v - s.Min) / (s.Max - s.Min), 1)
			refresh()
		end
		local function setFrom(x: number)
			local a = math.clamp((x - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)
			local v = s.Min + a * (s.Max - s.Min)
			v = math.floor(v / s.Step + 0.5) * s.Step
			State.SetSetting(s.Key, v)
			draw()
		end
		local dragging = false
		track.InputBegan:Connect(function(io)
			if io.UserInputType == Enum.UserInputType.MouseButton1 or io.UserInputType == Enum.UserInputType.Touch then
				dragging = true
				setFrom(io.Position.X)
			end
		end)
		local c1 = UserInputService.InputChanged:Connect(function(io)
			if dragging and (io.UserInputType == Enum.UserInputType.MouseMovement or io.UserInputType == Enum.UserInputType.Touch) then
				setFrom(io.Position.X)
			end
		end)
		local c2 = UserInputService.InputEnded:Connect(function(io)
			if io.UserInputType == Enum.UserInputType.MouseButton1 or io.UserInputType == Enum.UserInputType.Touch then
				dragging = false
			end
		end)
		track.Destroying:Once(function()
			c1:Disconnect()
			c2:Disconnect()
		end)
		local function nudge(d: number)
			State.SetSetting(s.Key, State.Settings[s.Key] + d * s.Step)
			draw()
		end
		UI.Button({ Text = "−", Style = "secondary", Size = UDim2.fromOffset(28, 28), AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0.45, 2, 0.5, 0), TextSize = 16, Parent = f, OnClick = function()
			nudge(-1)
		end })
		UI.Button({ Text = "+", Style = "secondary", Size = UDim2.fromOffset(28, 28), AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0.78, 40, 0.5, 0), TextSize = 16, Parent = f, OnClick = function()
			nudge(1)
		end })
		value.Position = UDim2.new(1, -6, 0.5, 0)
		value.Size = UDim2.fromOffset(64, 30)
		draw()
	elseif s.Kind == "bool" or s.Kind == "enum" then
		local b = UI.Button({ Text = "CAMBIAR", Style = "secondary", Size = UDim2.fromOffset(110, 30), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -130, 0.5, 0), TextSize = 12, Parent = f, OnClick = function()
			if s.Kind == "bool" then
				State.SetSetting(s.Key, not State.Settings[s.Key])
			else
				local opts = s.Options
				local i = table.find(opts, State.Settings[s.Key]) or 1
				State.SetSetting(s.Key, opts[i % #opts + 1])
			end
			refresh()
		end })
		local _ = b
	elseif s.Kind == "key" then
		local b
		b = UI.Button({ Text = "ASIGNAR", Style = "secondary", Size = UDim2.fromOffset(110, 30), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -130, 0.5, 0), TextSize = 12, Parent = f, OnClick = function()
			value.Text = "Pulsa una tecla..."
			local conn
			conn = UserInputService.InputBegan:Connect(function(io)
				if io.UserInputType == Enum.UserInputType.Keyboard then
					conn:Disconnect()
					if io.KeyCode ~= Enum.KeyCode.Escape then
						State.SetSetting(s.Key, io.KeyCode.Name)
					end
					refresh()
				end
			end)
		end })
		local _ = b
	end
end

function Settings.Build(body: Frame)
	local tabRow = UI.New("Frame", { Size = UDim2.new(1, 0, 0, 34), BackgroundTransparency = 1, Parent = body }, { UI.List(Enum.FillDirection.Horizontal, 4) })
	local scroll = UI.Scroll({ Size = UDim2.new(1, 0, 1, -84), Position = UDim2.fromOffset(0, 42), Parent = body })
	UI.List(nil, 6).Parent = scroll
	local btns = {}
	local function show(section: string)
		UI.Clear(scroll)
		for i, s in Schema.List do
			if s.Section == section then
				row(scroll, s, i)
			end
		end
		for name, b in btns do
			b.BackgroundColor3 = if name == section then UI.Accent else C.Panel2;
			(b :: any).Label.TextColor3 = if name == section then C.Bg else C.Text
		end
	end
	for i, sec in Schema.Sections do
		btns[sec] = UI.Button({ Text = sec, Style = "secondary", Size = UDim2.fromOffset(#sec * 9 + 20, 30), TextSize = 11, LayoutOrder = i, Parent = tabRow, OnClick = function()
			show(sec)
		end })
	end
	UI.Button({ Text = "RESTABLECER VALORES", Style = "ghost", Size = UDim2.fromOffset(220, 34), Position = UDim2.new(0, 0, 1, -36), TextSize = 13, Parent = body, OnClick = function()
		for k, v in Schema.Defaults() do
			State.SetSetting(k, v)
		end
		show(Schema.Sections[1])
	end })
	UI.Text({ Text = "Los cambios se guardan automáticamente.", Size = 12, TextColor3 = C.Dim, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 1, -30), Box = UDim2.fromOffset(300, 20), Parent = body })
	show(Schema.Sections[1])
end

return Settings
