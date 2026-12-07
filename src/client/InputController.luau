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

-- Botones táctiles
local LAYOUT = {
	{ name = "Fire", text = "◉", label = "DISPARAR", pos = Vector2.new(-120, -170), size = 104 },
	{ name = "Fire2", text = "◉", label = "", pos = Vector2.new(-300, -330), size = 70 },
	{ name = "Aim", text = "◎", label = "APUNTAR", pos = Vector2.new(-250, -110), size = 74 },
	{ name = "Reload", text = "↻", label = "RECARGAR", pos = Vector2.new(-235, -235), size = 64 },
	{ name = "Melee", text = "✊", label = "CONTACTO", pos = Vector2.new(-110, -300), size = 64 },
	{ name = "Sprint", text = "»", label = "CORRER", pos = Vector2.new(-360, -90), size = 60 },
	{ name = "Crouch", text = "▼", label = "AGACHARSE", pos = Vector2.new(-370, -190), size = 60 },
	{ name = "Jump", text = "▲", label = "SALTAR", pos = Vector2.new(-45, -300), size = 64 },
	{ name = "Board", text = "☰", label = "", pos = Vector2.new(-70, 70), size = 46 },
	{ name = "Pause", text = "II", label = "", pos = Vector2.new(-130, 70), size = 46 },
}

function Input.RefreshTouch()
	local show = Input.Enabled and Cam.InputType == "Touch" and not State.Paused
	if touchGui then
		touchGui.Enabled = show
		local s = State.Settings
		for _, b in LAYOUT do
			local btn = buttons[b.name]
			if btn then
				local size = b.size * s.TouchScale
				local x = if s.LeftHanded then -b.pos.X else b.pos.X
				local ax = if s.LeftHanded then 0 else 1
				local ay = if b.pos.Y < 0 then 1 else 0
				btn.AnchorPoint = Vector2.new(ax == 1 and 0.5 or 0.5, 0.5)
				btn.Position = UDim2.new(ax, x, ay, b.pos.Y)
				btn.Size = UDim2.fromOffset(size, size)
				btn.BackgroundTransparency = 1 - 0.28 * s.TouchOpacity
				local lbl = btn:FindFirstChild("Glyph") :: TextLabel?
				if lbl then
					lbl.TextTransparency = 1 - s.TouchOpacity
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
		local btn = UI.New("TextButton", { Name = b.name, Text = "", AutoButtonColor = false, BackgroundColor3 = Color3.fromRGB(20, 22, 28), Parent = sg }, {
			UI.New("UICorner", { CornerRadius = UDim.new(1, 0) }),
			UI.New("UIStroke", { Color = Color3.new(1, 1, 1), Transparency = 0.15, Thickness = 2.5 }),
			UI.New("TextLabel", { Name = "Glyph", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 0.75), Text = b.text, TextScaled = true, Font = Enum.Font.GothamBlack, TextColor3 = Color3.new(1, 1, 1) }),
			UI.New("TextLabel", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 12), Position = UDim2.new(0, 0, 0.72, 0), Text = b.label, TextSize = 10, Font = Enum.Font.GothamBold, TextColor3 = Color3.new(1, 1, 1) }),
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
				UI.Tween(btn, 0.06, { BackgroundTransparency = 0.35 })
				local sc = btn:FindFirstChildOfClass("UIScale") or UI.New("UIScale", { Parent = btn })
				sc.Scale = 0.9
				UI.Tween(sc, 0.15, { Scale = 1 }, Enum.EasingStyle.Back)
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
