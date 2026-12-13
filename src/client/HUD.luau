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
	-- notificación compacta arriba a la derecha (debajo de la munición): «autor  arma  víctima»,
	-- letra 15 sobre una franja translúcida, máx. 4 filas, entra deslizándose y se va a los 4 s
	local me = player.DisplayName
	local function name(n: string?): string
		if not n then
			return ""
		end
		local col = if n == me then cb().Self else cb().Enemy
		return string.format('<font color="#%s">%s</font>', col:ToHex(), n)
	end
	local text
	if e.suicide then
		text = name(e.victim) .. '    <font color="#c8c8c8">se eliminó</font>'
	else
		local wcol = if e.melee then cb().Warn else Color3.fromRGB(200, 200, 200)
		text = name(e.killer) .. string.format('  <font color="#%s">%s%s</font>  ', wcol:ToHex(), e.weapon or "", if e.head then " ◎" else "") .. name(e.victim)
	end
	local f = UI.New("Frame", { Size = UDim2.new(1, 0, 0, 22), BackgroundTransparency = 1, LayoutOrder = -os.clock() * 100, Parent = refs.feed })
	local bg = UI.New("Frame", { AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 20), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 24, 0, 1), BackgroundColor3 = Color3.fromRGB(10, 12, 16), BackgroundTransparency = 1, BorderSizePixel = 0, Parent = f }, {
		UI.Corner(3),
		UI.New("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }),
	})
	local t = UI.New("TextLabel", { Text = text, RichText = true, Font = UI.F.Medium, TextSize = 15, TextColor3 = Color3.new(1, 1, 1), TextTransparency = 1, TextStrokeTransparency = 0.7, BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 20), Parent = bg })
	-- las filas donde participa el jugador se marcan algo más opacas para encontrarlas de un vistazo
	local mine = e.killer == me or e.victim == me
	UI.Tween(bg, 0.18, { Position = UDim2.new(1, 0, 0, 1), BackgroundTransparency = if mine then 0.3 else 0.55 })
	UI.Tween(t, 0.18, { TextTransparency = 0 })
	table.insert(feedItems, f)
	while #feedItems > 4 do
		table.remove(feedItems, 1):Destroy()
	end
	task.delay(4, function()
		if f.Parent then
			UI.Tween(t, 0.4, { TextTransparency = 1, TextStrokeTransparency = 1 })
			UI.Tween(bg, 0.4, { BackgroundTransparency = 1 })
			task.wait(0.4)
			f:Destroy()
			local i = table.find(feedItems, f)
			if i then
				table.remove(feedItems, i)
			end
		end
	end)
end

-- puntos ganados abajo a la izquierda («+100»), como en las referencias
local function scorePopup(n: number)
	if n <= 0 then
		return
	end
	local t = refs.score
	t.Text = "+" .. n
	t.TextTransparency = 0
	t.TextStrokeTransparency = 0.7
	local sc = t:FindFirstChildOfClass("UIScale") or UI.New("UIScale", { Parent = t })
	sc.Scale = 1.25
	UI.Tween(sc, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
	local stamp = os.clock()
	refs.scoreStamp = stamp
	task.delay(1.6, function()
		if refs.scoreStamp == stamp then
			UI.Tween(t, 0.5, { TextTransparency = 1, TextStrokeTransparency = 1 })
		end
	end)
end

local function buildCrosshair()
	local ch = UI.New("Frame", { Name = "Crosshair", Size = UDim2.fromOffset(80, 80), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), BackgroundTransparency = 1, Parent = root })
	refs.cross = ch
	refs.crossParts = {}
	for i, rot in { 0, 90, 180, 270 } do
		local l = UI.New("Frame", { Size = UDim2.fromOffset(2, 9), AnchorPoint = Vector2.new(0.5, 1), BorderSizePixel = 0, Parent = ch, Rotation = rot }, { UI.New("UIStroke", { Thickness = 1, Color = Color3.new(0, 0, 0), Transparency = 0.55, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }) })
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

-- qué mostrar en el centro: "hip" (retícula del arma), "adsdot" (apuntando con miras de hierro:
-- solo un punto), "none" (cuchillo o visor telescópico, que ya trae su propia cruz)
local function crossMode(): string
	local def = Weapon.Def
	if (Weapon :: any).KnifeOut or def.Mode == "knives" then
		return "none"
	end
	if Cam.Aiming then
		return if def.Optic or def.Category == "Precisión" then "none" else "adsdot"
	end
	return "hip"
end
local lastCrossMode = ""

local function styleCrosshair()
	local def = Weapon.Def
	local mode = crossMode()
	lastCrossMode = mode
	local col = CROSS_COLORS[State.Settings.Crosshair] or Color3.new(1, 1, 1)
	local style = def.Crosshair
	local pick = ({ ["Cruz"] = "cross", ["Punto"] = "dot", ["Círculo"] = "circle", ["Anillo y punto"] = "ringdot", ["Diamante"] = "diamond" } :: any)[State.Settings.CrosshairStyle or ""]
	if pick then
		style = pick
	end
	for _, l in refs.crossParts do
		l.BackgroundColor3 = col
		l.Visible = style == "cross" or style == "bracket" or style == "chevron" or style == "circle"
	end
	refs.dot.BackgroundColor3 = col
	refs.dot.Visible = style ~= "ring"
	refs.ring.Visible = style == "ring" or style == "circle" or style == "ringdot"
	refs.ring.UIStroke.Color = col
	refs.diamond.Visible = style == "diamond"
	refs.diamond.UIStroke.Color = col
	if mode ~= "hip" then
		for _, l in refs.crossParts do
			l.Visible = false
		end
		refs.ring.Visible = false
		refs.diamond.Visible = false
		refs.dot.Visible = mode == "adsdot"
	end
	refs.dot.Size = if mode == "adsdot" then UDim2.fromOffset(3, 3) else UDim2.fromOffset(4, 4)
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

-- vibración breve en mando (y móviles que la admitan); sin soporte no hace nada
local HapticService = game:GetService("HapticService")
local function haptic(strength: number, dur: number)
	pcall(function()
		local input = Enum.UserInputType.Gamepad1
		if not HapticService:IsVibrationSupported(input) or not HapticService:IsMotorSupported(input, Enum.VibrationMotor.Small) then
			return
		end
		HapticService:SetMotor(input, Enum.VibrationMotor.Small, strength)
		task.delay(dur, function()
			HapticService:SetMotor(input, Enum.VibrationMotor.Small, 0)
		end)
	end)
end

-- números de daño pequeños junto a la mira (amarillos a la cabeza); se reutilizan 6 etiquetas
local dmgPool: { TextLabel } = {}
local dmgNext = 0
local function damageNumber(amount: number?, head: boolean, kill: boolean)
	if not amount or amount <= 0 then
		return
	end
	dmgNext = dmgNext % 6 + 1
	local lab = dmgPool[dmgNext]
	if not lab then
		lab = UI.New("TextLabel", { Size = UDim2.fromOffset(60, 22), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextSize = 16, TextStrokeTransparency = 0.4, ZIndex = 20, Parent = root }) :: TextLabel
		dmgPool[dmgNext] = lab
	end
	local x = 0.5 + (math.random() - 0.5) * 0.04
	lab.Text = tostring(math.floor(amount + 0.5))
	lab.TextColor3 = if kill then cb().Enemy elseif head then cb().Warn else Color3.new(1, 1, 1)
	lab.TextTransparency = 0
	lab.TextStrokeTransparency = 0.4
	lab.Position = UDim2.new(x, 34, 0.5, -10)
	UI.Tween(lab, 0.7, { Position = UDim2.new(x, 34, 0.5, -46), TextTransparency = 1, TextStrokeTransparency = 1 })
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
	-- la escalera del modo puede tener otra longitud (p. ej. solo pistolas): rehacer las marcas
	if #refs.pips ~= total then
		for _, pip in refs.pips do
			pip:Destroy()
		end
		refs.pips = {}
		for i = 1, total do
			refs.pips[i] = UI.New("Frame", { Size = UDim2.new(1 / total, -2, 1, 0), BackgroundColor3 = C.Panel2, BorderSizePixel = 0, LayoutOrder = i, Parent = refs.pipRow }, { UI.Corner(2) })
		end
	end
	refs.level.Text = string.format("NIVEL <b>%02d</b> / %d", level, total)
	-- pequeña animación de transición del indicador de nivel
	local sc = refs.level:FindFirstChildOfClass("UIScale") or UI.New("UIScale", { Parent = refs.level })
	sc.Scale = 1.35
	UI.Tween(sc, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
	refs.myLvl.Text = string.format("%02d", level)
	refs.ammoLvl.Text = string.format("%d/%d", level, total)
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
		if shown >= (if Cam.InputType == "Touch" then 3 else 5) and r.UserId ~= player.UserId then
			continue
		end
		shown += 1
		local mine = r.UserId == player.UserId
		local row = UI.New("Frame", { Size = UDim2.new(1, 0, 0, 24), BackgroundColor3 = if mine then UI.Accent else C.Bg, BackgroundTransparency = if mine then 0.55 else 0.35, LayoutOrder = r.Pos, Parent = list }, { UI.Corner(4) })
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

------------------------------------------------------------------ minimapa
-- Planta real del mapa activo: copia simplificada de su geometría en un ViewportFrame visto desde
-- arriba (gris más claro cuanto más alto), girado con la cámara. Las piezas por encima del jugador
-- se ocultan para ver la planta en la que está (cubiertas del yate, segundas plantas).
local MM_H, MM_R = 500, 70 -- altura de la cámara y radio visible (studs)
local mm: any = { parts = {}, map = nil }

local function minimapBuild()
	local world = refs.mmWorld
	world:ClearAllChildren()
	mm.parts = {}
	local holder = workspace:FindFirstChild("ActiveMap")
	local map = holder and holder:FindFirstChildOfClass("Model")
	mm.map = map
	if not map then
		return
	end
	-- solo la geometría de juego (con su colisión, aunque la piel la oculte), no las mallas decorativas
	local list = {}
	local lo, hi = math.huge, -math.huge
	for _, folderName in { "Geometry", "Water" } do
		local folder = map:FindFirstChild(folderName)
		if not folder then
			continue
		end
		for _, d in folder:GetDescendants() do
			if d:IsA("BasePart") and (d.Transparency < 0.6 or d.CanCollide) then
				local foot = math.max(d.Size.X, d.Size.Z)
				if foot >= 1.5 and foot <= 500 then
					local top = d.Position.Y + d.Size.Y / 2
					local water = folderName == "Water"
					-- pared = pieza alta y estrecha: se dibuja clara; suelos oscuros, como un plano
					local wall = d.Size.Y >= 3 and math.min(d.Size.X, d.Size.Z) <= 4
					table.insert(list, { p = d, a = if wall then 1e9 else d.Size.X * d.Size.Z, top = top, water = water, wall = wall })
					if not water then
						lo = math.min(lo, top)
						hi = math.max(hi, top)
					end
				end
			end
		end
	end
	table.sort(list, function(x, y)
		return x.a > y.a
	end)
	local span = math.max(hi - lo, 1)
	for i = 1, math.min(#list, 2200) do
		local it = list[i]
		local ok, q = pcall(function()
			return it.p:Clone()
		end)
		if ok and q then
			q:ClearAllChildren()
			q.Anchored = true
			q.CastShadow = false
			pcall(function()
				if q:IsA("MeshPart") then
					(q :: any).TextureID = ""
				end
			end)
			q.Material = Enum.Material.SmoothPlastic
			q.Transparency = 0
			if it.water then
				q.Color = Color3.fromRGB(26, 36, 46)
			elseif it.wall then
				q.Color = Color3.fromRGB(225, 225, 225)
			else
				local t = math.clamp((it.top - lo) / span, 0, 1)
				local g = 0.16 + 0.3 * t
				q.Color = Color3.new(g, g, g)
			end
			q.Parent = world
			table.insert(mm.parts, { q = q, bottom = it.p.Position.Y - it.p.Size.Y / 2 })
		end
	end
end

local mmLayerT, mmLayerY = 0, math.huge
local function minimapDraw()
	local frame = refs.radar
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	for _, c in frame:GetChildren() do
		if c.Name == "Blip" then
			c:Destroy()
		end
	end
	local holder = workspace:FindFirstChild("ActiveMap")
	if (holder and holder:FindFirstChildOfClass("Model")) ~= mm.map then
		minimapBuild()
	end
	if not hrp then
		return
	end
	local pos = hrp.Position
	local look = workspace.CurrentCamera.CFrame.LookVector
	local fwd = Vector3.new(look.X, 0, look.Z)
	fwd = if fwd.Magnitude > 1e-3 then fwd.Unit else Vector3.new(0, 0, -1)
	refs.mmCam.CFrame = CFrame.lookAt(pos + Vector3.new(0, MM_H, 0), pos, fwd)
	-- planta actual: oculta lo que queda por encima de la cabeza (cada 0,5 s o si cambia de altura)
	local now = os.clock()
	if now - mmLayerT > 0.5 or math.abs(pos.Y - mmLayerY) > 4 then
		mmLayerT, mmLayerY = now, pos.Y
		for _, it in mm.parts do
			it.q.Transparency = if it.bottom > pos.Y + 7 then 1 else 0
		end
	end
	-- rivales delatados por sus disparos (puntos rojos)
	local abs = frame.AbsoluteSize
	local aspect = if abs.X > 0 then abs.Y / abs.X else 1
	local right = Vector3.new(-fwd.Z, 0, fwd.X)
	-- brújula: cada letra en el borde, en la dirección de su punto cardinal
	for _, c in refs.compass do
		local dir = Vector3.new(c.dx, 0, c.dz)
		local x, y = dir:Dot(right), -dir:Dot(fwd)
		local m = math.max(math.abs(x) / 0.44, math.abs(y) / 0.42, 1e-3)
		c.label.Position = UDim2.fromScale(0.5 + x / m * 0.5, 0.5 + y / m * 0.5)
	end
	for uid, b in radarBlips do
		if uid ~= player.UserId and now - b.t < GameConfig.ShotRevealTime + 0.6 then
			local rel = Vector3.new(b.x - pos.X, 0, b.z - pos.Z)
			local x, y = rel:Dot(right) / MM_R * aspect, -rel:Dot(fwd) / MM_R
			if math.abs(x) <= 1 and math.abs(y) <= 1 then
				local fade = math.clamp(1 - (now - b.t) / (GameConfig.ShotRevealTime + 0.6), 0, 1)
				UI.New("Frame", { Name = "Blip", ZIndex = 5, Size = UDim2.fromOffset(9, 9), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5 + x * 0.5, 0.5 + y * 0.5), BackgroundColor3 = cb().Enemy, BackgroundTransparency = 1 - fade, BorderSizePixel = 0, Parent = frame }, { UI.New("UICorner", { CornerRadius = UDim.new(1, 0) }) })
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
	local glass = Color3.fromRGB(28, 30, 32)
	local BLUE, RED = Color3.fromRGB(96, 170, 214), Color3.fromRGB(214, 52, 52)
	---------------------------------------------------------------- superior central: marcador
	-- barra translúcida: [tu nivel] reloj [nivel del líder], como el marcador de las referencias
	local top = UI.New("Frame", { Size = UDim2.fromOffset(520, 44), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 10), BackgroundColor3 = glass, BackgroundTransparency = 0.45, BorderSizePixel = 0, Parent = root }, { UI.Corner(3) })
	refs.top = top
	local myBox = UI.New("Frame", { Size = UDim2.fromOffset(46, 38), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(0.5, -62, 0.5, 0), BackgroundColor3 = BLUE, BorderSizePixel = 0, Parent = top }, { UI.Corner(3) })
	refs.myLvl = txt({ Text = "01", Font = UI.F.Medium, Size = 28, TextColor3 = Color3.new(1, 1, 1), TextXAlignment = Enum.TextXAlignment.Center, Box = UDim2.fromScale(1, 1), TextStrokeTransparency = 0.8, Parent = myBox })
	refs.timer = txt({ Text = "10:00", Font = UI.F.Medium, Size = 32, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Box = UDim2.fromOffset(110, 40), Parent = top })
	local leadBox = UI.New("Frame", { Size = UDim2.fromOffset(104, 38), AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0.5, 62, 0.5, 0), BackgroundColor3 = RED, BorderSizePixel = 0, Parent = top }, { UI.Corner(3) })
	refs.leadLvl = txt({ Text = "01", Font = UI.F.Medium, Size = 28, TextColor3 = Color3.new(1, 1, 1), TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(8, 0), Box = UDim2.new(1, -8, 1, 0), TextStrokeTransparency = 0.8, Parent = leadBox })
	refs.leadName = txt({ Text = "LÍDER", Font = UI.F.Bold, Size = 11, TextColor3 = Color3.fromRGB(255, 120, 120), TextXAlignment = Enum.TextXAlignment.Left, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0.5, 62, 1, 3), Box = UDim2.fromOffset(200, 14), TextTruncate = Enum.TextTruncate.AtEnd, TextWrapped = false, Parent = top })
	txt({ Text = "TÚ", Font = UI.F.Bold, Size = 11, TextColor3 = BLUE, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(0.5, -62, 1, 3), Box = UDim2.fromOffset(60, 14), Parent = top })
	refs.mapline = txt({ Text = "", Size = 11, TextColor3 = C.Dim, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 1, 18), Box = UDim2.fromOffset(300, 14), TextTruncate = Enum.TextTruncate.AtEnd, TextWrapped = false, Parent = top })
	---------------------------------------------------------------- superior izquierda: minimapa + tabla
	local side = UI.New("Frame", { Size = UDim2.fromOffset(250, 420), Position = UDim2.fromOffset(12, 70), BackgroundTransparency = 1, Parent = root })
	refs.side = side
	refs.radar = UI.New("Frame", { Size = UDim2.fromOffset(230, 212), BackgroundColor3 = Color3.fromRGB(22, 23, 25), BackgroundTransparency = 0.25, ClipsDescendants = true, Parent = side }, { UI.Corner(6) })
	local vp = UI.New("ViewportFrame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Ambient = Color3.fromRGB(200, 200, 200), LightColor = Color3.fromRGB(110, 110, 110), LightDirection = Vector3.new(-0.3, -1, -0.2), Parent = refs.radar })
	refs.mmCam = UI.New("Camera", { FieldOfView = math.deg(2 * math.atan(MM_R / MM_H)), Parent = vp })
	vp.CurrentCamera = refs.mmCam
	refs.mmWorld = UI.New("WorldModel", { Parent = vp })
	-- tú: flecha verde en el centro apuntando hacia donde miras
	txt({ Text = "▲", Font = UI.F.Bold, Size = 18, ZIndex = 6, TextColor3 = Color3.fromRGB(110, 230, 120), TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Box = UDim2.fromOffset(20, 20), TextStrokeTransparency = 0.3, Parent = refs.radar })
	refs.sweep = UI.New("Frame", { Size = UDim2.fromScale(1, 1), ZIndex = 4, BackgroundColor3 = UI.Accent, BackgroundTransparency = 1, BorderSizePixel = 0, Parent = refs.radar }, { UI.Corner(6) })
	-- brújula en el borde del minimapa (N/E/S/O giran con la cámara)
	refs.compass = {}
	for _, d in { { "N", 0, -1 }, { "E", 1, 0 }, { "S", 0, 1 }, { "O", -1, 0 } } do
		refs.compass[d[1]] = { dx = d[2], dz = d[3], label = txt({ Text = d[1], Font = UI.F.Bold, Size = 13, ZIndex = 6, TextColor3 = if d[1] == "N" then Color3.fromRGB(255, 120, 100) else Color3.fromRGB(210, 210, 210), TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0.5), Box = UDim2.fromOffset(16, 16), TextStrokeTransparency = 0.3, Parent = refs.radar }) }
	end
	-- información de navegación: zona actual del mapa + ayudas de teclado (PC)
	refs.zone = txt({ Text = "", Size = 12, Font = UI.F.Bold, TextColor3 = Color3.fromRGB(230, 230, 230), Position = UDim2.fromOffset(0, 216), Box = UDim2.new(0, 230, 0, 16), TextTruncate = Enum.TextTruncate.AtEnd, TextWrapped = false, Parent = side })
	refs.keys = txt({ Text = "", Size = 11, Font = UI.F.Medium, TextColor3 = C.Dim, Position = UDim2.fromOffset(0, 232), Box = UDim2.new(0, 230, 0, 14), Parent = side })
	refs.pos = txt({ Text = "", Size = 13, Font = UI.F.Bold, Position = UDim2.fromOffset(0, 250), Box = UDim2.new(1, 0, 0, 18), Parent = side })
	refs.board = UI.New("Frame", { Size = UDim2.new(0, 230, 0, 150), Position = UDim2.fromOffset(0, 270), BackgroundTransparency = 1, Parent = side }, { UI.List(nil, 3) })
	---------------------------------------------------------------- lateral izquierdo: bajas
	refs.feed = UI.New("Frame", { Size = UDim2.fromOffset(360, 96), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 142), BackgroundTransparency = 1, ClipsDescendants = false, Parent = root }, { UI.New("UIListLayout", { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Right }) })
	refs.score = txt({ Text = "", Font = UI.F.Medium, Size = 64, TextTransparency = 1, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0.18, 0, 1, -18), Box = UDim2.fromOffset(240, 70), Parent = root })
	---------------------------------------------------------------- centro
	buildCrosshair()
	refs.subtitle = txt({ Text = "", Font = UI.F.Bold, Size = 18, TextColor3 = C.Gold, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 84), Box = UDim2.fromOffset(700, 24), Parent = root })
	refs.alert = txt({ Text = "", Font = UI.F.Title, Size = 22, TextColor3 = C.Bad, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.62), Box = UDim2.fromOffset(700, 30), Parent = root })
	refs.status = txt({ Text = "", Font = UI.F.Bold, Size = 16, TextColor3 = C.Info, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.67), Box = UDim2.fromOffset(500, 22), Parent = root })
	refs.chargeBack, refs.setCharge = UI.Bar(root, UDim2.fromOffset(120, 5), UDim2.new(0.5, -60, 0.5, 30))
	refs.chargeBack.Visible = false
	---------------------------------------------------------------- inferior: nivel y progreso (franja fina)
	local bottom = UI.New("Frame", { Size = UDim2.fromOffset(460, 50), AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -8), BackgroundColor3 = glass, BackgroundTransparency = 0.5, BorderSizePixel = 0, Parent = root }, { UI.Corner(3) })
	refs.bottom = bottom
	refs.level = txt({ Text = "NIVEL 01 / 25", Font = UI.F.Bold, Size = 16, Position = UDim2.fromOffset(10, 4), Box = UDim2.fromOffset(150, 20), Parent = bottom })
	refs.weapon = txt({ Text = "", Font = UI.F.Bold, Size = 16, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 4), Box = UDim2.fromOffset(290, 20), Parent = bottom })
	local pipRow = UI.New("Frame", { Size = UDim2.new(1, -20, 0, 6), Position = UDim2.fromOffset(10, 27), BackgroundTransparency = 1, Parent = bottom }, { UI.New("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 2), VerticalAlignment = Enum.VerticalAlignment.Center }) })
	refs.pipRow = pipRow
	refs.pips = {}
	for i = 1, WeaponConfig.Count() do
		refs.pips[i] = UI.New("Frame", { Size = UDim2.new(1 / WeaponConfig.Count(), -2, 1, 0), BackgroundColor3 = C.Panel2, BorderSizePixel = 0, LayoutOrder = i, Parent = pipRow }, { UI.Corner(2) })
	end
	refs.next = txt({ Text = "", Size = 12, Font = UI.F.Bold, TextColor3 = C.Text, Position = UDim2.fromOffset(10, 35), Box = UDim2.new(0.5, -10, 0, 13), Parent = bottom })
	refs.category = txt({ Text = "", Size = 11, TextColor3 = C.Dim, TextXAlignment = Enum.TextXAlignment.Right, Position = UDim2.new(0.5, 0, 0, 35), Box = UDim2.new(0.5, -10, 0, 13), TextTruncate = Enum.TextTruncate.AtEnd, TextWrapped = false, Parent = bottom })
	refs.finalGlow = UI.New("UIStroke", { Color = C.Gold, Thickness = 2, Parent = bottom })
	-- estado del personaje: salud (verde → rojo) justo encima de la franja de nivel
	refs.hpBack = UI.New("Frame", { Size = UDim2.new(1, 0, 0, 6), AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 0, -4), BackgroundColor3 = Color3.fromRGB(20, 20, 20), BackgroundTransparency = 0.4, BorderSizePixel = 0, Parent = bottom }, { UI.Corner(3) })
	refs.hp = UI.New("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(110, 220, 120), BorderSizePixel = 0, Parent = refs.hpBack }, { UI.Corner(3) })
	refs.hpTxt = txt({ Text = "100", Font = UI.F.Bold, Size = 12, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, 0, 0, -11), Box = UDim2.fromOffset(120, 14), Parent = bottom })
	txt({ Text = "♥ SALUD", Font = UI.F.Bold, Size = 11, TextColor3 = C.Dim, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 0, -11), Box = UDim2.fromOffset(120, 14), Parent = bottom })
	refs.finalGlow.Enabled = false
	---------------------------------------------------------------- superior derecha: munición y equipo
	local ammo = UI.New("Frame", { Size = UDim2.fromOffset(440, 124), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 10), BackgroundColor3 = glass, BackgroundTransparency = 0.45, BorderSizePixel = 0, Parent = root }, { UI.Corner(4) })
	refs.ammoPanel = ammo
	refs.ammo = txt({ Text = "12", Font = UI.F.Medium, Size = 64, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(10, 2), Box = UDim2.fromOffset(150, 70), Parent = ammo })
	refs.mag = txt({ Text = "12", Font = UI.F.Medium, Size = 38, TextColor3 = Color3.fromRGB(205, 205, 205), TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(10, 70), Box = UDim2.fromOffset(150, 40), Parent = ammo })
	refs.iconHolder = UI.New("Frame", { Size = UDim2.fromOffset(170, 74), Position = UDim2.fromOffset(170, 8), BackgroundTransparency = 1, Parent = ammo })
	refs.ammoLvl = txt({ Text = "", Font = UI.F.Medium, Size = 30, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 6), Box = UDim2.fromOffset(90, 34), Parent = ammo })
	txt({ Text = "NIVEL", Font = UI.F.Bold, Size = 11, TextColor3 = C.Dim, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 40), Box = UDim2.fromOffset(90, 14), Parent = ammo })
	refs.reloadTxt = txt({ Text = "", Font = UI.F.Bold, Size = 13, TextColor3 = C.Accent, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(170, 88), Box = UDim2.new(1, -182, 0, 18), Parent = ammo })
	refs.reloadBack, refs.setReload = UI.Bar(ammo, UDim2.new(1, -20, 0, 3), UDim2.new(0, 10, 1, -8))
	---------------------------------------------------------------- reaparición
	refs.respawn = txt({ Text = "", Font = UI.F.Title, Size = 30, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.42), Box = UDim2.fromOffset(700, 40), Parent = root })
	refs.respawnSub = txt({ Text = "", Font = UI.F.Medium, Size = 16, TextColor3 = C.Dim, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.47), Box = UDim2.fromOffset(700, 22), Parent = root })
end

local function applySettings()
	if not sg then
		return
	end
	local s = State.Settings
	local right = s.BoardSide == "Derecha"
	-- debajo de los botones de Roblox (arriba a la izquierda): se calcula con la escala real del HUD
	local scale = (sg:FindFirstChildOfClass("UIScale") :: UIScale).Scale
	local inset = game:GetService("GuiService").TopbarInset
	local topY = (math.max(inset.Max.Y, 58) + 8) / math.max(scale, 0.1) -- 58 px: alto de la barra de Roblox si aún no se ha medido
	refs.side.Position = if right then UDim2.new(1, -262, 0, 146) else UDim2.fromOffset(12, topY)
	-- las bajas van siempre bajo la tarjeta de munición (zona secundaria, lejos de la mira)
	refs.feed.Position = UDim2.new(1, -12, 0, 142)
	local op = s.HudOpacity
	for _, f in { refs.top, refs.bottom, refs.ammoPanel } do
		f.BackgroundTransparency = 1 - 0.55 * op
	end
	refs.radar.BackgroundTransparency = 1 - 0.8 * op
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
		refs.mag.Text = tostring(mag)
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
			damageNumber(e.dmg, e.head, e.kill)
			haptic(if e.kill then 0.6 else 0.25, if e.kill then 0.15 else 0.05)
		elseif k == "Hurt" then
			damageIndicator(e.from)
		elseif k == "Kill" then
			Audio.Play("Kill")
			Audio.DuckPulse(0.7) -- el resto de la mezcla cede un instante al sonido de eliminación
			centerMsg(e.text, if e.melee then cb().Warn else C.Text, 22, 1.8)
			scorePopup(e.score or 0)
			if e.revenge then
				centerMsg("¡VENGANZA!", C.Gold, 26, 1.8)
			end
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
			refs.respawnSub.Text = if e.by and e.weapon
				then string.format(
					"%s%s%s%s%s",
					e.weapon,
					if e.dist then " · " .. e.dist .. " m" else "",
					if e.head then " · a la cabeza" else "",
					if e.hp then " · le quedaron " .. e.hp .. " de vida" else "",
					if e.mark then " · MARCADO para venganza" else " · reapareces en breve"
				)
				elseif e.by then "Cámara del rival · reapareces en breve"
				else "Reapareces en breve"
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
	local acc, mmAcc = 0, 0
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
		task.defer(applySettings)
	end)
	-- la barra superior de Roblox puede cargar después del HUD: recolocar el panel lateral cuando cambie
	game:GetService("GuiService"):GetPropertyChangedSignal("TopbarInset"):Connect(function()
		task.defer(applySettings)
	end)
	task.delay(2, applySettings)
	RunService.RenderStepped:Connect(function(dt)
		if not sg.Enabled then
			return
		end
		acc += dt
		mmAcc += dt
		if mmAcc >= 1 / 30 then
			mmAcc = 0
			minimapDraw()
		end
		-- mira: abre con la dispersión y se oculta al apuntar con armas de precisión
		local spread = Weapon.Spread
		if crossMode() ~= lastCrossMode then
			styleCrosshair()
		end
		-- abre con la dispersión pero con tope: nunca un círculo gigante sobre el enemigo
		spread = math.min(spread, 5.5)
		local gap = 6 + spread * 5
		for i, l in refs.crossParts do
			local a = math.rad((i - 1) * 90)
			l.Position = UDim2.new(0.5 + math.sin(a) * 0, math.sin(a) * gap, 0.5, -math.cos(a) * gap)
		end
		refs.ring.Size = UDim2.fromOffset(20 + spread * 8, 20 + spread * 8)
		refs.cross.Visible = respawnAt == 0
		if acc < 0.2 then
			return
		end
		acc = 0
		local m = State.Match
		local left = (m.matchEndsAt or 0) - State.Now()
		if m.phase == "Playing" then
			refs.timer.Text = Rules.FormatTime(left)
			refs.timer.TextColor3 = if left <= 60 then C.Bad else C.Text
		elseif m.phase == "Intro" then
			refs.timer.Text = Rules.FormatTime(GameConfig.MatchDuration)
		end
		local info = MapConfig.ById[m.mapId or ""]
		refs.mapline.Text = (if info then info.Name else "") .. " · " .. GameConfig.ModeName .. " · " .. (UIConfig.Phases[m.phase] or "") .. (if m.nearWin then " · ¡FINAL!" else "")
		if respawnAt > 0 then
			refs.respawnSub.Text = string.format("Reapareces en %d", math.max(0, math.ceil(respawnAt - os.clock())))
		end
		refs.status.Text = if os.clock() < protectUntil then "◈ PROTEGIDO" else ""
		-- navegación: zona del mapa en la que estás
		local zoneName = if info then info.Name else ""
		local myRoot = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if info and (info :: any).Zones and myRoot then
			local p = myRoot.Position
			for _, z in (info :: any).Zones do
				if p.X >= z[2] and p.X <= z[4] and p.Z >= z[3] and p.Z <= z[5] then
					zoneName = z[1]
					break
				end
			end
		end
		refs.zone.Text = "◆ " .. zoneName
		refs.keys.Text = if Cam.InputType == "Touch" then "" elseif Cam.InputType == "Gamepad" then "START · MENÚ    SELECT · TABLA" else "[P] MENÚ    [TAB] TABLA    [ESC] RATÓN"
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if hum then
			local f = math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1)
			UI.Tween(refs.hp, 0.15, { Size = UDim2.fromScale(f, 1) })
			refs.hp.BackgroundColor3 = Color3.fromRGB(230, 70, 60):Lerp(Color3.fromRGB(110, 220, 120), f)
			refs.hpTxt.Text = tostring(math.ceil(hum.Health))
		end
		if hum and hum.Health > 0 and hum.Health < hum.MaxHealth * 0.35 then
			refs.vignette.BackgroundTransparency = math.min(refs.vignette.BackgroundTransparency, 0.55 + 0.4 * (hum.Health / hum.MaxHealth))
		end
	end)
end

return HUD
