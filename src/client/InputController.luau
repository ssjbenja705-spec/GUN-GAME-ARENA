-- InputController: traduce teclado/ratón, mando y pantalla táctil a acciones del juego:
--   Fire, Aim, Reload, Melee, Sprint, Board, Pause, View (+ movimiento/salto nativos de Roblox).
-- Teclas configurables desde Ajustes. En móvil crea botones grandes, separados, con tamaño,
-- opacidad y modo zurdo configurables, y mueve la cámara arrastrando en la zona libre.

local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local State = require(script.Parent.State)
local Cam = require(script.Parent.CameraController)
local UI = require(script.Parent.UIKit)

local Input = {}
Input.Action = State.Signal.new() -- (name, began: boolean)
Input.Enabled = false -- solo en combate

local held: { [string]: boolean } = {}
local touchGui: ScreenGui? = nil
local cameraTouch: InputObject? = nil
local lastTouchPos: Vector2? = nil
local buttons: { [string]: GuiButton } = {}

local function fire(name: string, began: boolean)
	if held[name] == began and name ~= "Reload" and name ~= "Melee" then
		return
	end
	held[name] = began
	Input.Action:Fire(name, began)
end

function Input.SetHeld(name: string, v: boolean)
	held[name] = v
end

function Input.IsHeld(name: string): boolean
	return held[name] == true
end

function Input.ReleaseAll()
	for k, v in held do
		if v then
			held[k] = false
			Input.Action:Fire(k, false)
		end
	end
end

local function keyFor(setting: string): Enum.KeyCode?
	local ok, kc = pcall(function()
		return (Enum.KeyCode :: any)[State.Settings[setting]]
	end)
	return if ok then kc else nil
end

local function mapKey(kc: Enum.KeyCode): string?
	if kc == keyFor("KeyReload") then
		return "Reload"
	elseif kc == keyFor("KeyMelee") then
		return "Melee"
	elseif kc == keyFor("KeySprint") then
		return "Sprint"
	elseif kc == keyFor("KeyBoard") then
		return "Board"
	elseif kc == keyFor("KeyPause") then
		return "Pause"
	elseif kc == keyFor("KeyCrouch") then
		return "Crouch"
	elseif kc == keyFor("KeyView") then
		return "View"
	end
	return nil
end

local GAMEPAD: { [Enum.KeyCode]: string } = {
	[Enum.KeyCode.ButtonR2] = "Fire",
	[Enum.KeyCode.ButtonL2] = "Aim",
	[Enum.KeyCode.ButtonX] = "Reload",
	[Enum.KeyCode.ButtonB] = "Melee",
	[Enum.KeyCode.ButtonR1] = "Melee",
	[Enum.KeyCode.ButtonL3] = "Sprint",
	[Enum.KeyCode.ButtonR3] = "Crouch",
	[Enum.KeyCode.ButtonSelect] = "Board",
	[Enum.KeyCode.ButtonStart] = "Pause",
}

local function setInputType(t: Enum.UserInputType)
	local kind = Cam.InputType
	if t == Enum.UserInputType.Touch then
		kind = "Touch"
	elseif t.Name:sub(1, 7) == "Gamepad" then
		kind = "Gamepad"
	elseif t == Enum.UserInputType.Keyboard or t.Name:sub(1, 5) == "Mouse" then
		kind = "MouseKeyboard"
	end
	if kind ~= Cam.InputType then
		Cam.InputType = kind
		Cam.UpdateMouse()
		Input.RefreshTouch()
	end
end

-- Botones táctiles: pequeños, circulares y translúcidos, con iconos vectoriales renderizados en
-- Blender (assets/blender/render_touch_icons.py). dx = distancia al borde de su lado (R/L),
-- y = desde abajo (negativo) o desde arriba (positivo). icon = celda de la hoja 4 x 3 (128 px).
local LAYOUT = {
	{ name = "Fire", side = "R", dx = 100, y = -110, size = 80, icon = 0, accent = true },
	{ name = "Aim", side = "R", dx = 200, y = -66, size = 58, icon = 1, toggle = true },
	{ name = "Jump", side = "R", dx = 62, y = -215, size = 54, icon = 6 },
	{ name = "Crouch", side = "R", dx = 152, y = -196, size = 50, icon = 5, toggle = true },
	{ name = "Reload", side = "R", dx = 262, y = -150, size = 48, icon = 2 },
	{ name = "Melee", side = "R", dx = 236, y = -240, size = 46, icon = 3 },
	{ name = "Fire2", side = "L", dx = 78, y = -250, size = 56, icon = 0, accent = true },
	{ name = "Sprint", side = "L", dx = 168, y = -300, size = 46, icon = 4, toggle = true },
	{ name = "Board", side = "R", dx = 54, y = 58, size = 38, icon = 7 },
	{ name = "Pause", side = "R", dx = 102, y = 58, size = 38, icon = 8 },
}
local GLYPH = { Fire = "●", Fire2 = "●", Aim = "◎", Reload = "↻", Melee = "✕", Sprint = "»", Crouch = "▼", Jump = "▲", Board = "☰", Pause = "II" }
local DARK = Color3.fromRGB(12, 14, 18)

local function iconSheet(): string?
	local root = game:GetService("ReplicatedStorage"):FindFirstChild("GunGame")
	local v = root and root:GetAttribute("TouchIcons")
	return if type(v) == "string" and v ~= "" then v else nil
end

function Input.RefreshTouch()
	local show = Input.Enabled and Cam.InputType == "Touch" and not State.Paused
	if touchGui then
		touchGui.Enabled = show
		local s = State.Settings
		local op = s.TouchOpacity
		local sheet = iconSheet()
		for _, b in LAYOUT do
			local btn = buttons[b.name]
			if btn then
				local size = b.size * s.TouchScale
				local right = (b.side == "R") ~= (s.LeftHanded == true)
				btn.AnchorPoint = Vector2.new(0.5, 0.5)
				btn.Position = UDim2.new(if right then 1 else 0, if right then -b.dx else b.dx, if b.y < 0 then 1 else 0, b.y)
				btn.Size = UDim2.fromOffset(size, size)
				local action = if b.name == "Fire2" then "Fire" else b.name
				local on = b.toggle and held[action] == true
				btn.BackgroundColor3 = if on then UI.Accent else DARK
				btn.BackgroundTransparency = if on then 1 - 0.55 * op else 1 - 0.45 * op
				local stroke = btn:FindFirstChildOfClass("UIStroke")
				if stroke then
					stroke.Color = if b.accent or on then UI.Accent else Color3.new(1, 1, 1)
					stroke.Transparency = 1 - (if b.accent then 0.85 else 0.5) * op
				end
				local img = btn:FindFirstChild("Icon") :: ImageLabel?
				local glyph = btn:FindFirstChild("Glyph") :: TextLabel?
				if img then
					img.Visible = sheet ~= nil
					if sheet then
						img.Image = sheet
					end
					img.ImageTransparency = 1 - 0.95 * op
				end
				if glyph then
					glyph.Visible = sheet == nil
					glyph.TextTransparency = 1 - 0.95 * op
				end
			end
		end
	end
end

local function buildTouch()
	local sg = UI.Screen("TouchControls", 20, false)
	sg.Enabled = false
	touchGui = sg
	for _, b in LAYOUT do
		local btn = UI.New("TextButton", { Name = b.name, Text = "", AutoButtonColor = false, BackgroundColor3 = DARK, Parent = sg }, {
			UI.New("UICorner", { CornerRadius = UDim.new(1, 0) }),
			UI.New("UIStroke", { Color = Color3.new(1, 1, 1), Transparency = 0.5, Thickness = 1.5 }),
			UI.New("ImageLabel", {
				Name = "Icon", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(0.56, 0.56), ImageRectOffset = Vector2.new((b.icon % 4) * 128, math.floor(b.icon / 4) * 128),
				ImageRectSize = Vector2.new(128, 128), ScaleType = Enum.ScaleType.Fit, Visible = false,
			}),
			UI.New("TextLabel", { Name = "Glyph", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.5, 0.5), Text = GLYPH[b.name] or "", TextScaled = true, Font = Enum.Font.GothamBold, TextColor3 = Color3.new(1, 1, 1) }),
		})
		buttons[b.name] = btn
		local action = if b.name == "Fire2" then "Fire" else b.name
		btn.InputBegan:Connect(function(io)
			if io.UserInputType == Enum.UserInputType.Touch then
				if action == "Aim" or action == "Sprint" or action == "Crouch" then
					fire(action, not held[action]) -- alternar en táctil
				elseif action == "Board" then
					fire("Board", not held.Board)
				else
					fire(action, true)
				end
				btn.BackgroundColor3 = Color3.new(1, 1, 1)
				UI.Tween(btn, 0.06, { BackgroundTransparency = 0.7 })
				local sc = btn:FindFirstChildOfClass("UIScale") or UI.New("UIScale", { Parent = btn })
				sc.Scale = 0.88
				UI.Tween(sc, 0.18, { Scale = 1 }, Enum.EasingStyle.Back)
			end
		end)
		btn.InputEnded:Connect(function(io)
			if io.UserInputType == Enum.UserInputType.Touch then
				if action == "Fire" or action == "Reload" or action == "Melee" or action == "Pause" or action == "Jump" then
					fire(action, false)
				end
				Input.RefreshTouch()
			end
		end)
	end
	local root = game:GetService("ReplicatedStorage"):WaitForChild("GunGame")
	root:GetAttributeChangedSignal("TouchIcons"):Connect(Input.RefreshTouch)
	Input.RefreshTouch()
end

function Input.SetEnabled(v: boolean)
	Input.Enabled = v
	if not v then
		Input.ReleaseAll()
	end
	Input.RefreshTouch()
end

function Input.Start()
	buildTouch()
	setInputType(UserInputService:GetLastInputType())
	UserInputService.LastInputTypeChanged:Connect(setInputType)
	State.SettingsChanged:Connect(function()
		Input.RefreshTouch()
	end)

	UserInputService.InputBegan:Connect(function(io, processed)
		if io.KeyCode == keyFor("KeyPause") or io.KeyCode == Enum.KeyCode.ButtonStart then
			fire("Pause", true)
			fire("Pause", false)
			return
		end
		if io.KeyCode == keyFor("KeyBoard") or io.KeyCode == Enum.KeyCode.ButtonSelect then
			fire("Board", true)
			return
		end
		if processed or not Input.Enabled then
			return
		end
		if io.UserInputType == Enum.UserInputType.MouseButton1 then
			fire("Fire", true)
		elseif io.UserInputType == Enum.UserInputType.MouseButton2 then
			fire("Aim", true)
		elseif io.UserInputType == Enum.UserInputType.Touch then
			local vp = workspace.CurrentCamera.ViewportSize
			local onCamSide = if State.Settings.LeftHanded then io.Position.X < vp.X * 0.6 else io.Position.X > vp.X * 0.4
			if not cameraTouch and onCamSide then
				cameraTouch = io
				lastTouchPos = Vector2.new(io.Position.X, io.Position.Y)
			end
		elseif GAMEPAD[io.KeyCode] then
			local a = GAMEPAD[io.KeyCode]
			fire(a, if a == "Sprint" or a == "Crouch" then not held[a] else true)
		else
			local a = mapKey(io.KeyCode)
			if a then
				fire(a, if a == "Crouch" then not held.Crouch else true)
				if a == "Reload" or a == "Melee" or a == "View" then
					fire(a, false)
				end
			end
		end
	end)

	UserInputService.InputEnded:Connect(function(io)
		if io.KeyCode == keyFor("KeyBoard") or io.KeyCode == Enum.KeyCode.ButtonSelect then
			fire("Board", false)
			return
		end
		if io == cameraTouch then
			cameraTouch = nil
			lastTouchPos = nil
		end
		if io.UserInputType == Enum.UserInputType.MouseButton1 then
			fire("Fire", false)
		elseif io.UserInputType == Enum.UserInputType.MouseButton2 then
			fire("Aim", false)
		elseif GAMEPAD[io.KeyCode] and GAMEPAD[io.KeyCode] ~= "Sprint" and GAMEPAD[io.KeyCode] ~= "Crouch" then
			fire(GAMEPAD[io.KeyCode], false)
		else
			local a = mapKey(io.KeyCode)
			if a == "Sprint" then
				fire("Sprint", false)
			end
		end
	end)

	UserInputService.InputChanged:Connect(function(io, processed)
		if not Input.Enabled or Cam.Mode ~= "FPS" or State.Paused then
			return
		end
		if io.UserInputType == Enum.UserInputType.MouseMovement then
			if UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter then
				Cam.AddLook(io.Delta.X * 0.22, io.Delta.Y * 0.22)
			end
		elseif io == cameraTouch and lastTouchPos then
			local p = Vector2.new(io.Position.X, io.Position.Y)
			local d = p - lastTouchPos
			lastTouchPos = p
			Cam.AddLook(d.X * 0.3, d.Y * 0.3)
		end
	end)

	-- stick derecho del mando
	game:GetService("RunService").RenderStepped:Connect(function(dt)
		if not Input.Enabled or Cam.Mode ~= "FPS" or State.Paused then
			return
		end
		local states = UserInputService:GetGamepadState(Enum.UserInputType.Gamepad1)
		for _, s in states do
			if s.KeyCode == Enum.KeyCode.Thumbstick2 then
				local v = Vector2.new(s.Position.X, s.Position.Y)
				if v.Magnitude > 0.15 then
					local curve = v * v.Magnitude
					Cam.AddLook(curve.X * 240 * dt, -curve.Y * 180 * dt)
				end
			end
		end
	end)

	GuiService.MenuOpened:Connect(function()
		Input.ReleaseAll()
	end)
	Players.LocalPlayer.CharacterRemoving:Connect(function()
		Input.ReleaseAll()
	end)
end

return Input
