-- MatchScreens: marcador ampliado, pantalla de victoria, resultados, menú de pausa,
-- barra de espectador y notificaciones con prioridad (sin llenar la pantalla).

local Players = game:GetService("Players")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("GunGame"):WaitForChild("Shared")
local GameConfig = require(Shared.GameConfig)
local MapConfig = require(Shared.MapConfig)
local Cosmetics = require(Shared.CosmeticsConfig)
local CosmeticsOn = (require(Shared.GameConfig) :: any).CosmeticsEnabled == true
local Rules = require(Shared.Rules)
local WeaponConfig = require(Shared.WeaponConfig)
local State = require(script.Parent.State)
local UI = require(script.Parent.UIKit)
local Audio = require(script.Parent.AudioController)
local Settings = require(script.Parent.SettingsScreen)

local MS = {}
MS.OnPlayAgain = nil :: (() -> ())?
MS.OnMenu = nil :: (() -> ())?
MS.OnSpectateNext = nil :: ((number) -> ())?
MS.OnLeaveSpectate = nil :: (() -> ())?
local C = UI.C
local player = Players.LocalPlayer
local refs: any = {}

------------------------------------------------------------------ marcador ampliado
local function boardRow(parent: Instance, r: any, total: number, order: number, winnerId: number?)
	local mine = r.UserId == player.UserId
	local win = winnerId and r.UserId == winnerId
	local row = UI.New("Frame", { Size = UDim2.new(1, 0, 0, 34), BackgroundColor3 = if win then C.Gold elseif mine then UI.Accent else C.Panel2, BackgroundTransparency = if win or mine then 0.55 else 0, LayoutOrder = order, Parent = parent }, { UI.Corner(4) })
	local frame = CosmeticsOn and Cosmetics.ById[r.Frame or ""]
	if frame and frame.Id ~= "FrmSimple" then
		UI.Stroke(frame.A, 2, 0).Parent = row
	end
	local cols = {
		{ (if r.Pos == 1 then "♛ " else "") .. tostring(r.Pos), 0, 0.08 },
		{ r.Name .. (if r.Connected then "" else "  (desconectado)"), 0.08, 0.34 },
		{ string.format("%d/%d", r.Level, total), 0.42, 0.12 },
		{ tostring(r.Kills), 0.54, 0.1 },
		{ tostring(r.Deaths), 0.64, 0.1 },
		{ tostring(r.Score), 0.74, 0.1 },
	}
	for i, c in cols do
		UI.Text({ Text = c[1], Font = if i <= 2 then UI.F.Bold else UI.F.Medium, Size = 14, TextColor3 = if r.Connected then C.Text else C.Dim, Position = UDim2.new(c[2], 8, 0, 0), Box = UDim2.new(c[3], -8, 1, 0), TextTruncate = Enum.TextTruncate.AtEnd, TextWrapped = false, Parent = row })
	end
	local tit = CosmeticsOn and Cosmetics.ById[r.Title or ""]
	local _, set = UI.Bar(row, UDim2.new(0.14, -12, 0, 6), UDim2.new(0.85, 0, 0.5, -3), if r.Pos == 1 then C.Gold else nil)
	set(r.Level / total)
	if tit and tit.Id ~= "TitNovato" then
		UI.Text({ Text = tit.Name, Size = 9, TextColor3 = tit.A, Position = UDim2.new(0.08, 8, 1, -12), Box = UDim2.new(0.3, 0, 0, 11), Parent = row })
	end
end

local function header(parent: Instance)
	local h = UI.New("Frame", { Size = UDim2.new(1, 0, 0, 20), BackgroundTransparency = 1, LayoutOrder = 0, Parent = parent })
	for _, c in { { "POS.", 0, 0.08 }, { "JUGADOR", 0.08, 0.34 }, { "NIVEL", 0.42, 0.12 }, { "BAJAS", 0.54, 0.1 }, { "MUERTES", 0.64, 0.1 }, { "PUNTOS", 0.74, 0.1 }, { "PROGRESO", 0.85, 0.15 } } do
		UI.Text({ Text = c[1], Font = UI.F.Bold, Size = 11, TextColor3 = C.Dim, Position = UDim2.new(c[2], 8, 0, 0), Box = UDim2.new(c[3], -8, 1, 0), Parent = h })
	end
end

local function drawBoard()
	if not refs.board.Enabled then
		return
	end
	local list = refs.boardList
	UI.Clear(list)
	header(list)
	local total = State.Match.levels or WeaponConfig.Count()
	for i, r in State.Board do
		boardRow(list, r, total, i, nil)
	end
	local info = MapConfig.ById[State.Match.mapId or ""]
	refs.boardTitle.Text = "MARCADOR · " .. (if info then info.Name else "") .. " · " .. GameConfig.ModeName
end

function MS.ToggleBoard(v: boolean)
	refs.board.Enabled = v
	State.BoardOpen = v
	if v then
		drawBoard()
	end
end

------------------------------------------------------------------ victoria y resultados
local function confetti(parent: Instance, colors: { Color3 })
	for i = 1, 60 do
		local c = colors[(i % #colors) + 1]
		local p = UI.New("Frame", { Size = UDim2.fromOffset(math.random(6, 12), math.random(10, 18)), Position = UDim2.new(math.random(), 0, -0.05, 0), Rotation = math.random(0, 360), BackgroundColor3 = c, BorderSizePixel = 0, Parent = parent })
		local t = 2 + math.random() * 2.5
		task.delay(math.random() * 1.2, function()
			UI.Tween(p, t, { Position = UDim2.new(p.Position.X.Scale + (math.random() - 0.5) * 0.2, 0, 1.05, 0), Rotation = p.Rotation + math.random(-360, 360) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			task.delay(t, function()
				p:Destroy()
			end)
		end)
	end
end

function MS.Victory(e: any)
	local v = refs.victory
	v.Enabled = true
	local f = refs.vicFrame
	UI.Clear(f)
	local won = e.id == player.UserId
	local text = if e.cancelled then "PARTIDA TERMINADA" elseif won then "VICTORIA" else "DERROTA"
	local sub
	if e.cancelled then
		sub = "No quedan rivales suficientes. Esta partida no cuenta para las estadísticas."
	elseif e.reason == "time" then
		sub = "Tiempo agotado · Gana " .. e.name .. " por clasificación"
	else
		sub = e.name .. " completó los " .. (State.Match.levels or WeaponConfig.Count()) .. " niveles"
	end
	local info = MapConfig.ById[State.Match.mapId or ""]
	-- franja táctica inferior
	UI.New("Frame", { Size = UDim2.fromScale(1, 0.55), Position = UDim2.fromScale(0, 0.45), BackgroundColor3 = Color3.fromRGB(20, 70, 40), BorderSizePixel = 0, Parent = f }, {
		UI.New("UIGradient", { Rotation = 90, Transparency = NumberSequence.new(1, 0.55) }),
	})
	UI.Text({ Text = (if info then info.Name else "") .. "  ·  " .. GameConfig.ModeName, Font = UI.F.Bold, Size = 15, TextColor3 = C.Dim, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.2), Box = UDim2.fromOffset(900, 20), Parent = f })
	local big = UI.Text({ Text = text, Font = UI.F.Title, Size = 110, TextColor3 = if won then C.Gold elseif e.cancelled then C.Text else Color3.fromRGB(235, 235, 235), TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.31), Box = UDim2.fromOffset(1100, 130), TextStrokeTransparency = 0.5, Parent = f })
	local sc = UI.New("UIScale", { Scale = 2.4, Parent = big })
	big.TextTransparency = 1
	UI.Tween(big, 0.3, { TextTransparency = 0 })
	UI.Tween(sc, 0.55, { Scale = 1 }, Enum.EasingStyle.Back)
	UI.Text({ Text = sub, Font = UI.F.Bold, Size = 18, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.41), Box = UDim2.fromOffset(1100, 26), Parent = f })
	if not e.cancelled then
		-- podio: los tres primeros con su nivel y bajas
		local podium = UI.New("Frame", { Size = UDim2.fromOffset(960, 130), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.52), BackgroundTransparency = 1, Parent = f }, { UI.New("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 24), HorizontalAlignment = Enum.HorizontalAlignment.Center }) })
		local total = State.Match.levels or WeaponConfig.Count()
		for i = 1, math.min(3, #State.Board) do
			local r = State.Board[i]
			local card = UI.New("Frame", { Size = UDim2.fromOffset(300, 120), BackgroundTransparency = 1, LayoutOrder = i, Parent = podium })
			UI.New("Frame", { Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = C.Line, BorderSizePixel = 0, Parent = card })
			UI.Text({ Text = tostring(i), Font = UI.F.Title, Size = 56, TextColor3 = if i == 1 then C.Gold elseif i == 2 then C.Silver else C.Bronze, Position = UDim2.fromOffset(0, 10), Box = UDim2.fromOffset(50, 64), Parent = card })
			UI.Text({ Text = r.Name, Font = UI.F.Title, Size = 20, Position = UDim2.fromOffset(60, 14), Box = UDim2.new(1, -60, 0, 26), TextTruncate = Enum.TextTruncate.AtEnd, TextWrapped = false, Parent = card })
			UI.Text({ Text = if r.UserId == e.id then "GANADOR" else (i .. "º PUESTO"), Font = UI.F.Bold, Size = 11, TextColor3 = if r.UserId == e.id then C.Gold else C.Dim, Position = UDim2.fromOffset(60, 40), Box = UDim2.new(1, -60, 0, 14), Parent = card })
			UI.Text({ Text = string.format("<b>%d/%d</b>  NIVEL      <b>%d</b>  BAJAS      <b>%d</b>  MUERTES", r.Level, total, r.Kills, r.Deaths), Font = UI.F.Mono, Size = 13, Position = UDim2.fromOffset(0, 80), Box = UDim2.new(1, 0, 0, 18), Parent = card })
			card.Position = UDim2.fromOffset(0, 30)
		end
		local fx = Cosmetics.ById[e.fx or "FxConfeti"] or Cosmetics.ById.FxConfeti
		confetti(f, { fx.A, fx.B, UI.Accent, Color3.new(1, 1, 1) })
		Audio.Music(nil)
		Audio.Play(if won then "VictorySting" else "DefeatSting")
	end
end

function MS.Results(e: any)
	refs.victory.Enabled = false
	local r = refs.results
	r.Enabled = true
	local f = refs.resBody
	UI.Clear(f)
	Audio.Music("MusResults")
	local info = MapConfig.ById[e.map or ""]
	local total = State.Match.levels or WeaponConfig.Count()
	local winRow = nil
	for _, row in e.rows or {} do
		if row.UserId == e.winner then
			winRow = row
		end
	end
	refs.resTitle.Text = if e.cancelled then "RESULTADOS · PARTIDA ANULADA" else "RESULTADOS"
	refs.resSub.Text = string.format("%s · %s · Duración %s", if info then info.Name else "", GameConfig.ModeName, Rules.FormatTime(e.duration or 0))
	-- cabecera: desglose de XP · anillo de rango · equipamiento más alto alcanzado
	local myRow = nil
	for _, row in e.rows or {} do
		if row.UserId == player.UserId then
			myRow = row
		end
	end
	local rw0 = e.reward
	if rw0 and myRow then
		local hero = UI.New("Frame", { Size = UDim2.new(1, 0, 0, 250), BackgroundTransparency = 1, LayoutOrder = 0, Parent = f })
		-- izquierda: desglose
		local left = UI.New("Frame", { Size = UDim2.new(0.36, 0, 1, 0), BackgroundTransparency = 1, Parent = hero }, { UI.List(nil, 6) })
		local hdr = UI.New("Frame", { Size = UDim2.new(1, 0, 0, 16), BackgroundTransparency = 1, LayoutOrder = 0, Parent = left })
		UI.Text({ Text = "XP", Font = UI.F.Mono, Size = 11, TextColor3 = C.Gold, TextXAlignment = Enum.TextXAlignment.Right, Position = UDim2.fromScale(0.55, 0), Box = UDim2.new(0.2, 0, 1, 0), Parent = hdr })
		UI.Text({ Text = "◈", Font = UI.F.Mono, Size = 11, TextColor3 = C.Gold, TextXAlignment = Enum.TextXAlignment.Right, Position = UDim2.fromScale(0.78, 0), Box = UDim2.new(0.2, 0, 1, 0), Parent = hdr })
		local won = e.winner == player.UserId
		local chXP, chCr = 0, 0
		for _, c in rw0.challenges or {} do
			chXP += c.xp
			chCr += c.credits
		end
		local lines = {
			{ "PARTIDA COMPLETADA", "", GameConfig.XP.Match + GameConfig.XP.Completed, GameConfig.Credits.Match },
			{ "BAJAS", tostring(myRow.Kills), myRow.Kills * GameConfig.XP.Kill, myRow.Kills * GameConfig.Credits.PerKill },
			{ "PUESTO FINAL", myRow.Pos .. "º", GameConfig.XP.PlaceBonus[myRow.Pos] or 0, 0 },
			{ "VICTORIA", if won then "1" else "0", if won then GameConfig.XP.Win else 0, if won then GameConfig.Credits.Win else 0 },
			{ "DESAFÍOS", tostring(#(rw0.challenges or {})), chXP, chCr },
		}
		local tx, tc = 0, 0
		for i, l in lines do
			tx += l[3]
			tc += l[4]
			local r = UI.New("Frame", { Size = UDim2.new(1, 0, 0, 20), BackgroundTransparency = 1, LayoutOrder = i, Parent = left })
			UI.Text({ Text = l[1], Font = UI.F.Bold, Size = 14, Box = UDim2.new(0.45, 0, 1, 0), Parent = r })
			UI.Text({ Text = l[2], Font = UI.F.Mono, Size = 13, TextColor3 = C.Dim, Position = UDim2.fromScale(0.42, 0), Box = UDim2.new(0.1, 0, 1, 0), Parent = r })
			UI.Text({ Text = "+" .. l[3], Font = UI.F.Mono, Size = 13, TextColor3 = C.Gold, TextXAlignment = Enum.TextXAlignment.Right, Position = UDim2.fromScale(0.55, 0), Box = UDim2.new(0.2, 0, 1, 0), Parent = r })
			UI.Text({ Text = if l[4] > 0 then "+" .. l[4] else "", Font = UI.F.Mono, Size = 13, TextColor3 = C.Good, TextXAlignment = Enum.TextXAlignment.Right, Position = UDim2.fromScale(0.78, 0), Box = UDim2.new(0.2, 0, 1, 0), Parent = r })
		end
		UI.New("Frame", { Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = C.Line, BorderSizePixel = 0, LayoutOrder = 20, Parent = left })
		local tot = UI.New("Frame", { Size = UDim2.new(1, 0, 0, 22), BackgroundTransparency = 1, LayoutOrder = 21, Parent = left })
		UI.Text({ Text = "TOTAL", Font = UI.F.Title, Size = 15, Box = UDim2.new(0.5, 0, 1, 0), Parent = tot })
		UI.Text({ Text = "+" .. tx, Font = UI.F.Mono, Size = 15, TextColor3 = C.Gold, TextXAlignment = Enum.TextXAlignment.Right, Position = UDim2.fromScale(0.55, 0), Box = UDim2.new(0.2, 0, 1, 0), Parent = tot })
		UI.Text({ Text = "+" .. tc, Font = UI.F.Mono, Size = 15, TextColor3 = C.Good, TextXAlignment = Enum.TextXAlignment.Right, Position = UDim2.fromScale(0.78, 0), Box = UDim2.new(0.2, 0, 1, 0), Parent = tot })
		-- centro: anillo de rango (nivel de cuenta)
		local center = UI.New("Frame", { Size = UDim2.new(0.28, 0, 1, 0), Position = UDim2.fromScale(0.36, 0), BackgroundTransparency = 1, Parent = hero })
		local ring, setRing = UI.Ring(center, 190, C.Gold)
		ring.AnchorPoint = Vector2.new(0.5, 0)
		ring.Position = UDim2.new(0.5, 0, 0, 0)
		local rankLbl = UI.Text({ Text = "RANGO", Font = UI.F.Bold, Size = 11, TextColor3 = C.Dim, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.3, 0), Box = UDim2.fromOffset(120, 14), Parent = ring })
		local rankNum = UI.Text({ Text = "1", Font = UI.F.Title, Size = 60, TextColor3 = C.Gold, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.55), Box = UDim2.fromOffset(140, 70), Parent = ring })
		local xpLine = UI.Text({ Text = "", Font = UI.F.Mono, Size = 13, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 200), Box = UDim2.fromOffset(320, 18), Parent = center })
		local _ = rankLbl
		local function paintRank()
			local p = State.Profile
			if not p then
				return
			end
			rankNum.Text = tostring(p.Level)
			xpLine.Text = string.format("%d / %d PUNTOS DE EXPERIENCIA", p.LevelXP, p.LevelNeed)
			setRing(p.LevelXP / math.max(1, p.LevelNeed), 1.2)
		end
		paintRank()
		refs.paintRank = paintRank
		-- derecha: equipamiento más alto alcanzado y siguiente objetivo
		local right = UI.New("Frame", { Size = UDim2.new(0.34, 0, 1, 0), Position = UDim2.fromScale(0.66, 0), BackgroundTransparency = 1, Parent = hero })
		local top = WeaponConfig.Get(myRow.Level)
		UI.Text({ Text = "MEJOR NIVEL ALCANZADO", Font = UI.F.Bold, Size = 11, TextColor3 = C.Dim, Box = UDim2.new(1, 0, 0, 14), Parent = right })
		UI.WeaponIcon(right, top.Id, UDim2.fromOffset(200, 90)).Position = UDim2.fromOffset(0, 18)
		UI.Text({ Text = string.format("%s  ·  NIVEL %02d / %d", top.Name, myRow.Level, total), Font = UI.F.Title, Size = 15, TextColor3 = top.Color, Position = UDim2.fromOffset(0, 112), Box = UDim2.new(1, 0, 0, 20), Parent = right })
		local _, setP = UI.Bar(right, UDim2.new(1, -10, 0, 4), UDim2.fromOffset(0, 138), C.Gold)
		setP(myRow.Level / total)
		if winRow then
			UI.Text({ Text = "GANADOR: <b>" .. winRow.Name .. "</b>", Size = 14, TextColor3 = C.Gold, Position = UDim2.fromOffset(0, 152), Box = UDim2.new(1, 0, 0, 18), Parent = right })
		end
	elseif winRow then
		local w = UI.Panel({ Size = UDim2.new(1, 0, 0, 70), LayoutOrder = 1, Parent = f })
		UI.Pad(10).Parent = w
		UI.Text({ Text = "♛ " .. winRow.Name, Font = UI.F.Title, Size = 26, TextColor3 = C.Gold, Box = UDim2.new(1, 0, 0, 30), Parent = w })
		UI.Text({ Text = string.format("Nivel %d/%d · %d bajas · %d muertes · %d puntos", winRow.Level, total, winRow.Kills, winRow.Deaths, winRow.Score), Size = 15, Position = UDim2.fromOffset(0, 32), Box = UDim2.new(1, 0, 0, 20), Parent = w })
	end
	local tbl = UI.New("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = 2, Parent = f }, { UI.List(nil, 3) })
	header(tbl)
	for i, row in e.rows or {} do
		boardRow(tbl, row, total, i, e.winner)
	end
	-- estadísticas personales y recompensas
	local rw = e.reward
	local mine = nil
	for _, row in e.rows or {} do
		if row.UserId == player.UserId then
			mine = row
		end
	end
	local p = UI.Panel({ Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 3, Parent = f })
	UI.Pad(10).Parent = p
	UI.List(nil, 4).Parent = p
	if mine then
		UI.Text({ Text = string.format("TU RESULTADO: %dº · nivel %d/%d · %d bajas · %d veces eliminado", mine.Pos, mine.Level, total, mine.Kills, mine.Deaths), Font = UI.F.Bold, Size = 16, LayoutOrder = 1, Parent = p })
	else
		UI.Text({ Text = "Has visto esta partida como espectador.", Size = 15, TextColor3 = C.Dim, LayoutOrder = 1, Parent = p })
	end
	if rw then
		UI.Text({ Text = string.format("RECOMPENSAS: +%d XP · +%d créditos", rw.xp, rw.credits) .. (if (rw.xpMult or 1) > 1 then string.format("  ·  XP ×%d FIN DE SEMANA", rw.xpMult) else ""), Font = UI.F.Bold, Size = 16, TextColor3 = UI.Accent, LayoutOrder = 2, Parent = p })
		for i, c in rw.challenges or {} do
			UI.Text({ Text = "✔ Desafío completado: " .. c.desc, Size = 14, TextColor3 = C.Good, LayoutOrder = 2 + i, Parent = p })
		end
		local names = { FirstBlood = "Primera baja", DoubleKill = "Doble baja", MultiKill = "Baja múltiple", Humiliation = "Humillación", Victory = "Victoria", Flawless = "Sin un rasguño", Streak5 = "Racha de 5", Streak10 = "Racha de 10", Streak15 = "Racha de 15", Revenge = "Venganza", LeaderKill = "Líder eliminado", Nemesis = "Némesis vengado" }
		local medals = {}
		for id, n in rw.medals or {} do
			table.insert(medals, (names[id] or id) .. (if n > 1 then " ×" .. n else ""))
		end
		if #medals > 0 then
			UI.Text({ Text = "MEDALLAS: " .. table.concat(medals, " · "), Size = 14, LayoutOrder = 20, Parent = p })
		end
	elseif e.cancelled then
		UI.Text({ Text = "Partida anulada: no se registran estadísticas ni recompensas.", Size = 14, TextColor3 = C.Dim, LayoutOrder = 2, Parent = p })
	end
	refs.resEnds = State.Now() + GameConfig.ResultsDuration
end

function MS.HideResults()
	refs.results.Enabled = false
	refs.victory.Enabled = false
end

------------------------------------------------------------------ pausa
function MS.TogglePause(v: boolean?)
	local open = if v == nil then not refs.pause.Enabled else v
	refs.pause.Enabled = open
	State.Paused = open
	if not open then
		refs.pauseSettings.Visible = false
	end
end

------------------------------------------------------------------ espectador
function MS.Spectator(v: boolean, name: string?, level: number?, pos: number?)
	refs.spec.Enabled = v
	if v and name then
		refs.specName.Text = "OBSERVANDO: " .. name
		refs.specInfo.Text = string.format("Nivel %d/%d · %dº puesto", level or 1, State.Match.levels or WeaponConfig.Count(), pos or 0)
	end
end

------------------------------------------------------------------ notificaciones
local active: { Frame } = {}
function MS.Notify(title: string, body: string, priority: number?, color: Color3?)
	local pri = priority or 1
	-- máximo 3 visibles; las de prioridad baja se descartan si la pila está llena
	if #active >= 3 then
		if pri < 2 then
			return
		end
		local old = table.remove(active, 1)
		if old then
			old:Destroy()
		end
	end
	local f = UI.Panel({ Size = UDim2.fromOffset(320, 62), LayoutOrder = math.floor(os.clock() * 10), Parent = refs.notes })
	UI.Pad(10).Parent = f
	UI.New("Frame", { Size = UDim2.new(0, 3, 1, 0), Position = UDim2.fromOffset(-10, 0), BackgroundColor3 = color or UI.Accent, BorderSizePixel = 0, Parent = f })
	UI.Text({ Text = title, Font = UI.F.Title, Size = 14, Box = UDim2.new(1, 0, 0, 18), Parent = f })
	UI.Text({ Text = body, Size = 12, TextColor3 = C.Dim, Position = UDim2.fromOffset(0, 20), Box = UDim2.new(1, 0, 0, 28), Parent = f })
	f.Position = UDim2.fromOffset(340, 0)
	table.insert(active, f)
	Audio.Play(if pri >= 2 then "Unlock" else "UiNotify")
	task.delay(2 + pri * 1.5, function()
		if f.Parent then
			UI.Tween(f, 0.3, { BackgroundTransparency = 1 })
			task.wait(0.3)
			local i = table.find(active, f)
			if i then
				table.remove(active, i)
			end
			f:Destroy()
		end
	end)
end

------------------------------------------------------------------ construcción
function MS.Start()
	-- marcador
	refs.board = UI.Screen("Scoreboard", 50)
	refs.board.Enabled = false
	local bp = UI.Panel({ Size = UDim2.new(0.8, 0, 0.75, 0), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Parent = refs.board })
	UI.New("UISizeConstraint", { MaxSize = Vector2.new(1000, 640), Parent = bp })
	UI.Pad(16).Parent = bp
	refs.boardTitle = UI.Text({ Text = "MARCADOR", Font = UI.F.Title, Size = 22, Box = UDim2.new(1, 0, 0, 28), Parent = bp })
	refs.boardList = UI.Scroll({ Size = UDim2.new(1, 0, 1, -36), Position = UDim2.fromOffset(0, 36), Parent = bp })
	UI.List(nil, 3).Parent = refs.boardList
	State.BoardChanged:Connect(drawBoard)
	-- victoria
	refs.victory = UI.Screen("VictoryScreen", 70)
	refs.victory.Enabled = false
	refs.vicFrame = UI.New("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.45, Parent = refs.victory })
	-- resultados
	refs.results = UI.Screen("ResultsScreen", 71)
	refs.results.Enabled = false
	local rp = UI.New("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = UI.C.Bg, BackgroundTransparency = 0.08, Parent = refs.results })
	UI.New("Frame", { Size = UDim2.fromScale(1, 0.6), Position = UDim2.fromScale(0, 0.4), BackgroundColor3 = Color3.fromRGB(20, 70, 40), BorderSizePixel = 0, ZIndex = 0, Parent = rp }, { UI.New("UIGradient", { Rotation = 90, Transparency = NumberSequence.new(1, 0.6) }) })
	State.ProfileChanged:Connect(function()
		if refs.results.Enabled and refs.paintRank then
			refs.paintRank()
		end
	end)
	UI.Pad(30).Parent = rp
	refs.resTitle = UI.Text({ Text = "RESULTADOS", Font = UI.F.Title, Size = 40, Box = UDim2.new(1, 0, 0, 46), Parent = rp })
	refs.resSub = UI.Text({ Text = "", Font = UI.F.Bold, Size = 15, TextColor3 = UI.Accent, Position = UDim2.fromOffset(0, 46), Box = UDim2.new(1, 0, 0, 20), Parent = rp })
	refs.resBody = UI.Scroll({ Size = UDim2.new(1, 0, 1, -140), Position = UDim2.fromOffset(0, 74), Parent = rp })
	UI.List(nil, 10).Parent = refs.resBody
	local bar = UI.New("Frame", { Size = UDim2.new(1, 0, 0, 50), AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 0), BackgroundTransparency = 1, Parent = rp }, { UI.List(Enum.FillDirection.Horizontal, 10) })
	refs.resTimer = UI.Text({ Text = "", Size = 14, TextColor3 = C.Dim, LayoutOrder = 3, Box = UDim2.fromOffset(300, 48), Parent = bar })
	UI.Button({ Text = "JUGAR OTRA VEZ", Size = UDim2.fromOffset(220, 48), LayoutOrder = 1, Parent = bar, OnClick = function()
		State.Request("Queue")
		if MS.OnPlayAgain then
			MS.OnPlayAgain()
		end
	end })
	UI.Button({ Text = "VOLVER AL MENÚ", Style = "ghost", Size = UDim2.fromOffset(220, 48), LayoutOrder = 2, Parent = bar, OnClick = function()
		if MS.OnMenu then
			MS.OnMenu()
		end
	end })
	task.spawn(function()
		while true do
			task.wait(0.5)
			if refs.results.Enabled and refs.resEnds then
				refs.resTimer.Text = "Siguiente sala en " .. Rules.FormatTime(refs.resEnds - State.Now())
			end
		end
	end)
	-- pausa
	refs.pause = UI.Screen("PauseMenu", 80)
	refs.pause.Enabled = false
	local pf = UI.New("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.4, Parent = refs.pause })
	local plist = UI.New("Frame", { Size = UDim2.fromOffset(280, 300), Position = UDim2.fromOffset(60, 140), BackgroundTransparency = 1, Parent = pf }, { UI.List(nil, 8) })
	UI.Text({ Text = "PAUSA", Font = UI.F.Title, Size = 40, Position = UDim2.fromOffset(60, 80), Box = UDim2.fromOffset(400, 50), Parent = pf })
	UI.Text({ Text = "La partida sigue en marcha mientras estás en este menú.", Size = 13, TextColor3 = C.Dim, Position = UDim2.fromOffset(62, 120), Box = UDim2.fromOffset(500, 18), Parent = pf })
	refs.pauseSettings = UI.Panel({ Size = UDim2.new(0.55, 0, 0.75, 0), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -30, 0.5, 0), Visible = false, Parent = pf })
	UI.Pad(16).Parent = refs.pauseSettings
	UI.Button({ Text = "CONTINUAR", Size = UDim2.fromOffset(260, 46), LayoutOrder = 1, Parent = plist, OnClick = function()
		MS.TogglePause(false)
	end })
	UI.Button({ Text = "AJUSTES", Style = "secondary", Size = UDim2.fromOffset(260, 42), LayoutOrder = 2, Parent = plist, OnClick = function()
		refs.pauseSettings.Visible = true
		UI.Clear(refs.pauseSettings)
		Settings.Build(refs.pauseSettings)
	end })
	UI.Button({ Text = "MARCADOR", Style = "secondary", Size = UDim2.fromOffset(260, 42), LayoutOrder = 3, Parent = plist, OnClick = function()
		MS.TogglePause(false)
		MS.ToggleBoard(true)
		task.delay(4, function()
			MS.ToggleBoard(false)
		end)
	end })
	-- espectador
	refs.spec = UI.Screen("SpectatorBar", 45)
	refs.spec.Enabled = false
	local sp = UI.Panel({ Size = UDim2.fromOffset(520, 70), AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -20), Parent = refs.spec })
	refs.specName = UI.Text({ Text = "", Font = UI.F.Title, Size = 18, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 8), Box = UDim2.new(1, 0, 0, 22), Parent = sp })
	refs.specInfo = UI.Text({ Text = "", Size = 13, TextColor3 = C.Dim, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 32), Box = UDim2.new(1, 0, 0, 18), Parent = sp })
	UI.Button({ Text = "◀", Style = "secondary", Size = UDim2.fromOffset(46, 46), Position = UDim2.fromOffset(10, 12), Parent = sp, OnClick = function()
		if MS.OnSpectateNext then
			MS.OnSpectateNext(-1)
		end
	end })
	UI.Button({ Text = "▶", Style = "secondary", Size = UDim2.fromOffset(46, 46), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 12), Parent = sp, OnClick = function()
		if MS.OnSpectateNext then
			MS.OnSpectateNext(1)
		end
	end })
	UI.Button({ Text = "SALIR", Style = "ghost", Size = UDim2.fromOffset(120, 36), AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0, -6), TextSize = 13, Parent = sp, OnClick = function()
		if MS.OnLeaveSpectate then
			MS.OnLeaveSpectate()
		end
	end })
	-- notificaciones
	local ng = UI.Screen("NotificationsInterface", 90)
	refs.notes = UI.New("Frame", { Size = UDim2.fromOffset(330, 240), AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -16, 1, -120), BackgroundTransparency = 1, Parent = ng }, { UI.New("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, VerticalAlignment = Enum.VerticalAlignment.Bottom }) })
	State.GameEvent:Connect(function(e)
		if e.k == "Notify" then
			MS.Notify(e.title, e.body, e.priority, if e.kind == "Challenge" then C.Good elseif e.kind == "Invite" then C.Info else nil)
		end
	end)
end

return MS
