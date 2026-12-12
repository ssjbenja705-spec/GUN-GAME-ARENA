-- InputController: traduce teclado/ratón, mando y pantalla táctil a acciones del juego:
--   Fire, Aim, Reload, Melee, Sprint, Board, Pause, View (+ movimiento/salto nativos de Roblox).
-- Teclas configurables desde Ajustes. En móvil crea un grupo compacto de botones (tamaño, opacidad
-- y modo zurdo configurables) y mueve la cámara con cualquier dedo de la zona libre o arrastrando
-- desde DISPARAR/APUNTAR, de modo que se puede disparar y girar a la vez (multitáctil).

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
-- Dedos que mueven la cámara (multitáctil): los que empiezan en la zona libre y también los que
-- empiezan en DISPARAR / APUNTAR (se puede arrastrar el botón para mirar mientras se dispara).
local lookTouches: { [InputObject]: Vector2 } = {}
local buttons: { [string]: GuiObject } = {}

local function fire(name: string, began: boolean)
	if held[name] == began and name ~= "Reload" and name ~= "Melee" then
		return
	end
	held[name] = began
	Input.Action:Fire(name, began)
end

-- grados por punto de pantalla / por píxel de ratón con sensibilidad 1 (valores base de la cámara
-- por defecto de Roblox: ~0,36°/px con ratón; el táctil algo más rápido porque el dedo recorre menos)
Input.MOUSE_DEG = 0.36
Input.TOUCH_DEG = 0.45
local DRAG_LOOK = { Fire = true, Fire2 = true, Aim = true }

local function addLookTouch(io: InputObject)
	lookTouches[io] = Vector2.new(io.Position.X, io.Position.Y)
end

-- botones que se sueltan al levantar el dedo (esté donde esté): dedo → acción
local RELEASE_ON_END = { Fire = true, Reload = true, Melee = true, Pause = true, Jump = true }
local pressTouches: { [InputObject]: string } = {}

local function releaseTouch(io: InputObject)
	lookTouches[io] = nil
	local action = pressTouches[io]
	if action then
		pressTouches[io] = nil
		-- con DISPARAR a ambos lados, seguir disparando mientras quede otro dedo encima
		for _, a in pressTouches do
			if a == action then
				return
			end
		end
		fire(action, false)
	end
end

function Input.SetHeld(name: string, v: boolean)
	held[name] = v
end

function Input.IsHeld(name: string): boolean
	return held[name] == true
end

function Input.ReleaseAll()
	table.clear(lookTouches)
	table.clear(pressTouches)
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
-- La distribución vive en Shared/TouchLayout (los tests comprueban que no hay superposiciones).
local TouchLayout = require(game:GetService("ReplicatedStorage"):WaitForChild("GunGame"):WaitForChild("Shared"):WaitForChild("TouchLayout"))
local REF_H = TouchLayout.REF_H
local LAYOUT = TouchLayout.Buttons
Input.LAYOUT = LAYOUT
local GLYPH = { Fire = "●", Fire2 = "●", Aim = "◎", Reload = "↻", Melee = "✕", Sprint = "»", Crouch = "▼", Jump = "▲", Board = "☰", Pause = "II" }
local DARK = Color3.fromRGB(12, 14, 18)

local function iconSheet(): string?
	local root = game:GetService("ReplicatedStorage"):FindFirstChild("GunGame")
	local v = root and root:GetAttribute("TouchIcons")
	return if type(v) == "string" and v ~= "" then v else nil
end

-- El botón de salto nativo de Roblox queda encima del panel de munición: se usa el nuestro (SALTAR)
local function hideNativeJump(show: boolean)
	local pg = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	local tg = pg and pg:FindFirstChild("TouchGui")
	local frame = tg and tg:FindFirstChild("TouchControlFrame")
	local jump = frame and frame:FindFirstChild("JumpButton") :: GuiObject?
	if jump then
		jump.Visible = not show
	end
end

function Input.RefreshTouch()
	local show = Input.Enabled and Cam.InputType == "Touch" and not State.Paused
	hideNativeJump(show)
	if touchGui then
		touchGui.Enabled = show
		local s = State.Settings
		local op = s.TouchOpacity
		local sheet = iconSheet()
		local vp = workspace.CurrentCamera.ViewportSize
		local k = TouchLayout.Scale(vp.X, vp.Y) -- teléfonos pequeños ↔ tabletas
		for _, b in LAYOUT do
			local btn = buttons[b.name]
			if btn then
				local size = b.size * k * s.TouchScale
				local right = (b.side == "R") ~= (s.LeftHanded == true)
				btn.AnchorPoint = Vector2.new(0.5, 0.5)
				btn.Position = UDim2.new(if right then 1 else 0, (if right then -b.dx else b.dx) * k, if b.y < 0 then 1 else 0, b.y * k)
				btn.Size = UDim2.fromOffset(size, size)
				local action = if b.name == "Fire2" then "Fire" else b.name
				local on = b.toggle and (held[action] == true or (action == "Melee" and (Input :: any).KnifeOn == true))
				btn.BackgroundColor3 = if on then UI.Accent else DARK
				btn.BackgroundTransparency = if on then 1 - 0.6 * op else 1 - 0.42 * op
				local stroke = btn:FindFirstChildOfClass("UIStroke")
				if stroke then
					stroke.Color = if on then UI.Accent else Color3.new(1, 1, 1)
					stroke.Transparency = 1 - (if on then 0.9 else 0.35) * op
					stroke.Thickness = if on then 2 else 1
				end
				local img = btn:FindFirstChild("Icon") :: ImageLabel?
				local glyph = btn:FindFirstChild("Glyph") :: TextLabel?
				if img then
					img.Visible = false -- botones con texto, como las referencias
					if sheet then
						img.Image = sheet
					end
					img.ImageTransparency = 1 - op
				end
				if glyph then
					glyph.Visible = true
					glyph.TextTransparency = 1 - op
				end
				local cap = btn:FindFirstChild("Caption") :: TextLabel?
				if cap then
					cap.TextSize = math.floor(10 * k + 0.5)
					cap.Size = UDim2.fromOffset(110 * k, 13 * k)
					cap.TextTransparency = 1 - op
					cap.TextStrokeTransparency = 1 - 0.7 * op
				end
			end
		end
	end
end

-- Botón táctil bajo un dedo (o nil). Medido en Studio (simulador iPhone): InputObject.Position de un
-- toque ya está en las mismas coordenadas que AbsolutePosition de una ScreenGui con IgnoreGuiInset
-- (toque en 675,217 = centro de DISPARAR 676,217 con inset 58). Zona táctil un 15 % mayor que el dibujo.
local function hitButton(pos: Vector3): any?
	if not touchGui or not touchGui.Enabled then
		return nil
	end
	local p = Vector2.new(pos.X, pos.Y)
	if not touchGui.IgnoreGuiInset then
		p -= GuiService:GetGuiInset()
	end
	local best, bestD = nil, math.huge
	for _, b in LAYOUT do
		local btn = buttons[b.name]
		if btn and btn.Visible then
			local c = btn.AbsolutePosition + btn.AbsoluteSize / 2
			local r = btn.AbsoluteSize.X / 2 * 1.15
			local d = (p - c).Magnitude
			if d <= r and d < bestD then
				best, bestD = b, d
			end
		end
	end
	return best
end

local function pressButton(b: any, io: InputObject)
	local btn = buttons[b.name]
	local action = if b.name == "Fire2" then "Fire" else b.name
	if action == "Aim" or action == "Sprint" or action == "Crouch" then
		fire(action, not held[action]) -- alternar en táctil
	elseif action == "Board" then
		fire("Board", not held.Board)
	else
		fire(action, true)
		if RELEASE_ON_END[action] then
			pressTouches[io] = action
		end
	end
	if DRAG_LOOK[b.name] then
		addLookTouch(io)
	end
	if btn then
		btn.BackgroundColor3 = Color3.new(1, 1, 1)
		UI.Tween(btn, 0.06, { BackgroundTransparency = 0.7 })
		local sc = btn:FindFirstChildOfClass("UIScale") or UI.New("UIScale", { Parent = btn })
		sc.Scale = 0.88
		UI.Tween(sc, 0.18, { Scale = 1 }, Enum.EasingStyle.Back)
		task.delay(0.15, Input.RefreshTouch)
	end
end

local function buildTouch()
	local sg = UI.Screen("TouchControls", 20, false)
	-- los botones usan su propia escala por altura de pantalla (REF_H); sin la escala global de la UI,
	-- que en un teléfono los reducía casi a la mitad y los bajaba encima del panel de munición
	local globalScale = sg:FindFirstChildOfClass("UIScale")
	if globalScale then
		globalScale:Destroy()
	end
	sg.Enabled = false
	touchGui = sg
	for _, b in LAYOUT do
		-- Frame (no botón): la interfaz no captura el dedo, así se puede arrastrar para mirar.
		-- La pulsación se detecta en UserInputService con hitButton().
		local btn = UI.New("Frame", { Name = b.name, Active = false, BackgroundColor3 = DARK, Parent = sg }, {
			UI.New("UICorner", { CornerRadius = UDim.new(1, 0) }),
			UI.New("UIStroke", { Color = Color3.new(1, 1, 1), Transparency = 0.5, Thickness = 1.5 }),
			UI.New("ImageLabel", {
				Name = "Icon", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(0.56, 0.56), ImageRectOffset = Vector2.new((b.icon % 4) * 128, math.floor(b.icon / 4) * 128),
				ImageRectSize = Vector2.new(128, 128), ScaleType = Enum.ScaleType.Fit, Visible = false,
			}),
			UI.New("TextLabel", { Name = "Glyph", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.86, 0.42), Text = b.label or GLYPH[b.name] or "", TextScaled = true, Font = Enum.Font.GothamMedium, TextColor3 = Color3.new(1, 1, 1), TextStrokeTransparency = 0.7 }),
			if false
				then UI.New("TextLabel", {
					Name = "Caption", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 1, 2),
					Size = UDim2.fromOffset(110, 13), Text = b.label, TextSize = 10, Font = Enum.Font.GothamBold,
					TextColor3 = Color3.new(1, 1, 1), TextStrokeColor3 = Color3.new(0, 0, 0), TextStrokeTransparency = 0.4,
				})
				else nil,
		})
		buttons[b.name] = btn
	end
	local root = game:GetService("ReplicatedStorage"):WaitForChild("GunGame")
	root:GetAttributeChangedSignal("TouchIcons"):Connect(Input.RefreshTouch)
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(Input.RefreshTouch)
	-- Roblox vuelve a mostrar su botón de salto al reaparecer: mantenerlo oculto mientras se juega en táctil
	task.spawn(function()
		while true do
			task.wait(0.5)
			if Input.Enabled and Cam.InputType == "Touch" and not State.Paused then
				hideNativeJump(true)
			end
		end
	end)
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
			local b = hitButton(io.Position)
			if workspace:GetAttribute("GGTouchDebug") then
				local f = buttons.Fire
				print("GGTOUCH", io.Position, GuiService:GetGuiInset(), f and f.AbsolutePosition, f and f.AbsoluteSize, b and b.name)
			end
			if b then
				pressButton(b, io)
			else
				local vp = workspace.CurrentCamera.ViewportSize
				local onCamSide = if State.Settings.LeftHanded then io.Position.X < vp.X * 0.6 else io.Position.X > vp.X * 0.4
				-- cualquier dedo libre en el lado de la cámara la mueve, aunque otro dedo esté disparando
				if onCamSide then
					addLookTouch(io)
				end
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
		if io.UserInputType == Enum.UserInputType.Touch then
			releaseTouch(io)
			return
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
				local m = Input.MOUSE_DEG
				Cam.AddLook(io.Delta.X * m, io.Delta.Y * m)
			end
		end
	end)

	-- Dedos de cámara: se lee la posición de cada uno en cada fotograma. Roblox no envía InputChanged
	-- al servicio global para un dedo que empezó sobre un botón, así que no se depende de ese evento.
	-- También se detecta aquí el fin de cada toque (por si InputEnded no llega a un botón arrastrado).
	game:GetService("RunService"):BindToRenderStep("GGTouchLook", Enum.RenderPriority.Input.Value, function()
		for io in pressTouches do
			if io.UserInputState == Enum.UserInputState.End or io.UserInputState == Enum.UserInputState.Cancel then
				releaseTouch(io)
			end
		end
		local active = Input.Enabled and Cam.Mode == "FPS" and not State.Paused
		local m = Input.TOUCH_DEG * (State.Settings.TouchSens or 1)
		for io, last in lookTouches do
			if io.UserInputState == Enum.UserInputState.End or io.UserInputState == Enum.UserInputState.Cancel then
				releaseTouch(io)
			else
				local p = Vector2.new(io.Position.X, io.Position.Y)
				lookTouches[io] = p
				if active then
					local d = p - last
					if d.X ~= 0 or d.Y ~= 0 then
						Cam.AddLook(d.X * m, d.Y * m)
					end
				end
			end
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
