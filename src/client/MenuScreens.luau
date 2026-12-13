-- MenuScreens: presentación + carga real, menú principal cinematográfico y sus paneles:
-- PERSONALIZACIÓN, PERFIL, DESAFÍOS, CLASIFICACIÓN, TIENDA, AJUSTES, NOTICIAS y CRÉDITOS.

local Players = game:GetService("Players")
local ContentProvider = game:GetService("ContentProvider")
local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Root = ReplicatedStorage:WaitForChild("GunGame")
local Shared = Root:WaitForChild("Shared")
local GameConfig = require(Shared.GameConfig)
local UIConfig = require(Shared.UIConfig)
local Changelog = require(Shared.Changelog)
local Cosmetics = require(Shared.CosmeticsConfig)
local MapConfig = require(Shared.MapConfig)
local Remotes = require(Shared.Remotes)
local Rules = require(Shared.Rules)
local State = require(script.Parent.State)
local UI = require(script.Parent.UIKit)
local Audio = require(script.Parent.AudioController)
local Settings = require(script.Parent.SettingsScreen)
local EarthBg = require(script.Parent.EarthBackground)

local Menu = {}
Menu.OnPlay = nil :: (() -> ())?
local C = UI.C
local player = Players.LocalPlayer
local sg: ScreenGui
local mainFrame: Frame
local panel: Frame
local panelTitle: TextLabel
local panelBody: Frame
local profileCard: Frame
local refs: any = {}
local currentPanel: string? = nil

local function title(parent: Instance, text: string, size: number?, pos: UDim2?): TextLabel
	return UI.Text({ Text = text, Font = UI.F.Title, Size = size or 22, Position = pos or UDim2.new(), Box = UDim2.new(1, 0, 0, (size or 22) + 8), Parent = parent })
end

local function fmtDate(t: number): string
	return os.date("%d/%m/%Y", t) :: string
end

local function fmtDuration(s: number): string
	local h = s // 3600
	local m = (s % 3600) // 60
	return string.format("%dh %02dm", h, m)
end

------------------------------------------------------------------ Presentación y carga
function Menu.Splash(onDone: () -> ())
	local sp = UI.Screen("SplashScreen", 100)
	local bg = UI.New("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.25, Parent = sp }, {
		UI.New("UIGradient", { Color = ColorSequence.new(Color3.fromRGB(25, 22, 18), Color3.fromRGB(0, 0, 0)), Rotation = 90 }),
	})
	local logo = UI.Text({ Text = GameConfig.GameName, Font = UI.F.Title, Size = 86, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.42), Box = UDim2.fromOffset(900, 100), TextTransparency = 1, Parent = bg })
	local tag = UI.Text({ Text = GameConfig.ModeName .. " · TEMPORADA 1", Font = UI.F.Bold, Size = 18, TextColor3 = UI.Accent, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.52), Box = UDim2.fromOffset(900, 24), TextTransparency = 1, Parent = bg })
	local line = UI.New("Frame", { Size = UDim2.fromOffset(0, 3), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.485), BackgroundColor3 = UI.Accent, BorderSizePixel = 0, Parent = bg })
	local status = UI.Text({ Text = "Preparando...", Size = 14, TextColor3 = C.Dim, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -60), Box = UDim2.fromOffset(600, 20), Parent = bg })
	local back, setBar = UI.Bar(bg, UDim2.fromOffset(420, 6), UDim2.new(0.5, -210, 1, -46))
	local _ = back
	local scale = UI.New("UIScale", { Scale = 1.15, Parent = logo })
	UI.Tween(logo, 1.2, { TextTransparency = 0 })
	UI.Tween(scale, 2.5, { Scale = 1 }, Enum.EasingStyle.Sine)
	UI.Tween(line, 1.2, { Size = UDim2.fromOffset(520, 3) })
	task.delay(0.6, function()
		UI.Tween(tag, 0.8, { TextTransparency = 0 })
	end)
	Audio.Play("Intro")
	task.spawn(function()
		-- 1) recursos esenciales (progreso real: elementos precargados / total)
		status.Text = "Cargando recursos..."
		local items: { Instance } = {}
		for _, s in Audio.PreloadList() do
			table.insert(items, s)
		end
		for _, w in Root:WaitForChild("Assets"):WaitForChild("Weapons"):GetChildren() do
			table.insert(items, w)
		end
		local done, total = 0, math.max(1, #items)
		local t0 = os.clock()
		local finished = false
		task.spawn(function()
			pcall(function()
				ContentProvider:PreloadAsync(items, function()
					done += 1
					setBar(0.7 * done / total)
				end)
			end)
			finished = true
		end)
		while not finished and os.clock() - t0 < 12 do
			task.wait(0.1)
		end
		if not finished then
			status.Text = "Algunos recursos tardan: continúan en segundo plano"
		end
		setBar(0.75)
		-- 2) datos del jugador
		status.Text = "Cargando tu perfil..."
		local t1 = os.clock()
		while (State.Profile == nil or (not State.Profile.Loaded and not State.Profile.Error)) and os.clock() - t1 < 20 do
			task.wait(0.2)
		end
		local p = State.Profile
		if not p or not p.Loaded then
			status.Text = if p and p.Error then (p.Error .. ". Tu progreso no se guardará en esta sesión.") else "El perfil tarda demasiado en responder."
			status.TextColor3 = C.Bad
			local choice: string? = nil
			UI.Button({ Text = "REINTENTAR", Size = UDim2.fromOffset(200, 42), AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(0.5, -8, 1, -84), Parent = bg, OnClick = function()
				choice = "retry"
			end })
			UI.Button({ Text = "CONTINUAR", Style = "ghost", Size = UDim2.fromOffset(200, 42), AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0.5, 8, 1, -84), Parent = bg, OnClick = function()
				choice = "go"
			end })
			while not choice do
				task.wait(0.1)
			end
			if choice == "retry" then
				status.Text = "Reintentando..."
				status.TextColor3 = C.Dim
				State.Request("RetryLoad")
				local t2 = os.clock()
				while not (State.Profile and State.Profile.Loaded) and os.clock() - t2 < 15 do
					task.wait(0.2)
				end
			end
		end
		setBar(1)
		status.Text = "¡Listo!"
		task.wait(0.4)
		UI.Tween(bg, 0.6, { BackgroundTransparency = 1 })
		for _, d in bg:GetDescendants() do
			if d:IsA("TextLabel") then
				UI.Tween(d, 0.5, { TextTransparency = 1 })
			elseif d:IsA("Frame") then
				UI.Tween(d, 0.5, { BackgroundTransparency = 1 })
			end
		end
		task.wait(0.65)
		sp:Destroy()
		onDone()
	end)
end

------------------------------------------------------------------ Paneles
local function openPanel(name: string, build: (Frame) -> ())
	currentPanel = name
	panel.Visible = true
	panelTitle.Text = name
	UI.Clear(panelBody)
	panel.Position = UDim2.new(1, 40, 0.5, 0)
	UI.Tween(panel, 0.35, { Position = UDim2.new(1, -24, 0.5, 0) })
	build(panelBody)
end

local function closePanel()
	currentPanel = nil
	UI.Tween(panel, 0.25, { Position = UDim2.new(1, 600, 0.5, 0) })
	task.delay(0.26, function()
		if not currentPanel then
			panel.Visible = false
		end
	end)
end
Menu.ClosePanel = closePanel

local function tabs(parent: Instance, names: { string }, onPick: (string) -> ()): Frame
	-- fila desplazable: con muchas pestañas (p. ej. personalización) no se corta ninguna
	local row = UI.New("ScrollingFrame", {
		Size = UDim2.new(1, 0, 0, 40),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.X,
		ScrollingDirection = Enum.ScrollingDirection.X,
		ScrollBarThickness = 3,
		ElasticBehavior = Enum.ElasticBehavior.Never,
		Parent = parent,
	}, { UI.List(Enum.FillDirection.Horizontal, 6) })
	local btns = {}
	for i, n in names do
		btns[n] = UI.Button({ Text = n, Style = if i == 1 then "primary" else "secondary", Size = UDim2.fromOffset(math.max(90, #n * 9 + 24), 32), TextSize = 13, LayoutOrder = i, Parent = row, OnClick = function()
			for nn, b in btns do
				b.BackgroundColor3 = if nn == n then UI.Accent else C.Panel2;
				(b :: any).Label.TextColor3 = if nn == n then C.Bg else C.Text
			end
			onPick(n)
		end })
	end
	return row
end

local function statTile(parent: Instance, label: string, value: string, order: number)
	local f = UI.New("Frame", { Size = UDim2.fromOffset(150, 62), BackgroundColor3 = C.Panel2, LayoutOrder = order, Parent = parent }, { UI.Corner(6), UI.Pad(8) })
	UI.Text({ Text = label, Size = 11, TextColor3 = C.Dim, Parent = f })
	UI.Text({ Text = value, Font = UI.F.Title, Size = 22, Position = UDim2.fromOffset(0, 18), Parent = f })
end

local function buildProfile(body: Frame)
	local p = State.Profile
	if not p then
		UI.Text({ Text = "Cargando perfil...", Parent = body })
		return
	end
	local scroll = UI.Scroll({ Size = UDim2.fromScale(1, 1), Parent = body }, nil)
	UI.List(nil, 10).Parent = scroll
	-- cabecera
	local head = UI.New("Frame", { Size = UDim2.new(1, -8, 0, 96), BackgroundTransparency = 1, LayoutOrder = 1, Parent = scroll })
	local card = Cosmetics.ById[p.Equipped.Card] or Cosmetics.Items[1]
	UI.CosmeticArt(card, head, UDim2.fromOffset(240, 90))
	local emb = Cosmetics.ById[p.Equipped.Emblem]
	if emb then
		local e = UI.CosmeticArt(emb, head, UDim2.fromOffset(56, 56))
		e.Position = UDim2.fromOffset(250, 0)
	end
	UI.Text({ Text = player.DisplayName, Font = UI.F.Title, Size = 22, Position = UDim2.fromOffset(316, 0), Box = UDim2.new(1, -316, 0, 28), Parent = head })
	local tit = Cosmetics.ById[p.Equipped.Title]
	UI.Text({ Text = if tit then tit.Name else "", Font = UI.F.Bold, Size = 13, TextColor3 = if tit then tit.A else C.Dim, Position = UDim2.fromOffset(316, 28), Box = UDim2.new(1, -316, 0, 18), Parent = head })
	UI.Text({ Text = string.format("%sNIVEL DE CUENTA %d · %d/%d XP · RACHA %d DÍAS", if (p.Prestige or 0) > 0 then "PRESTIGIO " .. p.Prestige .. " · " else "", p.Level, p.LevelXP, p.LevelNeed, p.LoginStreak or 0), Size = 13, Position = UDim2.fromOffset(316, 48), Box = UDim2.new(1, -316, 0, 18), Parent = head })
	local _, setXP = UI.Bar(head, UDim2.new(1, -316, 0, 6), UDim2.fromOffset(316, 70))
	setXP(p.LevelXP / math.max(1, p.LevelNeed))
	UI.Text({ Text = "Perfil creado el " .. fmtDate(p.Created) .. (if p.Loaded then "" else " · DATOS NO GUARDADOS"), Size = 11, TextColor3 = if p.Loaded then C.Dim else C.Bad, Position = UDim2.fromOffset(316, 80), Box = UDim2.new(1, -316, 0, 14), Parent = head })
	if p.CanPrestige then
		local armed = false
		local pb: TextButton
		pb = UI.Button({ Text = "SUBIR DE PRESTIGIO", Size = UDim2.fromOffset(260, 40), LayoutOrder = 1, Parent = scroll, OnClick = function()
			if not armed then
				armed = true
				local l = pb:FindFirstChildWhichIsA("TextLabel", true)
				if l then
					l.Text = "¿SEGURO? NIVEL A 1 (PULSA OTRA VEZ)"
				end
				return
			end
			State.Request("Prestige")
		end })
	end
	-- estadísticas
	title(scroll, "ESTADÍSTICAS", 16).LayoutOrder = 2
	local grid = UI.New("Frame", { Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = 3, Parent = scroll }, { UI.New("UIGridLayout", { CellSize = UDim2.fromOffset(150, 62), CellPadding = UDim2.fromOffset(8, 8), SortOrder = Enum.SortOrder.LayoutOrder }) })
	local s = p.Stats
	local kd = if s.Deaths > 0 then s.Kills / s.Deaths else s.Kills
	local wr = if s.Matches > 0 then s.Wins / s.Matches * 100 else 0
	local mapsN = 0
	for _ in s.Maps do
		mapsN += 1
	end
	local list = {
		{ "PARTIDAS", s.Matches }, { "VICTORIAS", s.Wins }, { "% VICTORIAS", string.format("%.0f%%", wr) }, { "BAJAS", s.Kills },
		{ "VECES ELIMINADO", s.Deaths }, { "B/M", string.format("%.2f", kd) }, { "MEJOR POSICIÓN", if s.BestPlace > 0 then s.BestPlace .. "º" else "—" }, { "MEJOR RACHA DE VICTORIAS", s.BestWinStreak },
		{ "HUMILLACIONES", s.MeleeKills }, { "IMPACTOS A LA CABEZA", s.Headshots }, { "TIEMPO DE JUEGO", fmtDuration(s.PlayTime) }, { "MAPAS DISPUTADOS", mapsN .. "/" .. #MapConfig.List },
	}
	for i, it in list do
		statTile(grid, it[1], tostring(it[2]), i)
	end
	-- gráfico: bajas en las últimas partidas
	title(scroll, "ÚLTIMAS PARTIDAS (BAJAS)", 16).LayoutOrder = 4
	local chart = UI.New("Frame", { Size = UDim2.new(1, -8, 0, 120), BackgroundColor3 = C.Panel2, LayoutOrder = 5, Parent = scroll }, { UI.Corner(6), UI.Pad(10) })
	local hist = p.History or {}
	if #hist == 0 then
		UI.Text({ Text = "Juega una partida para ver tu evolución.", TextColor3 = C.Dim, Parent = chart })
	else
		local maxK = 1
		for _, h in hist do
			maxK = math.max(maxK, h.kills)
		end
		local n = #hist
		for i = n, 1, -1 do
			local h = hist[i]
			local x = (n - i) / n
			local bar = UI.New("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(x, 2, 1, -14), Size = UDim2.new(1 / n, -4, (h.kills / maxK) * 0.8, 0), BackgroundColor3 = if h.win then C.Gold else UI.Accent, BorderSizePixel = 0, Parent = chart }, { UI.Corner(3) })
			UI.Text({ Text = tostring(h.kills), Size = 10, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 0, -2), Box = UDim2.new(1, 0, 0, 12), Parent = bar })
			UI.Text({ Text = h.place .. "º", Size = 10, TextColor3 = C.Dim, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.new(x, 0, 1, -12), Box = UDim2.new(1 / n, 0, 0, 12), Parent = chart })
		end
	end
	-- registros recientes
	title(scroll, "HISTORIAL", 16).LayoutOrder = 6
	for i, h in hist do
		local info = MapConfig.ById[h.map or ""]
		UI.Text({ Text = string.format("%s  ·  %s  ·  %dº de %d  ·  %d bajas / %d  ·  nivel %d%s", os.date("%d/%m %H:%M", h.t), if info then info.Name else "?", h.place, h.players or 0, h.kills, h.deaths, h.level, if h.win then "  ·  <b>VICTORIA</b>" else ""), Size = 13, LayoutOrder = 6 + i, Parent = scroll })
	end
	-- medallas
	title(scroll, "MEDALLAS", 16).LayoutOrder = 30
	local names = { FirstBlood = "Primera baja", DoubleKill = "Doble baja", MultiKill = "Baja múltiple", Humiliation = "Humillación", Victory = "Victoria", Flawless = "Sin un rasguño", Streak5 = "Racha de 5", Streak10 = "Racha de 10", Streak15 = "Racha de 15", Revenge = "Venganza", LeaderKill = "Líder eliminado", Nemesis = "Némesis vengado" }
	local any = false
	for id, n in p.Medals or {} do
		any = true
		UI.Text({ Text = string.format("★ %s  ×%d", names[id] or id, n), Size = 13, LayoutOrder = 31, Parent = scroll })
	end
	if not any then
		UI.Text({ Text = "Aún no tienes medallas.", TextColor3 = C.Dim, LayoutOrder = 31, Parent = scroll })
	end
end

local function buildChallenges(body: Frame)
	local p = State.Profile
	local ch = p and p.Challenges
	if not ch or not ch.Daily then
		UI.Text({ Text = "Cargando desafíos...", Parent = body })
		return
	end
	local scroll = UI.Scroll({ Size = UDim2.fromScale(1, 1), Parent = body })
	UI.List(nil, 8).Parent = scroll
	local order = 0
	local function section(name: string, list: { any }, reset: number?)
		order += 1
		local resetTxt = if reset then "  ·  se renueva en " .. Rules.FormatTime(math.max(0, reset - os.time()) // 60) .. " h" else ""
		title(scroll, name .. resetTxt, 16).LayoutOrder = order
		for _, c in list do
			order += 1
			local f = UI.New("Frame", { Size = UDim2.new(1, -8, 0, 58), BackgroundColor3 = C.Panel2, LayoutOrder = order, Parent = scroll }, { UI.Corner(6), UI.Pad(8) })
			UI.Text({ Text = (if c.done then "✔ " else "") .. c.desc, Font = UI.F.Bold, Size = 14, TextColor3 = if c.done then C.Good else C.Text, Box = UDim2.new(0.7, 0, 0, 18), Parent = f })
			UI.Text({ Text = string.format("+%d XP · +%d créditos", c.xp, c.credits), Size = 12, TextColor3 = UI.Accent, TextXAlignment = Enum.TextXAlignment.Right, Position = UDim2.fromScale(0.7, 0), Box = UDim2.new(0.3, 0, 0, 18), Parent = f })
			UI.Text({ Text = string.format("%s · %d / %d", if c.done then "COMPLETADO" else "EN CURSO", math.min(c.progress, c.goal), c.goal), Size = 11, TextColor3 = C.Dim, Position = UDim2.fromOffset(0, 20), Box = UDim2.new(1, 0, 0, 14), Parent = f })
			local _, set = UI.Bar(f, UDim2.new(1, 0, 0, 6), UDim2.new(0, 0, 1, -6), if c.done then C.Good else nil)
			set(c.progress / c.goal)
		end
	end
	section("DIARIOS", ch.Daily, ch.DailyReset)
	section("SEMANALES", ch.Weekly, ch.WeeklyReset)
	section("PERMANENTES", ch.Permanent, nil)
end

local function unlockText(it: any): string
	local u = it.Unlock
	if u.Kind == "Default" then
		return "Disponible"
	elseif u.Kind == "Level" then
		return "Nivel de cuenta " .. u.Value
	elseif u.Kind == "Wins" then
		return u.Value .. " victorias"
	elseif u.Kind == "Challenge" then
		local c = require(Shared.ChallengeConfig).All[u.Value]
		return "Desafío: " .. (if c then c.Desc else u.Value)
	elseif u.Kind == "Store" then
		return u.Value .. " créditos en la tienda"
	elseif u.Kind == "Pass" then
		return "Pase de temporada · nivel " .. u.Value
	end
	return ""
end

local function itemCard(parent: Instance, it: any, order: number, mode: "equip" | "buy")
	local p = State.Profile
	local owned = p and p.Owned[it.Id]
	local equipped = p and p.Equipped[it.Type] == it.Id
	local f = UI.New("Frame", { Size = UDim2.fromOffset(170, 196), BackgroundColor3 = C.Panel2, LayoutOrder = order, Parent = parent }, { UI.Corner(6), UI.Pad(8), UI.Stroke(Cosmetics.RarityColor[it.Rarity], if equipped then 2 else 1, if equipped then 0 else 0.5) })
	UI.CosmeticArt(it, f, UDim2.new(1, 0, 0, 70))
	UI.Text({ Text = it.Name, Font = UI.F.Bold, Size = 14, Position = UDim2.fromOffset(0, 74), Box = UDim2.new(1, 0, 0, 18), Parent = f })
	UI.Text({ Text = it.Rarity, Size = 11, TextColor3 = Cosmetics.RarityColor[it.Rarity], Position = UDim2.fromOffset(0, 92), Box = UDim2.new(1, 0, 0, 14), Parent = f })
	UI.Text({ Text = it.Desc, Size = 11, TextColor3 = C.Dim, Position = UDim2.fromOffset(0, 106), Box = UDim2.new(1, 0, 0, 28), Parent = f })
	UI.Text({ Text = if owned then "EN PROPIEDAD" else ("🔒 " .. unlockText(it)), Size = 10, TextColor3 = if owned then C.Good else C.Dim, Position = UDim2.fromOffset(0, 134), Box = UDim2.new(1, 0, 0, 14), Parent = f })
	local btnText, disabled, action = "", false, nil :: (() -> ())?
	if mode == "equip" then
		if equipped then
			btnText, disabled = "EQUIPADO", true
		elseif owned then
			btnText, action = "EQUIPAR", function()
				State.Request("Equip", it.Id)
			end
		else
			btnText, disabled = "BLOQUEADO", true
		end
	else
		local price = it.Unlock.Value
		if owned then
			btnText, disabled = "COMPRADO", true
		elseif p and p.Credits < price then
			btnText, disabled = price .. " ◈ (faltan)", true
		else
			btnText, action = "COMPRAR · " .. price .. " ◈", function()
				State.Request("Buy", it.Id)
			end
		end
	end
	local b = UI.Button({ Text = btnText, Size = UDim2.new(1, 0, 0, 30), Position = UDim2.new(0, 0, 1, -30), TextSize = 12, Style = if disabled then "secondary" else "primary", Parent = f, OnClick = action })
	if disabled then
		b:SetAttribute("Disabled", true)
	end
end

local function grid(parent: Instance): Frame
	local scroll = UI.Scroll({ Size = UDim2.new(1, 0, 1, -44), Position = UDim2.fromOffset(0, 44), Parent = parent })
	UI.New("UIGridLayout", { CellSize = UDim2.fromOffset(170, 196), CellPadding = UDim2.fromOffset(8, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = scroll })
	return scroll
end

local function buildCustomize(body: Frame)
	local types = {}
	for _, t in Cosmetics.Types do
		table.insert(types, Cosmetics.TypeNames[t])
	end
	local g = grid(body)
	local function show(tn: string)
		UI.Clear(g)
		for t, name in Cosmetics.TypeNames do
			if name == tn then
				for i, it in Cosmetics.Items do
					if it.Type == t then
						itemCard(g, it, i, "equip")
					end
				end
			end
		end
	end
	refs.customizeShow = show
	refs.customizeTab = types[1]
	tabs(body, types, function(n)
		refs.customizeTab = n
		show(n)
	end)
	show(types[1])
end

local function buildStore(body: Frame)
	local p = State.Profile
	UI.Text({ Text = string.format("Tus créditos: <b>%d ◈</b>  ·  Solo cosméticos: ninguna compra da ventajas en combate.", if p then p.Credits else 0), Size = 14, Box = UDim2.new(1, 0, 0, 20), Parent = body })
	local packRow = UI.New("Frame", { Size = UDim2.new(1, 0, 0, 34), Position = UDim2.fromOffset(0, 22), BackgroundTransparency = 1, Parent = body }, { UI.List(Enum.FillDirection.Horizontal, 6) })
	for i, pack in Cosmetics.CreditPacks do
		local b = UI.Button({ Text = pack.Label .. (if pack.ProductId == 0 then " · próximamente" else ""), Style = "secondary", Size = UDim2.fromOffset(200, 30), TextSize = 12, LayoutOrder = i, Parent = packRow, OnClick = function()
			if pack.ProductId ~= 0 then
				MarketplaceService:PromptProductPurchase(player, pack.ProductId)
			end
		end })
		if pack.ProductId == 0 then
			b:SetAttribute("Disabled", true)
		end
	end
	local scroll = UI.Scroll({ Size = UDim2.new(1, 0, 1, -64), Position = UDim2.fromOffset(0, 64), Parent = body })
	UI.New("UIGridLayout", { CellSize = UDim2.fromOffset(170, 196), CellPadding = UDim2.fromOffset(8, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = scroll })
	for i, it in Cosmetics.Items do
		if it.Unlock.Kind == "Store" then
			itemCard(scroll, it, i, "buy")
		end
	end
end

local function buildPass(body: Frame)
	local PassCfg = require(Shared.SeasonPassConfig)
	local p = State.Profile
	local v = p and p.Pass
	if not v then
		UI.Text({ Text = "Cargando pase...", Parent = body })
		return
	end
	local left = math.max(0, PassCfg.End - os.time())
	local status = if v.Active then string.format("Termina en %d días", math.ceil(left / 86400)) elseif os.time() < PassCfg.Start then "Aún no ha empezado" else "Temporada terminada"
	UI.Text({ Text = string.format("<b>%s</b>  ·  %s  ·  NIVEL %d/%d  ·  %d XP", PassCfg.Name, status, v.Tier, PassCfg.Tiers, v.XP), Size = 14, Box = UDim2.new(1, 0, 0, 20), Parent = body })
	local _, setBar = UI.Bar(body, UDim2.new(1, 0, 0, 6), UDim2.fromOffset(0, 24), C.Gold)
	setBar(if v.Tier >= PassCfg.Tiers then 1 else (v.XP % PassCfg.TierXP) / PassCfg.TierXP)
	UI.Text({ Text = "La XP de cada partida también sube el pase. Solo cosméticos y créditos." .. (if v.PremiumForSale then "" else "  Pista premium: no está a la venta."), Size = 12, TextColor3 = C.Dim, Position = UDim2.fromOffset(0, 34), Box = UDim2.new(1, 0, 0, 16), Parent = body })
	local scroll = UI.Scroll({ Size = UDim2.new(1, 0, 1, -58), Position = UDim2.fromOffset(0, 58), Parent = body })
	UI.List(nil, 4).Parent = scroll
	local function cell(row: Instance, x: number, r: any, tier: number, premium: boolean)
		local box = UI.New("Frame", { Size = UDim2.new(0.44, -6, 1, 0), Position = UDim2.new(x, 0, 0, 0), BackgroundTransparency = 1, Parent = row })
		if not r then
			UI.Text({ Text = "—", TextColor3 = C.Dim, Size = 12, Parent = box })
			return
		end
		local it = r.Item and Cosmetics.ById[r.Item]
		UI.Text({ Text = if it then it.Name .. " (" .. string.lower(Cosmetics.TypeNames[it.Type] or "") .. ")" else string.format("%d ◈ créditos", r.Credits or 0), Size = 12, TextColor3 = if it then Cosmetics.RarityColor[it.Rarity] else C.Text, Box = UDim2.new(1, -120, 1, 0), Parent = box })
		local claimed = (if premium then v.Premium else v.Free)[tostring(tier)]
		local reached = v.Tier >= tier
		local txt, can
		if claimed then
			txt, can = "RECLAMADO", false
		elseif premium and not v.HasPremium then
			txt, can = "🔒 PREMIUM", false
		elseif reached then
			txt, can = "RECLAMAR", true
		else
			txt, can = "🔒", false
		end
		local b = UI.Button({ Text = txt, Style = if can then "primary" else "secondary", Size = UDim2.fromOffset(110, 26), TextSize = 11, Position = UDim2.new(1, -112, 0.5, -13), Parent = box, OnClick = function()
			if can then
				State.Request("PassClaim", tier, premium)
			end
		end })
		if not can then
			b:SetAttribute("Disabled", true)
		end
	end
	for t = 1, PassCfg.Tiers do
		local row = UI.New("Frame", { Size = UDim2.new(1, -8, 0, 34), BackgroundColor3 = if v.Tier >= t then C.Panel2 else C.Panel, LayoutOrder = t, Parent = scroll }, { UI.Corner(4) })
		UI.Text({ Text = tostring(t), Font = UI.F.Bold, Size = 14, TextXAlignment = Enum.TextXAlignment.Center, Box = UDim2.new(0.08, 0, 1, 0), Parent = row })
		cell(row, 0.09, PassCfg.Free[t], t, false)
		cell(row, 0.55, PassCfg.Premium[t], t, true)
	end
end

local function buildBoards(body: Frame)
	local list = UI.Scroll({ Size = UDim2.new(1, 0, 1, -44), Position = UDim2.fromOffset(0, 44), Parent = body })
	UI.List(nil, 4).Parent = list
	local kinds = { GLOBAL = "Wins", SEMANAL = "Weekly", MENSUAL = "Monthly", AMIGOS = "Friends", ["NIVEL"] = "Level", BAJAS = "Kills" }
	local labels = { Wins = "victorias", Weekly = "victorias esta semana", Monthly = "victorias este mes", Friends = "victorias", Level = "nivel de cuenta", Kills = "bajas" }
	local function load(name: string)
		UI.Clear(list)
		local kind = kinds[name]
		UI.Text({ Text = "Cargando clasificación...", TextColor3 = C.Dim, Parent = list })
		task.spawn(function()
			local ok, res = pcall(function()
				return Remotes.Function("Query"):InvokeServer(kind)
			end)
			UI.Clear(list)
			if not ok or not res or res.error then
				UI.Text({ Text = if res and res.error then res.error else "No disponible ahora mismo.", TextColor3 = C.Bad, Parent = list })
				return
			end
			if #res.rows == 0 then
				UI.Text({ Text = "Todavía no hay datos validados en esta clasificación.", TextColor3 = C.Dim, Parent = list })
			end
			for _, r in res.rows do
				local mine = r.id == player.UserId
				local row = UI.New("Frame", { Size = UDim2.new(1, -8, 0, 30), BackgroundColor3 = if mine then UI.Accent else C.Panel2, BackgroundTransparency = if mine then 0.6 else 0, LayoutOrder = r.pos, Parent = list }, { UI.Corner(4), UI.Pad(6) })
				local medal = if r.pos == 1 then C.Gold elseif r.pos == 2 then C.Silver elseif r.pos == 3 then C.Bronze else C.Text
				UI.Text({ Text = r.pos .. ".", Font = UI.F.Title, Size = 15, TextColor3 = medal, Box = UDim2.new(0, 40, 1, 0), Parent = row })
				UI.Text({ Text = r.name, Font = UI.F.Bold, Size = 15, Position = UDim2.fromOffset(44, 0), Box = UDim2.new(0.6, -44, 1, 0), Parent = row })
				UI.Text({ Text = r.value .. " " .. labels[kind], Size = 13, TextColor3 = C.Dim, TextXAlignment = Enum.TextXAlignment.Right, Position = UDim2.fromScale(0.6, 0), Box = UDim2.new(0.4, 0, 1, 0), Parent = row })
			end
		end)
	end
	tabs(body, { "GLOBAL", "SEMANAL", "MENSUAL", "AMIGOS", "NIVEL", "BAJAS" }, load)
	load("GLOBAL")
end

local function buildText(body: Frame, items: { any })
	local scroll = UI.Scroll({ Size = UDim2.fromScale(1, 1), Parent = body })
	UI.List(nil, 10).Parent = scroll
	for i, it in items do
		if type(it) == "table" then
			title(scroll, it.Title, 18).LayoutOrder = i * 2
			-- alto según líneas y ajuste de texto (≈ 80 caracteres por línea a tamaño 15)
			local h = 0
			for _, line in string.split(it.Body, "\n") do
				h += math.ceil(math.max(1, utf8.len(line) or #line) / 80) * 20
			end
			UI.Text({ Text = it.Body, Size = 15, TextColor3 = C.Dim, Box = UDim2.new(1, -8, 0, math.max(40, h)), LayoutOrder = i * 2 + 1, Parent = scroll })
		else
			UI.Text({ Text = it, Size = 16, LayoutOrder = i, Parent = scroll })
		end
	end
end

------------------------------------------------------------------ Menú principal
local function refreshProfileCard()
	local p = State.Profile
	if not p or not refs.pcName then
		return
	end
	refs.pcName.Text = player.DisplayName
	refs.pcLevel.Text = string.format("%sNIVEL %d  ·  ◈ %d", if (p.Prestige or 0) > 0 then "P" .. p.Prestige .. " · " else "", p.Level, p.Credits)
	refs.pcSetXP(p.LevelXP / math.max(1, p.LevelNeed))
	refs.pcWarn.Text = if p.Loaded then "" else "⚠ Progreso no guardado"
	if currentPanel == "PERSONALIZACIÓN" and refs.customizeShow then
		refs.customizeShow(refs.customizeTab)
	elseif currentPanel == "TIENDA" then
		openPanel("TIENDA", buildStore)
	elseif currentPanel == "PERFIL" then
		openPanel("PERFIL", buildProfile)
	elseif currentPanel == "PASE" then
		openPanel("PASE", buildPass)
	elseif currentPanel == "DESAFÍOS" then
		openPanel("DESAFÍOS", buildChallenges)
	end
end

local function build()
	sg = UI.Screen("MainMenu", 30)
	mainFrame = UI.New("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = sg })
	-- oscurecido lateral para dar profundidad al fondo 3D
	UI.New("Frame", { Size = UDim2.fromScale(0.55, 1), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, Parent = mainFrame }, {
		UI.New("UIGradient", { Transparency = NumberSequence.new(0.1, 1) }),
	})
	-- partículas discretas
	for i = 1, 14 do
		local d = UI.New("Frame", { Size = UDim2.fromOffset(3, 3), Position = UDim2.fromScale(math.random(), math.random()), BackgroundColor3 = UI.Accent, BackgroundTransparency = 0.5, BorderSizePixel = 0, Parent = mainFrame }, { UI.New("UICorner", { CornerRadius = UDim.new(1, 0) }) })
		task.spawn(function()
			while d.Parent do
				local t = 8 + math.random() * 8
				UI.Tween(d, t, { Position = UDim2.fromScale(math.random(), math.random()), BackgroundTransparency = 0.3 + math.random() * 0.6 }, Enum.EasingStyle.Sine)
				task.wait(t)
			end
		end)
		local _ = i
	end
	-- fondo cinematográfico: la Tierra real de noche girando en el espacio (NASA, dominio público)
	local bgEarth = EarthBg.Create(mainFrame)
	bgEarth.ZIndex = 0
	-- encabezado
	UI.Text({ Text = GameConfig.GameName, Font = UI.F.Title, Size = 44, Position = UDim2.fromOffset(70, 54), Box = UDim2.fromOffset(700, 52), Parent = mainFrame })
	UI.New("Frame", { Size = UDim2.fromOffset(60, 3), Position = UDim2.fromOffset(72, 106), BackgroundColor3 = UI.Accent, BorderSizePixel = 0, Accent = "BackgroundColor3", Parent = mainFrame })
	UI.Text({ Text = "MULTIJUGADOR · " .. GameConfig.ModeName .. " · " .. require(Shared.WeaponConfig).Count() .. " NIVELES", Font = UI.F.Bold, Size = 13, TextColor3 = C.Dim, Position = UDim2.fromOffset(142, 99), Box = UDim2.fromOffset(600, 18), Parent = mainFrame })
	local list = UI.New("Frame", { Size = UDim2.fromOffset(380, 520), Position = UDim2.fromOffset(70, 132), BackgroundTransparency = 1, Parent = mainFrame }, { UI.List(nil, 0) })
	-- contador y pistas inferiores
	refs.online = UI.Text({ Text = "", Font = UI.F.Title, Size = 30, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 70, 1, -54), Box = UDim2.fromOffset(500, 36), Parent = mainFrame })
	UI.Text({ Text = "[CLIC / A]  SELECCIONAR      [ESC / B]  ATRÁS", Font = UI.F.Bold, Size = 12, TextColor3 = C.Dim, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 72, 1, -30), Box = UDim2.fromOffset(500, 16), Parent = mainFrame })
	task.spawn(function()
		while mainFrame.Parent do
			local n = #Players:GetPlayers()
			refs.online.Text = string.format("%d EN LÍNEA", n)
			task.wait(3)
		end
	end)
	local entries = {
		{ "JUGAR", "primary", function()
			closePanel()
			if Menu.OnPlay then
				Menu.OnPlay()
			end
		end },
		{ "PERSONALIZACIÓN", "secondary", function()
			openPanel("PERSONALIZACIÓN", buildCustomize)
		end },
		{ "PERFIL", "secondary", function()
			State.Request("Profile")
			openPanel("PERFIL", buildProfile)
		end },
		{ "DESAFÍOS", "secondary", function()
			State.Request("Profile")
			openPanel("DESAFÍOS", buildChallenges)
		end },
		{ "CLASIFICACIÓN", "secondary", function()
			openPanel("CLASIFICACIÓN", buildBoards)
		end },
		{ "PASE", "secondary", function()
			State.Request("Profile")
			openPanel("PASE", buildPass)
		end },
		{ "TIENDA", "secondary", function()
			openPanel("TIENDA", buildStore)
		end },
		{ "CONTROLES", "secondary", function()
			openPanel("CONTROLES", function(b)
				local s = State.Settings
				buildText(b, {
					{ Title = "PC (teclado y ratón)", Body = string.format("WASD moverse · Ratón cámara · Clic izq. disparar · Clic der. apuntar · %s recargar · Espacio saltar · %s correr · %s agacharse · %s contacto · %s marcador · %s pausa", s.KeyReload, s.KeySprint, s.KeyCrouch, s.KeyMelee, s.KeyBoard, s.KeyPause) },
					{ Title = "MÓVIL Y TABLETA", Body = "Joystick izquierdo para moverte y arrastra en la derecha para mirar. Botones: disparar, apuntar, recargar, saltar, agacharse, correr, contacto, marcador y pausa. Tamaño, opacidad y modo zurdo en AJUSTES." },
					{ Title = "MANDO", Body = "RT disparar · LT apuntar · X recargar · B/RB contacto · L3 correr · R3 agacharse · Select marcador · Start pausa" },
					{ Title = "REGLAS DE " .. GameConfig.ModeName, Body = "Cada baja te sube un nivel y cambia tu arma. La baja por contacto, o con los cuchillos dobles del último nivel, hace retroceder un nivel al rival. Gana quien consiga una baja con los cuchillos dobles." },
				})
			end)
		end },
		{ "AJUSTES", "secondary", function()
			openPanel("AJUSTES", Settings.Build)
		end },
		{ "NOTICIAS", "secondary", function()
			openPanel("NOTICIAS", function(b)
				-- novedades y, debajo, el registro de cambios por versión
				local items = table.clone(UIConfig.News)
				table.insert(items, { Title = "REGISTRO DE CAMBIOS", Body = "Lo último que ha cambiado en el juego, versión a versión." })
				for _, e in Changelog do
					table.insert(items, { Title = "VERSIÓN " .. e.Version .. "  ·  " .. e.Date, Body = "• " .. table.concat(e.Items, "\n• ") })
				end
				buildText(b, items)
			end)
		end },
		{ "CRÉDITOS", "secondary", function()
			openPanel("CRÉDITOS", function(b)
				local items: { any } = table.clone(UIConfig.Credits)
				table.insert(items, "Versión " .. GameConfig.Version)
				buildText(b, items)
			end)
		end },
	}
	-- lista de texto estilo consola: la opción seleccionada se vuelve naranja, se desplaza y la
	-- acompaña una barra de luz; debajo, una descripción breve. Grupos separados por espacios.
	local ORANGE = Color3.fromRGB(255, 122, 26)
	local DESC = {
		JUGAR = "Busca una partida de Juego de Armas y consigue experiencia y créditos.",
		["PERSONALIZACIÓN"] = "Camuflajes de armas, uniformes, tarjetas, emblemas, títulos, marcos, temas y efectos de victoria.",
		PERFIL = "Tus estadísticas, historial de partidas y medallas.",
		["DESAFÍOS"] = "Objetivos diarios, semanales y permanentes con recompensas.",
		["CLASIFICACIÓN"] = "Los mejores jugadores: global, semanal, mensual y amigos.",
		TIENDA = "Cosméticos con créditos ganados jugando. Sin ventajas de combate.",
		PASE = "Pase de temporada de 30 días: recompensas gratis por jugar.",
		CONTROLES = "Teclas, botones táctiles, mando y reglas del modo.",
		AJUSTES = "Cámara, audio, gráficos, interfaz y accesibilidad.",
		NOTICIAS = "Novedades de la temporada.",
		["CRÉDITOS"] = "Quién hizo este juego.",
	}
	local GAP_AFTER = { [1] = true, [7] = true, [9] = true }
	local hl = UI.New("Frame", { Size = UDim2.fromOffset(360, 36), BackgroundColor3 = ORANGE, BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 1, Parent = mainFrame }, {
		UI.New("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 1) }) }),
		UI.New("Frame", { Size = UDim2.new(0, 4, 1, 0), BackgroundColor3 = ORANGE, BorderSizePixel = 0 }),
	})
	local desc = UI.Text({ Text = "", Font = UI.F.Medium, Size = 14, TextColor3 = C.Dim, Box = UDim2.fromOffset(360, 40), LayoutOrder = 100, Parent = list })
	local items = {}
	local function select(i: number)
		for j, it in items do
			local on = j == i
			UI.Tween(it.label, 0.16, { TextColor3 = if on then ORANGE else Color3.fromRGB(235, 235, 235), Position = UDim2.fromOffset(if on then 14 else 0, 0) })
		end
		local it = items[i]
		if it then
			hl.BackgroundTransparency = 0
			local sc = (sg:FindFirstChildOfClass("UIScale") :: UIScale?)
			local k = if sc and sc.Scale > 0 then sc.Scale else 1
			UI.Tween(hl, 0.18, { Position = UDim2.fromOffset(62, (it.button.AbsolutePosition.Y - mainFrame.AbsolutePosition.Y) / k), Size = UDim2.fromOffset(360, it.button.AbsoluteSize.Y / k) }, Enum.EasingStyle.Quint)
			desc.Text = "▸ " .. (DESC[it.name] or "")
			desc.TextTransparency = 1
			UI.Tween(desc, 0.25, { TextTransparency = 0 })
		end
	end
	for i, e in entries do
		local big = i == 1
		local b = UI.New("TextButton", { Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.fromOffset(360, if big then 46 else 32), LayoutOrder = i * 2, Selectable = true, Parent = list })
		local lbl = UI.Text({ Text = e[1], Font = UI.F.Title, Size = if big then 34 else 24, TextColor3 = Color3.fromRGB(235, 235, 235), Box = UDim2.fromScale(1, 1), TextWrapped = false, Parent = b })
		items[i] = { button = b, label = lbl, name = e[1] }
		if GAP_AFTER[i] then
			UI.New("Frame", { Size = UDim2.fromOffset(10, 14), BackgroundTransparency = 1, LayoutOrder = i * 2 + 1, Parent = list })
		end
		b.MouseEnter:Connect(function()
			select(i)
			Audio.Play("UiHover")
		end)
		b.SelectionGained:Connect(function()
			select(i)
		end)
		b.Activated:Connect(function()
			Audio.Play("UiClick")
			-- destello de confirmación
			lbl.TextColor3 = Color3.new(1, 1, 1)
			UI.Tween(lbl, 0.25, { TextColor3 = ORANGE })
			e[3]()
		end)
		-- entrada escalonada
		lbl.TextTransparency = 1
		lbl.Position = UDim2.fromOffset(-40, 0)
		task.delay(0.35 + 0.045 * i, function()
			UI.Tween(lbl, 0.4, { TextTransparency = 0, Position = UDim2.new() })
		end)
		if i == 1 then
			refs.playButton = b
		end
	end
	task.delay(0.9, function()
		select(1)
	end)
	-- tarjeta de perfil
	profileCard = UI.Panel({ Size = UDim2.fromOffset(280, 78), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -24, 0, 24), Parent = mainFrame })
	UI.Pad(10).Parent = profileCard
	refs.pcName = UI.Text({ Text = player.DisplayName, Font = UI.F.Title, Size = 18, Box = UDim2.new(1, 0, 0, 22), Parent = profileCard })
	refs.pcLevel = UI.Text({ Text = "", Font = UI.F.Bold, Size = 13, TextColor3 = C.Dim, Position = UDim2.fromOffset(0, 24), Box = UDim2.new(1, 0, 0, 16), Parent = profileCard })
	local _, setXP = UI.Bar(profileCard, UDim2.new(1, 0, 0, 5), UDim2.fromOffset(0, 44))
	refs.pcSetXP = setXP
	-- indicador de conexión (latencia real con el servidor)
	local net = UI.Text({ Text = "● CONECTADO", Font = UI.F.Mono, Size = 11, TextColor3 = C.Good, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0), Box = UDim2.fromOffset(150, 14), Parent = profileCard })
	task.spawn(function()
		while net.Parent do
			local ok, ping = pcall(function()
				return player:GetNetworkPing() * 1000
			end)
			if ok then
				local col = if ping < 120 then C.Good elseif ping < 250 then C.Accent else C.Bad
				net.Text = string.format("● %d ms", math.floor(ping + 0.5))
				net.TextColor3 = col
			end
			task.wait(2)
		end
	end)
	refs.pcWarn = UI.Text({ Text = "", Size = 11, TextColor3 = C.Bad, Position = UDim2.fromOffset(0, 50), Box = UDim2.new(1, 0, 0, 14), Parent = profileCard })
	-- panel lateral
	panel = UI.Panel({ Size = UDim2.new(0.52, 0, 0.78, 0), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 600, 0.5, 0), Visible = false, Parent = mainFrame })
	UI.New("UISizeConstraint", { MinSize = Vector2.new(420, 300), MaxSize = Vector2.new(820, 700), Parent = panel })
	UI.Pad(16).Parent = panel
	panelTitle = UI.Text({ Text = "", Font = UI.F.Title, Size = 24, Box = UDim2.new(1, -60, 0, 30), Parent = panel })
	UI.Button({ Text = "✕", Style = "ghost", Size = UDim2.fromOffset(40, 32), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0), Parent = panel, OnClick = closePanel })
	panelBody = UI.New("Frame", { Size = UDim2.new(1, 0, 1, -42), Position = UDim2.fromOffset(0, 42), BackgroundTransparency = 1, Parent = panel })
	State.ProfileChanged:Connect(refreshProfileCard)
	refreshProfileCard()
end

function Menu.Show(v: boolean)
	if not sg then
		build()
	end
	sg.Enabled = v
	if v then
		Audio.Music("MusMenu")
	end
end

function Menu.Start()
	build()
	sg.Enabled = false
end

return Menu
