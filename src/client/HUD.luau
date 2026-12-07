-- HUD: interfaz de combate.
--  Superior: tiempo, mapa, modo, estado · Lateral: radar + clasificación compacta con líder
--  Centro: mira según equipamiento, marcador de impactos, mensajes, presentador, avisos
--  Inferior: nivel X/20, progreso, equipamiento actual/siguiente, munición, recarga y carga
--  Escala, opacidad, lado de la tabla, color de mira y daltonismo configurables.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("GunGame"):WaitForChild("Shared")
local WeaponConfig = require(Shared.WeaponConfig)
local MapConfig = require(Shared.MapConfig)
local UIConfig = require(Shared.UIConfig)
local GameConfig = require(Shared.GameConfig)
local Rules = require(Shared.Rules)
local State = require(script.Parent.State)
local UI = require(script.Parent.UIKit)
local Audio = require(script.Parent.AudioController)
local Weapon = require(script.Parent.WeaponController)
local Effects = require(script.Parent.EffectsController)
local Cam = require(script.Parent.CameraController)

local HUD = {}
local player = Players.LocalPlayer
local C = UI.C
local sg: ScreenGui
local root: Frame
local refs: any = {}
local feedItems: { Frame } = {}
local radarBlips: { [number]: { t: number, x: number, z: number } } = {}
local respawnAt = 0
local protectUntil = 0

local CROSS_COLORS = { Blanco = Color3.new(1, 1, 1), Verde = Color3.fromRGB(90, 255, 120), Amarillo = Color3.fromRGB(255, 230, 60), Cian = Color3.fromRGB(80, 230, 255), Rosa = Color3.fromRGB(255, 110, 200) }

local function cb(): any
	return UIConfig.ColorBlind[State.Settings.ColorBlind] or UIConfig.ColorBlind.None
end

local function txt(props: { [string]: any }): TextLabel
	props.TextStrokeTransparency = props.TextStrokeTransparency or 0.6
	return UI.Text(props)
end

-- Mensaje central temporal (no tapa el centro exacto: aparece por encima de la mira)
local msgQueue = 0
local function centerMsg(text: string, color: Color3?, size: number?, dur: number?)
	msgQueue += 1
	local y = 0.3 + ((msgQueue - 1) % 3) * 0.045
	local t = txt({ Text = text, Font = UI.F.Title, Size = size or 26, TextColor3 = color or C.Text, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, y), Box = UDim2.new(0, 700, 0, (size or 26) + 8), TextTransparency = 1, Parent = root })
	local sc = UI.New("UIScale", { Scale = 1.4, Parent = t })
	UI.Tween(t, 0.15, { TextTransparency = 0 })
	UI.Tween(sc, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
	task.delay(dur or 2, function()
		UI.Tween(t, 0.3, { TextTransparency = 1, TextStrokeTransparency = 1 })
		task.wait(0.32)
		t:Destroy()
		msgQueue = math.max(0, msgQueue - 1)
	end)
end
HUD.CenterMsg = centerMsg

local function addFeed(e: any)
	local f = UI.New("Frame", { Size = UDim2.new(1, 0, 0, 24), BackgroundColor3 = C.Bg, BackgroundTransparency = 0.45, LayoutOrder = -os.clock() * 100, Parent = refs.feed }, { UI.Corner(4), UI.Pad(4) })
	local enemy = cb().Enemy
	local me = player.DisplayName
	local function name(n: string?): string
		if not n then
			return ""
		end
		local col = if n == me then cb().Self else Color3.new(1, 1, 1)
		return string.format('<font color="#%s">%s</font>', col:ToHex(), n)
	end
	local text
	if e.suicide then
		text = name(e.victim) .. "  <font color=\"#aaaaaa\">se eliminó</font>"
	else
		local wcol = if e.melee then cb().Warn else (e.color or C.Accent)
		local tag = string.format('<font color="#%s">[%s]</font>', wcol:ToHex(), e.weapon or "")
		text = name(e.killer) .. "  " .. tag .. (if e.head then " ◎" else "") .. "  " .. name(e.victim)
	end
	txt({ Text = text, Size = 14, Box = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Right, Parent = f })
	local _ = enemy
	table.insert(feedItems, f)
	while #feedItems > 5 do
		table.remove(feedItems, 1):Destroy()
	end
	task.delay(6, function()
		if f.Parent then
			UI.Tween(f, 0.3, { BackgroundTransparency = 1 })
			task.wait(0.3)
			f:Destroy()
			local i = table.find(feedItems, f)
			if i then
				table.remove(feedItems, i)
			end
		end
	end)
end

local function buildCrosshair()
	local ch = UI.New("Frame", { Name = "Crosshair", Size = UDim2.fromOffset(80, 80), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), BackgroundTransparency = 1, Parent = root })
	refs.cross = ch
	refs.crossParts = {}
	for i, rot in { 0, 90, 180, 270 } do
		local l = UI.New("Frame", { Size = UDim2.fromOffset(2, 9), AnchorPoint = Vector2.new(0.5, 1), BorderSizePixel = 0, Parent = ch, Rotation = rot })
		refs.crossParts[i] = l
	end
	refs.dot = UI.New("Frame", { Size = UDim2.fromOffset(4, 4), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), BorderSizePixel = 0, Parent = ch }, { UI.New("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	refs.ring = UI.New("Frame", { Size = UDim2.fromOffset(30, 30), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), BackgroundTransparency = 1, Parent = ch }, { UI.New("UICorner", { CornerRadius = UDim.new(1, 0) }), UI.New("UIStroke", { Thickness = 1.5, Color = Color3.new(1, 1, 1) }) })
	refs.diamond = UI.New("Frame", { Size = UDim2.fromOffset(14, 14), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Rotation = 45, BackgroundTransparency = 1, Parent = ch }, { UI.New("UIStroke", { Thickness = 1.5, Color = Color3.new(1, 1, 1) }) })
	-- marcador de impacto
	refs.hit = UI.New("Frame", { Size = UDim2.fromOffset(26, 26), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), BackgroundTransparency = 1, Rotation = 45, Parent = ch })
	for i = 1, 4 do
		UI.New("Frame", { Size = UDim2.fromOffset(2, 8), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5 + (if i == 1 then 0 elseif i == 2 then 0 else (i == 3 and -0.4 or 0.4)), 0.5 + (if i == 1 then -0.4 elseif i == 2 then 0.4 else 0)), Rotation = if i > 2 then 90 else 0, BorderSizePixel = 0, BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 1, Name = "H" .. i, Parent = refs.hit })
	end
end

local function styleCrosshair()
	local def = Weapon.Def
	local col = CROSS_COLORS[State.Settings.Crosshair] or Color3.new(1, 1, 1)
	local style = def.Crosshair
	for _, l in refs.crossParts do
		l.BackgroundColor3 = col
		l.Visible = style == "cross" or style == "bracket" or style == "chevron" or style == "circle"
	end
	refs.dot.BackgroundColor3 = col
	refs.dot.Visible = style ~= "ring"
	refs.ring.Visible = style == "ring" or style == "circle"
	refs.ring.UIStroke.Color = col
	refs.diamond.Visible = style == "diamond"
	refs.diamond.UIStroke.Color = col
end

local function hitmarker(kill: boolean, head: boolean)
	local col = if kill then cb().Enemy elseif head then cb().Warn else Color3.new(1, 1, 1)
	for _, f in refs.hit:GetChildren() do
		if f:IsA("Frame") then
			f.BackgroundColor3 = col
			f.BackgroundTransparency = 0
			UI.Tween(f, 0.35, { BackgroundTransparency = 1 })
		end
	end
	refs.hit.Size = UDim2.fromOffset(if kill then 38 else 26, if kill then 38 else 26)
	UI.Tween(refs.hit, 0.2, { Size = UDim2.fromOffset(26, 26) })
end

local function damageIndicator(from: Vector3?)
	UI.Tween(refs.vignette, 0.05, { BackgroundTransparency = 0.25 })
	task.delay(0.1, function()
		UI.Tween(refs.vignette, 0.8, { BackgroundTransparency = 1 })
	end)
	if not from then
		return
	end
	local cf = workspace.CurrentCamera.CFrame
	local rel = cf:PointToObjectSpace(from)
	local ang = math.deg(math.atan2(rel.X, -rel.Z))
	local arrow = UI.New("Frame", { Size = UDim2.fromOffset(240, 240), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), BackgroundTransparency = 1, Rotation = ang, Parent = root })
	local bar = UI.New("Frame", { Size = UDim2.fromOffset(60, 8), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0), BackgroundColor3 = cb().Enemy, BorderSizePixel = 0, Parent = arrow }, { UI.Corner(4) })
	UI.Tween(bar, 1.2, { BackgroundTransparency = 1 })
	task.delay(1.25, function()
		arrow:Destroy()
	end)
end

local function updateLevel(def: any, level: number)
	local total = WeaponConfig.Count()
	refs.level.Text = string.format("NIVEL <b>%02d</b> / %d", level, total)
	-- pequeña animación de transición del indicador de nivel
	local sc = refs.level:FindFirstChildOfClass("UIScale") or UI.New("UIScale", { Parent = refs.level })
	sc.Scale = 1.35
	UI.Tween(sc, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
	refs.myLvl.Text = string.format("%02d", level)
	-- icono 3D del equipamiento actual
	refs.iconHolder:ClearAllChildren()
	UI.WeaponIcon(refs.iconHolder, def.Id, UDim2.fromScale(1, 1))
	refs.weapon.Text = def.Name
	refs.weapon.TextColor3 = def.Color
	refs.category.Text = string.upper(def.Category) .. " · " .. def.Desc
	local nxt = if level < total then WeaponConfig.Get(level + 1).Name else "¡VICTORIA!"
	refs.next.Text = "SIGUIENTE: " .. nxt
	for i, pip in refs.pips do
		pip.BackgroundColor3 = if i < level then UI.Accent elseif i == level then Color3.new(1, 1, 1) else C.Panel2
		pip.Size = if i == level then UDim2.new(1 / total, -2, 1, 4) else UDim2.new(1 / total, -2, 1, 0)
	end
	refs.finalGlow.Enabled = level == total
	styleCrosshair()
end

local function updateBoard()
	local rows = State.Board
	local list = refs.board
	UI.Clear(list)
	local total = State.Match.levels or WeaponConfig.Count()
	local my = State.MyRow()
	local shown = 0
	for _, r in rows do
		if shown >= 5 and r.UserId ~= player.UserId then
			continue
		end
		shown += 1
		local mine = r.UserId == player.UserId
		local row = UI.New("Frame", { Size = UDim2.new(1, 0, 0, 26), BackgroundColor3 = if mine then UI.Accent else C.Bg, BackgroundTransparency = if mine then 0.55 else 0.35, LayoutOrder = r.Pos, Parent = list }, { UI.Corner(4) })
		local crown = if r.Pos == 1 then "♛ " else ""
		txt({ Text = string.format("%s%d. %s%s", crown, r.Pos, r.Name, if r.Connected then "" else " (desc.)"), Size = 14, Font = if r.Pos == 1 then UI.F.Bold else UI.F.Medium, TextColor3 = if r.Pos == 1 then C.Gold elseif r.Connected then C.Text else C.Dim, Box = UDim2.new(0.68, -6, 1, 0), Position = UDim2.fromOffset(6, 0), TextTruncate = Enum.TextTruncate.AtEnd, TextWrapped = false, Parent = row })
		txt({ Text = string.format("%d/%d", r.Level, total), Size = 14, Font = UI.F.Bold, Box = UDim2.new(0.32, -6, 1, 0), Position = UDim2.fromScale(0.68, 0), TextXAlignment = Enum.TextXAlignment.Right, Parent = row })
		local prog = UI.New("Frame", { Size = UDim2.new(r.Level / total, 0, 0, 2), Position = UDim2.new(0, 0, 1, -2), BackgroundColor3 = if r.Pos == 1 then C.Gold else UI.Accent, BorderSizePixel = 0, Parent = row })
		local _ = prog
	end
	local leader = rows[1]
	if leader then
		refs.leadLvl.Text = string.format("%02d", leader.Level)
		refs.leadName.Text = if leader.UserId == player.UserId then "LÍDER: TÚ" else ("LÍDER: " .. string.upper(leader.Name))
	end
	if my then
		refs.pos.Text = string.format("POSICIÓN <b>%d</b>º · %d BAJAS", my.Pos, my.Kills)
	end
end

local function radarDraw()
	local frame = refs.radar
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	for _, c in frame:GetChildren() do
		if c.Name == "Blip" then
			c:Destroy()
		end
	end
	if not hrp then
		return
	end
	local now = os.clock()
	local yaw = Cam.Yaw()
	local range = 110
	for uid, b in radarBlips do
		if uid ~= player.UserId and now - b.t < GameConfig.ShotRevealTime + 0.6 then
			local rel = Vector3.new(b.x, 0, b.z) - Vector3.new(hrp.Position.X, 0, hrp.Position.Z)
			local rot = CFrame.Angles(0, -yaw, 0):VectorToWorldSpace(rel)
			local x, y = rot.X / range, rot.Z / range
			if math.sqrt(x * x + y * y) <= 1 then
				local fade = math.clamp(1 - (now - b.t) / (GameConfig.ShotRevealTime + 0.6), 0, 1)
				UI.New("Frame", { Name = "Blip", Size = UDim2.fromOffset(8, 8), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5 + x * 0.5, 0.5 + y * 0.5), BackgroundColor3 = cb().Enemy, BackgroundTransparency = 1 - fade, BorderSizePixel = 0, Parent = frame }, { UI.New("UICorner", { CornerRadius = UDim.new(1, 0) }) })
			end
		end
	end
end

local function build()
	sg = UI.Screen("MatchHUD", 10, true)
	sg.Enabled = false
	root = UI.New("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = sg })
	refs.vignette = UI.New("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(180, 0, 0), BackgroundTransparency = 1, BorderSizePixel = 0, Parent = root }, { UI.New("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.3, 0.85), NumberSequenceKeypoint.new(0.7, 0.85), NumberSequenceKeypoint.new(1, 0) }) }) })
	refs.flash = UI.New("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 1, BorderSizePixel = 0, Parent = root })
	-- superior
	-- marcador superior: tu nivel · [ reloj ] · nivel del líder (estilo táctico)
	local top = UI.Panel({ Size = UDim2.fromOffset(440, 66), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 10), Parent = root })
	refs.timer = txt({ Text = "[ 10:00 ]", Font = UI.F.Mono, Size = 24, TextXAlignment = Enum.TextXAlignment.Center, Box = UDim2.new(0.4, 0, 0, 30), Position = UDim2.new(0.3, 0, 0, 8), Parent = top })
	refs.myLvl = txt({ Text = "01", Font = UI.F.Title, Size = 28, TextColor3 = C.Info, TextXAlignment = Enum.TextXAlignment.Right, Box = UDim2.new(0.3, -12, 0, 32), Position = UDim2.fromOffset(0, 6), Parent = top })
	refs.leadLvl = txt({ Text = "01", Font = UI.F.Title, Size = 28, TextColor3 = C.Bad, TextXAlignment = Enum.TextXAlignment.Left, Box = UDim2.new(0.3, -12, 0, 32), Position = UDim2.new(0.7, 12, 0, 6), Parent = top })
	txt({ Text = "TÚ", Font = UI.F.Bold, Size = 10, TextColor3 = C.Info, TextXAlignment = Enum.TextXAlignment.Right, Box = UDim2.new(0.3, -12, 0, 12), Position = UDim2.fromOffset(0, 38), Parent = top })
	refs.leadName = txt({ Text = "LÍDER", Font = UI.F.Bold, Size = 10, TextColor3 = C.Bad, TextXAlignment = Enum.TextXAlignment.Left, Box = UDim2.new(0.3, -12, 0, 12), Position = UDim2.new(0.7, 12, 0, 38), TextTruncate = Enum.TextTruncate.AtEnd, TextWrapped = false, Parent = top })
	refs.mapline = txt({ Text = "", Size = 11, TextColor3 = C.Dim, TextXAlignment = Enum.TextXAlignment.Center, Box = UDim2.new(0.4, 0, 0, 16), Position = UDim2.new(0.3, 0, 0, 40), TextTruncate = Enum.TextTruncate.AtEnd, TextWrapped = false, Parent = top })
	refs.top = top
	-- lateral: radar + tabla
	local side = UI.New("Frame", { Size = UDim2.fromOffset(250, 420), Position = UDim2.fromOffset(12, 12), BackgroundTransparency = 1, Parent = root })
	refs.side = side
	refs.radar = UI.New("Frame", { Size = UDim2.fromOffset(130, 130), BackgroundColor3 = C.Bg, BackgroundTransparency = 0.35, ClipsDescendants = true, Parent = side }, {
		UI.New("UICorner", { CornerRadius = UDim.new(1, 0) }),
		UI.New("UIStroke", { Color = C.Line, Transparency = 0.2 }),
		UI.New("Frame", { Size = UDim2.fromOffset(8, 8), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Rotation = 45 }),
		UI.New("Frame", { Size = UDim2.new(1, 0, 0, 1), Position = UDim2.fromScale(0, 0.5), BackgroundColor3 = C.Line, BackgroundTransparency = 0.5, BorderSizePixel = 0 }),
		UI.New("Frame", { Size = UDim2.new(0, 1, 1, 0), Position = UDim2.fromScale(0.5, 0), BackgroundColor3 = C.Line, BackgroundTransparency = 0.5, BorderSizePixel = 0 }),
	})
	refs.sweep = UI.New("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = UI.Accent, BackgroundTransparency = 1, BorderSizePixel = 0, Parent = refs.radar }, { UI.New("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	refs.pos = txt({ Text = "", Size = 14, Font = UI.F.Bold, Position = UDim2.fromOffset(0, 138), Box = UDim2.new(1, 0, 0, 20), Parent = side })
	refs.board = UI.New("Frame", { Size = UDim2.new(1, 0, 0, 200), Position = UDim2.fromOffset(0, 162), BackgroundTransparency = 1, Parent = side }, { UI.List(nil, 3) })
	-- killfeed
	refs.feed = UI.New("Frame", { Size = UDim2.fromOffset(380, 150), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 12), BackgroundTransparency = 1, Parent = root }, { UI.New("UIListLayout", { Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Right }) })
	-- centro
	buildCrosshair()
	refs.subtitle = txt({ Text = "", Font = UI.F.Bold, Size = 18, TextColor3 = C.Gold, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 84), Box = UDim2.fromOffset(700, 24), Parent = root })
	refs.alert = txt({ Text = "", Font = UI.F.Title, Size = 22, TextColor3 = C.Bad, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.62), Box = UDim2.fromOffset(700, 30), Parent = root })
	refs.status = txt({ Text = "", Font = UI.F.Bold, Size = 16, TextColor3 = C.Info, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.67), Box = UDim2.fromOffset(500, 22), Parent = root })
	refs.chargeBack, refs.setCharge = UI.Bar(root, UDim2.fromOffset(120, 5), UDim2.new(0.5, -60, 0.5, 30))
	refs.chargeBack.Visible = false
	-- inferior: nivel
	local bottom = UI.Panel({ Size = UDim2.fromOffset(520, 92), AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -12), Parent = root })
	refs.bottom = bottom
	refs.level = txt({ Text = "NIVEL 01 / 25", Font = UI.F.Title, Size = 22, Position = UDim2.fromOffset(14, 6), Box = UDim2.fromOffset(200, 26), Parent = bottom })
	refs.weapon = txt({ Text = "", Font = UI.F.Title, Size = 22, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 6), Box = UDim2.fromOffset(290, 26), Parent = bottom })
	refs.category = txt({ Text = "", Size = 12, TextColor3 = C.Dim, Position = UDim2.fromOffset(14, 34), Box = UDim2.new(1, -28, 0, 16), TextTruncate = Enum.TextTruncate.AtEnd, TextWrapped = false, Parent = bottom })
	local pipRow = UI.New("Frame", { Size = UDim2.new(1, -28, 0, 8), Position = UDim2.fromOffset(14, 56), BackgroundTransparency = 1, Parent = bottom }, { UI.New("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 2), VerticalAlignment = Enum.VerticalAlignment.Center }) })
	refs.pips = {}
	for i = 1, WeaponConfig.Count() do
		refs.pips[i] = UI.New("Frame", { Size = UDim2.new(1 / WeaponConfig.Count(), -2, 1, 0), BackgroundColor3 = C.Panel2, BorderSizePixel = 0, LayoutOrder = i, Parent = pipRow }, { UI.Corner(2) })
	end
	refs.next = txt({ Text = "", Size = 12, Font = UI.F.Bold, TextColor3 = C.Dim, Position = UDim2.fromOffset(14, 68), Box = UDim2.new(1, -28, 0, 16), Parent = bottom })
	refs.finalGlow = UI.New("UIStroke", { Color = C.Gold, Thickness = 3, Parent = bottom })
	refs.finalGlow.Enabled = false
	-- munición
	-- tarjeta de arma: icono 3D del equipamiento + munición
	local ammo = UI.Panel({ Size = UDim2.fromOffset(300, 84), AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -12, 1, -12), Parent = root })
	refs.ammoPanel = ammo
	refs.iconHolder = UI.New("Frame", { Size = UDim2.fromOffset(130, 64), Position = UDim2.fromOffset(8, 6), BackgroundTransparency = 1, Parent = ammo })
	refs.ammo = txt({ Text = "12", Font = UI.F.Title, Size = 34, TextXAlignment = Enum.TextXAlignment.Right, Position = UDim2.new(0, 140, 0, 6), Box = UDim2.new(0, 80, 0, 38), Parent = ammo })
	refs.mag = txt({ Text = "/ 12", Font = UI.F.Bold, Size = 18, TextColor3 = C.Dim, Position = UDim2.new(0, 224, 0, 18), Box = UDim2.new(0, 70, 0, 22), Parent = ammo })
	refs.reloadTxt = txt({ Text = "", Font = UI.F.Bold, Size = 12, TextColor3 = C.Accent, TextXAlignment = Enum.TextXAlignment.Right, Position = UDim2.new(0, 140, 0, 50), Box = UDim2.new(0, 150, 0, 14), Parent = ammo })
	refs.reloadBack, refs.setReload = UI.Bar(ammo, UDim2.new(1, -20, 0, 4), UDim2.new(0, 10, 1, -9))
	-- protección / reaparición
	refs.respawn = txt({ Text = "", Font = UI.F.Title, Size = 30, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.42), Box = UDim2.fromOffset(700, 40), Parent = root })
	refs.respawnSub = txt({ Text = "", Font = UI.F.Medium, Size = 16, TextColor3 = C.Dim, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.47), Box = UDim2.fromOffset(700, 22), Parent = root })
end

local function applySettings()
	if not sg then
		return
	end
	local s = State.Settings
	local right = s.BoardSide == "Derecha"
	refs.side.Position = if right then UDim2.new(1, -262, 0, 170) else UDim2.fromOffset(12, 12)
	refs.feed.Position = if right then UDim2.new(1, -12, 0, 12) else UDim2.new(1, -12, 0, 12)
	local op = s.HudOpacity
	for _, f in { refs.top, refs.bottom, refs.ammoPanel } do
		f.BackgroundTransparency = 1 - 0.92 * op
	end
	refs.radar.BackgroundTransparency = 1 - 0.65 * op
	styleCrosshair()
end

function HUD.Show(v: boolean)
	if sg then
		sg.Enabled = v
	end
end

function HUD.Start()
	build()
	applySettings()
	State.SettingsChanged:Connect(applySettings)
	Weapon.Changed:Connect(updateLevel)
	Weapon.AmmoChanged:Connect(function(a, mag, reloading, rt)
		refs.ammo.Text = tostring(a)
		refs.ammo.TextColor3 = if a == 0 then C.Bad elseif a <= math.ceil(mag * 0.25) then C.Accent else C.Text
		refs.mag.Text = "/ " .. mag
		if Weapon.Def.Mode == "final" or Weapon.Def.Mode == "knives" then
			refs.ammo.Text = "∞"
			refs.mag.Text = ""
		end
		if reloading then
			refs.reloadTxt.Text = "RECARGANDO"
			refs.setReload(0)
			local back = refs.reloadBack:FindFirstChildOfClass("Frame") :: Frame
			back.Size = UDim2.fromScale(0, 1)
			UI.Tween(back, rt, { Size = UDim2.fromScale(1, 1) }, Enum.EasingStyle.Linear)
		else
			refs.reloadTxt.Text = if a == 0 then "SIN CARGA · RECARGA" else ""
			refs.setReload(if mag > 0 then a / mag else 1)
		end
	end)
	Weapon.Charge:Connect(function(c)
		refs.chargeBack.Visible = c > 0
		refs.setCharge(c)
	end)
	Effects.LevelFlash:Connect(function(color)
		refs.flash.BackgroundColor3 = color
		refs.flash.BackgroundTransparency = 0.7
		UI.Tween(refs.flash, 0.5, { BackgroundTransparency = 1 })
	end)
	State.BoardChanged:Connect(updateBoard)
	Audio.Subtitle:Connect(function(text)
		if not State.Settings.Subtitles then
			return
		end
		refs.subtitle.Text = "“" .. text .. "”"
		refs.subtitle.TextTransparency = 0
		task.delay(2.6, function()
			if refs.subtitle.Text == "“" .. text .. "”" then
				UI.Tween(refs.subtitle, 0.4, { TextTransparency = 1 })
			end
		end)
	end)
	Audio.Cue:Connect(function(key, pos)
		-- accesibilidad: dirección de sonidos importantes
		if key:sub(1, 5) == "Fire_" or key == "Explosion" then
			local cf = workspace.CurrentCamera.CFrame
			local rel = cf:PointToObjectSpace(pos)
			local ang = math.atan2(rel.X, -rel.Z)
			local dot = UI.New("Frame", { Size = UDim2.fromOffset(10, 10), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, math.sin(ang) * 120, 0.5, -math.cos(ang) * 120), BackgroundColor3 = cb().Warn, Parent = root }, { UI.New("UICorner", { CornerRadius = UDim.new(1, 0) }) })
			UI.Tween(dot, 1, { BackgroundTransparency = 1 })
			task.delay(1, function()
				dot:Destroy()
			end)
		end
	end)
	State.GameEvent:Connect(function(e)
		local k = e.k
		if k == "Hit" then
			if e.shield then
				centerMsg("PROTEGIDO", C.Info, 14, 0.6)
				return
			end
			hitmarker(e.kill, e.head)
			Audio.Play(if e.head then "HitHead" else "Hit")
		elseif k == "Hurt" then
			damageIndicator(e.from)
		elseif k == "Kill" then
			Audio.Play("Kill")
			centerMsg(e.text .. string.format('  <font color="#%s">+%d</font>', UI.Accent:ToHex(), e.score or 0), if e.melee then cb().Warn else C.Text, 22, 1.8)
			if e.multi and e.multi >= 2 then
				centerMsg(if e.multi == 2 then UIConfig.Messages.DoubleKill else string.format(UIConfig.Messages.MultiKill, e.multi), C.Gold, 28, 2)
			end
		elseif k == "LevelUp" then
			Audio.Play("LevelUp")
			local def = WeaponConfig.Get(e.level)
			if e.final then
				centerMsg(UIConfig.Messages.FinalLevel, C.Gold, 40, 3)
				centerMsg(def.Name .. " · " .. def.Desc, def.Color, 18, 3)
			else
				centerMsg(string.format(UIConfig.Messages.LevelUp, e.level) .. " · " .. def.Name, def.Color, 30, 2)
			end
		elseif k == "Demoted" then
			Audio.Play("LevelDown")
			centerMsg(e.text, cb().Enemy, 22, 3)
		elseif k == "NearWin" then
			refs.alert.Text = "⚠ " .. e.text
			refs.alert.TextTransparency = 0
			task.delay(5, function()
				UI.Tween(refs.alert, 0.5, { TextTransparency = 1 })
			end)
		elseif k == "Feed" then
			addFeed(e)
		elseif k == "Died" then
			respawnAt = os.clock() + GameConfig.RespawnDelay
			refs.respawn.Text = e.text
			refs.respawnSub.Text = if e.by then "Cámara del rival · reapareces en breve" else "Reapareces en breve"
		elseif k == "Spawned" then
			respawnAt = 0
			protectUntil = os.clock() + (e.protect or 0)
			refs.respawn.Text = ""
			refs.respawnSub.Text = ""
			Audio.Play("Spawn")
		elseif k == "OOB" then
			if e.clear then
				refs.alert.Text = ""
			else
				local t0 = os.clock()
				task.spawn(function()
					while os.clock() - t0 < e.time and refs.alert.Text ~= "" or os.clock() - t0 < 0.1 do
						refs.alert.TextTransparency = 0
						refs.alert.Text = string.format(UIConfig.Messages.OutOfBounds, math.ceil(e.time - (os.clock() - t0)))
						task.wait(0.2)
					end
				end)
			end
		elseif k == "Toast" then
			centerMsg(e.text, if e.bad then C.Bad else C.Info, 16, 2.5)
		end
	end)
	State.Fx:Connect(function(e)
		if e.t == "radar" then
			local now = os.clock()
			for _, b in e.b do
				radarBlips[b.u] = { t = now, x = b.x, z = b.z }
			end
			if e.sweep then
				refs.sweep.BackgroundTransparency = 0.6
				UI.Tween(refs.sweep, 1.2, { BackgroundTransparency = 1 })
			end
		end
	end)
	local acc = 0
	RunService.RenderStepped:Connect(function(dt)
		if not sg.Enabled then
			return
		end
		acc += dt
		-- mira: abre con la dispersión y se oculta al apuntar con armas de precisión
		local spread = Weapon.Spread
		local gap = 6 + spread * 5
		for i, l in refs.crossParts do
			local a = math.rad((i - 1) * 90)
			l.Position = UDim2.new(0.5 + math.sin(a) * 0, math.sin(a) * gap, 0.5, -math.cos(a) * gap)
		end
		refs.ring.Size = UDim2.fromOffset(20 + spread * 8, 20 + spread * 8)
		refs.cross.Visible = not (Cam.Aiming and Weapon.Def.AimSpread <= 0.1) and respawnAt == 0
		if acc < 0.2 then
			return
		end
		acc = 0
		local m = State.Match
		local left = (m.matchEndsAt or 0) - State.Now()
		if m.phase == "Playing" then
			refs.timer.Text = "[ " .. Rules.FormatTime(left) .. " ]"
			refs.timer.TextColor3 = if left <= 60 then C.Bad else C.Text
		elseif m.phase == "Intro" then
			refs.timer.Text = "[ " .. Rules.FormatTime(GameConfig.MatchDuration) .. " ]"
		end
		local info = MapConfig.ById[m.mapId or ""]
		refs.mapline.Text = (if info then info.Name else "") .. " · " .. GameConfig.ModeName .. " · " .. (UIConfig.Phases[m.phase] or "") .. (if m.nearWin then " · ¡FINAL!" else "")
		if respawnAt > 0 then
			refs.respawnSub.Text = string.format("Reapareces en %d", math.max(0, math.ceil(respawnAt - os.clock())))
		end
		refs.status.Text = if os.clock() < protectUntil then "◈ PROTEGIDO" else ""
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if hum and hum.Health > 0 and hum.Health < hum.MaxHealth * 0.35 then
			refs.vignette.BackgroundTransparency = math.min(refs.vignette.BackgroundTransparency, 0.55 + 0.4 * (hum.Health / hum.MaxHealth))
		end
		radarDraw()
	end)
end

return HUD
