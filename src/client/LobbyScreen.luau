-- LobbyScreen: sala de espera cinematográfica (sin avatares caminando), votación de mapas,
-- grupos, cuenta regresiva en blanco y negro sincronizada con el servidor, pantalla de carga con
-- progreso real y presentación "GUN GAME / JUEGO DE ARMAS".

local Players = game:GetService("Players")
local SocialService = game:GetService("SocialService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Root = ReplicatedStorage:WaitForChild("GunGame")
local Shared = Root:WaitForChild("Shared")
local GameConfig = require(Shared.GameConfig)
local MapConfig = require(Shared.MapConfig)
local UIConfig = require(Shared.UIConfig)
local Ladders = require(Shared.Ladders)
local Rules = require(Shared.Rules)
local State = require(script.Parent.State)
local UI = require(script.Parent.UIKit)
local Audio = require(script.Parent.AudioController)
local Effects = require(script.Parent.EffectsController)
local EarthBg = require(script.Parent.EarthBackground)

local Lobby = {}
Lobby.OnLeave = nil :: (() -> ())?
Lobby.OnSpectate = nil :: (() -> ())?
local C = UI.C
local player = Players.LocalPlayer
local sg: ScreenGui
local refs: any = {}
local shownNames: { [number]: boolean } = {}
local lastCount = -1
local countdownActive = false
local goShowing = false -- la cuenta 3-2-1-INICIAR sigue en pantalla
local lastTick = -1

------------------------------------------------------------------ construcción
local function mapCard(parent: Instance, info: any, order: number): Frame
	local f = UI.New("TextButton", { Text = "", AutoButtonColor = false, Size = UDim2.new(1 / #MapConfig.List, -8, 1, 0), BackgroundColor3 = C.Panel2, LayoutOrder = order, Parent = parent }, { UI.Corner(8) })
	local stroke = UI.Stroke(info.Accent, 2, 1)
	stroke.Parent = f
	local vp = UI.New("ViewportFrame", { Size = UDim2.new(1, -12, 0.58, 0), Position = UDim2.fromOffset(6, 6), BackgroundColor3 = Color3.fromRGB(8, 10, 14), Ambient = Color3.fromRGB(160, 160, 170), LightColor = Color3.fromRGB(255, 240, 220), LightDirection = Vector3.new(-1, -2, -1), Parent = f }, { UI.Corner(6) })
	local previews = Root:WaitForChild("Assets"):FindFirstChild("MapPreviews")
	local tmpl = previews and previews:FindFirstChild(info.Id) :: Model?
	if tmpl then
		local m = tmpl:Clone()
		m.Parent = vp
		local cam = Instance.new("Camera")
		cam.FieldOfView = 40
		vp.CurrentCamera = cam
		cam.Parent = vp
		local cf, size = m:GetBoundingBox()
		local r = math.max(size.X, size.Z) * 1.05
		local a = order * 1.3
		task.spawn(function()
			while vp.Parent do
				-- con la sala oculta (en partida) no se mueve la cámara: ahorra CPU en móviles
				if sg and sg.Enabled then
					a += 0.004
					cam.CFrame = CFrame.lookAt(cf.Position + Vector3.new(math.cos(a) * r, r * 0.55, math.sin(a) * r), cf.Position)
					task.wait(1 / 30)
				else
					task.wait(0.5)
				end
			end
		end)
	else
		vp.BackgroundColor3 = info.Accent:Lerp(Color3.new(0, 0, 0), 0.6)
	end
	UI.Text({ Text = info.Name, Font = UI.F.Title, Size = 18, Position = UDim2.new(0, 10, 0.6, 2), Box = UDim2.new(1, -20, 0, 22), Parent = f })
	UI.Text({ Text = info.Subtitle .. " · " .. info.Size, Size = 11, TextColor3 = info.Accent, Position = UDim2.new(0, 10, 0.6, 24), Box = UDim2.new(1, -20, 0, 14), Parent = f })
	local votes = UI.Text({ Name = "Votes", Text = "0 VOTOS", Font = UI.F.Bold, Size = 13, Position = UDim2.new(0, 10, 1, -24), Box = UDim2.new(1, -20, 0, 18), Parent = f })
	f:SetAttribute("MapId", info.Id)
	f.Activated:Connect(function()
		Audio.Play("UiClick")
		State.Request("Vote", info.Id)
	end)
	refs.cards[info.Id] = { frame = f, stroke = stroke, votes = votes }
	return f
end

local function build()
	sg = UI.Screen("LobbyInterface", 40)
	sg.Enabled = false
	EarthBg.Create(sg, { center = UDim2.new(1, -120, 0.75, 0), size = 1000 })
	local root = UI.New("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.35, Parent = sg }, {
		UI.New("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(0.5, 0.6), NumberSequenceKeypoint.new(1, 0.1) }) }),
	})
	refs.root = root
	refs.cards = {}
	UI.Text({ Text = GameConfig.GameName, Font = UI.F.Title, Size = 40, Position = UDim2.fromOffset(40, 28), Box = UDim2.fromOffset(500, 46), Parent = root })
	UI.Text({ Text = "SALA DE ESPERA · " .. GameConfig.ModeName, Font = UI.F.Bold, Size = 14, TextColor3 = UI.Accent, Position = UDim2.fromOffset(42, 74), Box = UDim2.fromOffset(500, 18), Parent = root })
	refs.doubleXP = UI.Text({ Text = "⚡ FIN DE SEMANA: DOBLE XP", Font = UI.F.Title, Size = 15, TextColor3 = C.Gold, Position = UDim2.fromOffset(360, 74), Box = UDim2.fromOffset(300, 18), Visible = false, Parent = root })
	-- información
	local info = UI.Panel({ Size = UDim2.fromOffset(360, 150), Position = UDim2.fromOffset(40, 110), Parent = root })
	UI.Pad(14).Parent = info
	UI.List(nil, 4).Parent = info
	refs.count = UI.Text({ Text = "", Font = UI.F.Title, Size = 18, LayoutOrder = 1, Parent = info })
	refs.status = UI.Text({ Text = "", Font = UI.F.Bold, Size = 15, TextColor3 = UI.Accent, LayoutOrder = 2, Parent = info })
	refs.timer = UI.Text({ Text = "", Font = UI.F.Bold, Size = 15, LayoutOrder = 3, Parent = info })
	refs.map = UI.Text({ Text = "", Font = UI.F.Bold, Size = 15, LayoutOrder = 4, Parent = info })
	refs.mode = UI.Text({ Text = "", Font = UI.F.Bold, Size = 15, LayoutOrder = 5, Parent = info })
	refs.spinner = UI.New("Frame", { Size = UDim2.fromOffset(18, 18), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0), BackgroundTransparency = 1, Parent = info }, { UI.New("UIStroke", { Color = UI.Accent, Thickness = 2 }), UI.Corner(3) })
	-- lista de jugadores
	local plist = UI.Panel({ Size = UDim2.fromOffset(360, 330), Position = UDim2.fromOffset(40, 270), Parent = root })
	UI.Pad(12).Parent = plist
	UI.Text({ Text = "PARTICIPANTES", Font = UI.F.Title, Size = 14, TextColor3 = C.Dim, Box = UDim2.new(1, 0, 0, 18), Parent = plist })
	refs.players = UI.New("Frame", { Size = UDim2.new(1, 0, 1, -24), Position = UDim2.fromOffset(0, 24), BackgroundTransparency = 1, Parent = plist }, { UI.List(nil, 4) })
	-- votación
	local vote = UI.New("Frame", { Size = UDim2.new(1, -470, 0, 250), Position = UDim2.fromOffset(430, 110), BackgroundTransparency = 1, Parent = root })
	UI.Text({ Text = "VOTA EL MAPA", Font = UI.F.Title, Size = 18, Box = UDim2.new(1, 0, 0, 24), Parent = vote })
	local cards = UI.New("Frame", { Size = UDim2.new(1, 0, 1, -82), Position = UDim2.fromOffset(0, 30), BackgroundTransparency = 1, Parent = vote }, { UI.List(Enum.FillDirection.Horizontal, 8) })
	for i, m in MapConfig.List do
		mapCard(cards, m, i)
	end
	-- voto de modo (escaleras de armas definidas como datos en Ladders)
	local modes = UI.New("Frame", { Size = UDim2.new(1, 0, 0, 44), Position = UDim2.new(0, 0, 1, -44), BackgroundTransparency = 1, Parent = vote }, { UI.List(Enum.FillDirection.Horizontal, 8) })
	refs.modeBtns = {}
	for i, md in Ladders.Modes do
		local b = UI.Button({ Text = md.Name, Style = "secondary", TextSize = 13, Size = UDim2.new(1 / #Ladders.Modes, -6, 1, 0), LayoutOrder = i, Parent = modes, OnClick = function()
			State.Request("VoteMode", md.Id)
		end })
		local st = UI.New("UIStroke", { Color = UI.Accent, Thickness = 2, Transparency = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = b })
		refs.modeBtns[md.Id] = { btn = b, stroke = st, name = md.Name }
	end
	refs.vote = vote
	-- grupo
	local party = UI.Panel({ Size = UDim2.new(1, -470, 0, 200), Position = UDim2.fromOffset(430, 372), Parent = root })
	UI.Pad(12).Parent = party
	UI.Text({ Text = "GRUPO (máx. " .. GameConfig.MaxPartySize .. ")", Font = UI.F.Title, Size = 14, TextColor3 = C.Dim, Box = UDim2.new(1, 0, 0, 18), Parent = party })
	refs.party = UI.New("Frame", { Size = UDim2.new(1, 0, 1, -24), Position = UDim2.fromOffset(0, 24), BackgroundTransparency = 1, Parent = party })
	-- botones
	local bar = UI.New("Frame", { Size = UDim2.new(1, -80, 0, 50), AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 40, 1, -24), BackgroundTransparency = 1, Parent = root }, { UI.List(Enum.FillDirection.Horizontal, 10) })
	refs.queueBtn = UI.Button({ Text = "BUSCAR PARTIDA", Size = UDim2.fromOffset(240, 48), LayoutOrder = 1, Parent = bar, OnClick = function()
		if State.Match.inQueue or State.Match.inNext then
			State.Request("LeaveQueue")
		else
			State.Request("Queue")
		end
	end })
	refs.specBtn = UI.Button({ Text = "VER PARTIDA EN CURSO", Style = "secondary", Size = UDim2.fromOffset(240, 48), LayoutOrder = 2, Parent = bar, OnClick = function()
		if Lobby.OnSpectate then
			Lobby.OnSpectate()
		end
	end })
	UI.Button({ Text = "VOLVER AL MENÚ", Style = "ghost", Size = UDim2.fromOffset(200, 48), LayoutOrder = 3, Parent = bar, OnClick = function()
		if State.Match.inQueue or State.Match.inNext then
			State.Request("LeaveQueue")
		end
		if Lobby.OnLeave then
			Lobby.OnLeave()
		end
	end })
	-- cuenta regresiva y carga
	refs.cd = UI.Text({ Text = "", Font = UI.F.Title, Size = 180, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Box = UDim2.fromOffset(1100, 220), TextTransparency = 1, TextStrokeTransparency = 0.4, Parent = sg })
	refs.cdScale = UI.New("UIScale", { Parent = refs.cd })
	refs.cdSub = UI.Text({ Text = "", Font = UI.F.Bold, Size = 18, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.66), Box = UDim2.fromOffset(700, 24), TextTransparency = 1, Parent = sg })
end

local function buildLoading()
	local ls = UI.Screen("LoadingScreen", 60)
	ls.Enabled = false
	refs.loading = ls
	local bg = UI.New("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(6, 8, 10), Parent = ls })
	refs.loadVP = UI.New("ViewportFrame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Ambient = Color3.fromRGB(150, 150, 160), LightDirection = Vector3.new(-1, -2, -1), Parent = bg })
	UI.New("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, Parent = bg }, { UI.New("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.8), NumberSequenceKeypoint.new(0.6, 0.6), NumberSequenceKeypoint.new(1, 0) }) }) })
	refs.loadName = UI.Text({ Text = "", Font = UI.F.Title, Size = 54, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 60, 1, -170), Box = UDim2.fromOffset(900, 60), Parent = bg })
	refs.loadSub = UI.Text({ Text = "", Font = UI.F.Bold, Size = 16, TextColor3 = UI.Accent, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 62, 1, -146), Box = UDim2.fromOffset(900, 20), Parent = bg })
	refs.loadDesc = UI.Text({ Text = "", Size = 15, TextColor3 = C.Dim, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 62, 1, -104), Box = UDim2.fromOffset(700, 40), Parent = bg })
	refs.loadTip = UI.Text({ Text = "", Size = 14, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 62, 1, -70), Box = UDim2.fromOffset(900, 20), Parent = bg })
	refs.loadStatus = UI.Text({ Text = "", Font = UI.F.Bold, Size = 13, TextColor3 = C.Dim, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -60, 1, -46), Box = UDim2.fromOffset(500, 18), TextXAlignment = Enum.TextXAlignment.Right, Parent = bg })
	local _, setBar = UI.Bar(bg, UDim2.new(1, -120, 0, 6), UDim2.new(0, 60, 1, -34))
	refs.setLoad = setBar
	-- presentación
	refs.introTitle = UI.Text({ Text = GameConfig.GameName, Font = UI.F.Title, Size = 110, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.42), Box = UDim2.fromOffset(1000, 130), TextTransparency = 1, TextStrokeTransparency = 1, Parent = ls })
	refs.introSub = UI.Text({ Text = GameConfig.ModeName, Font = UI.F.Bold, Size = 26, TextColor3 = UI.Accent, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.53), Box = UDim2.fromOffset(1000, 32), TextTransparency = 1, Parent = ls })
	refs.introMap = UI.Text({ Text = "", Font = UI.F.Medium, Size = 18, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.6), Box = UDim2.fromOffset(1000, 24), TextTransparency = 1, Parent = ls })
	-- cuenta 3-2-1-INICIAR dentro del mapa (fase Intro, jugadores ya colocados y congelados)
	refs.goNum = UI.Text({ Text = "", Font = UI.F.Title, Size = 200, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.45), Box = UDim2.fromOffset(1200, 240), TextTransparency = 1, TextStrokeTransparency = 1, Parent = ls })
	refs.goScale = UI.New("UIScale", { Parent = refs.goNum })
	refs.goSub = UI.Text({ Text = "", Font = UI.F.Bold, Size = 24, TextColor3 = UI.Accent, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.6), Box = UDim2.fromOffset(1000, 30), TextTransparency = 1, Parent = ls })
	refs.loadBg = bg
end

------------------------------------------------------------------ actualización
local function updatePlayers(list: { any })
	UI.Clear(refs.players)
	local now = {}
	for i, q in list do
		now[q.id] = true
		local row = UI.New("Frame", { Size = UDim2.new(1, 0, 0, 26), BackgroundColor3 = if q.id == player.UserId then UI.Accent else C.Panel2, BackgroundTransparency = if q.id == player.UserId then 0.6 else 0, LayoutOrder = i, Parent = refs.players }, { UI.Corner(4) })
		UI.Text({ Text = string.format("%d.  %s", i, q.name), Font = UI.F.Bold, Size = 14, Position = UDim2.fromOffset(8, 0), Box = UDim2.new(1, -16, 1, 0), Parent = row })
		if not shownNames[q.id] then
			row.Position = UDim2.fromOffset(-40, 0)
			row.BackgroundTransparency = 1
			UI.Tween(row, 0.35, { BackgroundTransparency = if q.id == player.UserId then 0.6 else 0 })
		end
	end
	for id in shownNames do
		if not now[id] then
			shownNames[id] = nil
		end
	end
	for id in now do
		shownNames[id] = true
	end
	for i = #list + 1, GameConfig.MaxPlayers do
		local row = UI.New("Frame", { Size = UDim2.new(1, 0, 0, 26), BackgroundTransparency = 1, LayoutOrder = i, Parent = refs.players })
		UI.Text({ Text = string.format("%d.  — libre —", i), Size = 13, TextColor3 = C.Line, Position = UDim2.fromOffset(8, 0), Box = UDim2.new(1, -16, 1, 0), Parent = row })
	end
end

local function updateParty(pv: any)
	local f = refs.party
	UI.Clear(f)
	local col = UI.New("Frame", { Size = UDim2.fromScale(0.5, 1), BackgroundTransparency = 1, Parent = f }, { UI.List(nil, 4) })
	local col2 = UI.New("Frame", { Size = UDim2.fromScale(0.5, 1), Position = UDim2.fromScale(0.5, 0), BackgroundTransparency = 1, Parent = f }, { UI.List(nil, 4) })
	if pv.id then
		for i, m in pv.members do
			UI.Text({ Text = (if m.leader then "♛ " else "• ") .. m.name .. (if m.leader then "  (líder)" else ""), Font = UI.F.Bold, Size = 13, LayoutOrder = i, Parent = col })
		end
		UI.Button({ Text = "ABANDONAR GRUPO", Style = "ghost", Size = UDim2.fromOffset(170, 28), TextSize = 11, LayoutOrder = 20, Parent = col, OnClick = function()
			State.Request("PartyLeave")
		end })
		if pv.leader then
			local n = 0
			for _, p in Players:GetPlayers() do
				local inParty = false
				for _, m in pv.members do
					if m.id == p.UserId then
						inParty = true
					end
				end
				if p ~= player and not inParty and n < 4 then
					n += 1
					UI.Button({ Text = "INVITAR A " .. p.DisplayName, Style = "secondary", Size = UDim2.new(1, -6, 0, 26), TextSize = 11, LayoutOrder = n, Parent = col2, OnClick = function()
						State.Request("PartyInvite", p.UserId)
					end })
				end
			end
		end
	else
		UI.Text({ Text = "Juega con amigos en la misma partida.", Size = 13, TextColor3 = C.Dim, LayoutOrder = 1, Parent = col })
		UI.Button({ Text = "CREAR GRUPO", Style = "secondary", Size = UDim2.fromOffset(170, 30), TextSize = 12, LayoutOrder = 2, Parent = col, OnClick = function()
			State.Request("PartyCreate")
		end })
	end
	UI.Button({ Text = "INVITAR AMIGOS A ESTE SERVIDOR", Style = "secondary", Size = UDim2.fromOffset(220, 28), TextSize = 11, LayoutOrder = 21, Parent = col, OnClick = function()
		local ok, can = pcall(function()
			return SocialService:CanSendGameInviteAsync(player)
		end)
		if ok and can then
			SocialService:PromptGameInvite(player)
		end
	end })
	for i, inv in pv.invites or {} do
		local row = UI.New("Frame", { Size = UDim2.new(1, -6, 0, 28), BackgroundTransparency = 1, LayoutOrder = 10 + i, Parent = col2 })
		UI.Text({ Text = inv.from .. " te invita", Size = 12, Box = UDim2.new(0.5, 0, 1, 0), Parent = row })
		UI.Button({ Text = "✔", Size = UDim2.fromOffset(40, 26), Position = UDim2.new(0.5, 0, 0, 0), TextSize = 12, Parent = row, OnClick = function()
			State.Request("PartyAccept", inv.id)
		end })
		UI.Button({ Text = "✕", Style = "ghost", Size = UDim2.fromOffset(40, 26), Position = UDim2.new(0.5, 46, 0, 0), TextSize = 12, Parent = row, OnClick = function()
			State.Request("PartyDecline", inv.id)
		end })
	end
end

local function updateMatch(m: any)
	local inMatch = m.phase ~= "Waiting" and m.phase ~= "Countdown"
	local count = #m.queue
	if count ~= lastCount and lastCount >= 0 and count > lastCount then
		Audio.Play("UiJoin")
	end
	lastCount = count
	refs.count.Text = string.format("JUGADORES CONECTADOS: %d/%d", if inMatch then #m.participants else count, m.max)
	local status
	if inMatch then
		status = "PARTIDA EN CURSO" .. (if m.inNext then " · " .. UIConfig.Messages.NextMatch else "")
	elseif m.phase == "Countdown" then
		status = UIConfig.Messages.Preparing
	elseif count >= m.max then
		status = UIConfig.Messages.Full
	elseif count < m.min then
		status = UIConfig.Messages.WaitingPlayers .. " (mín. " .. m.min .. ")"
	else
		status = UIConfig.Messages.WaitingPlayers
	end
	refs.status.Text = "ESTADO: " .. status
	local info = MapConfig.ById[m.mapId or ""]
	refs.map.Text = "MAPA: " .. (if info then info.Name else "POR DETERMINAR")
	refs.queueBtn:SetAttribute("Text", if m.inQueue or m.inNext then "CANCELAR BÚSQUEDA" else "BUSCAR PARTIDA")
	refs.specBtn.Visible = inMatch
	updatePlayers(if inMatch then m.participants else m.queue)
	for id, c in refs.cards do
		local v = (m.votes or {})[id] or 0
		c.votes.Text = v .. (if v == 1 then " VOTO" else " VOTOS") .. (if m.myVote == id then "  ·  TU VOTO" else "")
		c.stroke.Transparency = if m.myVote == id then 0 else 1
	end
	for id, mb in refs.modeBtns do
		local v = (m.modeVotes or {})[id] or 0
		mb.btn:SetAttribute("Text", mb.name .. (if v > 0 then " · " .. v else ""))
		mb.stroke.Transparency = if m.myModeVote == id then 0 else 1
	end
	local modeInfo = Ladders.ById[m.mode or ""]
	refs.mode.Text = if inMatch and modeInfo then "MODO: " .. modeInfo.Name else "MODO: VOTA ABAJO (CLÁSICO SI NADIE VOTA)"
	refs.doubleXP.Visible = m.doubleXP == true
	refs.vote.Visible = not inMatch
	updateParty(m.party or {})
end

------------------------------------------------------------------ cuenta regresiva
local function countdownStep()
	local m = State.Match
	if m.phase ~= "Countdown" then
		if countdownActive then
			countdownActive = false
			Effects.SetSaturation(1, 0.6)
			UI.Tween(refs.cd, 0.3, { TextTransparency = 1 })
			UI.Tween(refs.cdSub, 0.3, { TextTransparency = 1 })
		end
		return
	end
	countdownActive = true
	local left = math.max(0, m.phaseEndsAt - State.Now())
	local n = math.ceil(left)
	-- blanco y negro hasta el 6; a partir del 5 vuelve el color progresivamente
	local sat = if left > GameConfig.ColorReturnAt then 0 else math.clamp(1 - (left - 1) / (GameConfig.ColorReturnAt - 1), 0, 1)
	Effects.SetSaturation(sat, 0.2)
	if n ~= lastTick and n > 0 then
		lastTick = n
		-- en la sala solo se avisa; la cuenta 3-2-1-INICIAR con sonido ocurre ya dentro del mapa
		refs.cd.Text = "PARTIDA ENCONTRADA"
		refs.cd.TextSize = 64
		refs.cd.TextTransparency = 0
		refs.cd.TextColor3 = Color3.new(1, 1, 1)
		if n == GameConfig.Countdown then
			refs.cdScale.Scale = 1.3
			UI.Tween(refs.cdScale, 0.5, { Scale = 1 }, Enum.EasingStyle.Back)
			Audio.Play("UiJoin")
		end
		refs.cdSub.Text = string.format("ENTRANDO AL MAPA EN %d", n)
		refs.cdSub.TextTransparency = 0
	end
end

------------------------------------------------------------------ carga real del mapa
function Lobby.RunLoading()
	local m = State.Match
	local info = MapConfig.ById[m.mapId or ""]
	local ls = refs.loading
	ls.Enabled = true
	refs.loadBg.BackgroundTransparency = 0
	refs.loadName.Text = if info then info.Name else "CARGANDO"
	refs.loadSub.Text = if info then info.Subtitle else ""
	refs.loadDesc.Text = if info then info.Desc else ""
	refs.loadTip.Text = if info then ("CONSEJO: " .. info.Tips[math.random(1, #info.Tips)]) else ""
	refs.setLoad(0)
	refs.loadVP:ClearAllChildren()
	local previews = Root:WaitForChild("Assets"):FindFirstChild("MapPreviews")
	local tmpl = previews and info and previews:FindFirstChild(info.Id) :: Model?
	if tmpl then
		local pm = tmpl:Clone()
		pm.Parent = refs.loadVP
		local cam = Instance.new("Camera")
		cam.FieldOfView = 35
		cam.Parent = refs.loadVP
		refs.loadVP.CurrentCamera = cam
		local cf, size = pm:GetBoundingBox()
		local r = math.max(size.X, size.Z) * 0.9
		task.spawn(function()
			local a = 0
			while ls.Enabled and refs.loadVP.Parent do
				a += 0.003
				cam.CFrame = CFrame.lookAt(cf.Position + Vector3.new(math.cos(a) * r, r * 0.45, math.sin(a) * r), cf.Position)
				task.wait(1 / 30)
			end
		end)
	end
	Audio.Music("MusLobby")
	task.spawn(function()
		-- 1) esperar a que el mapa se replique: progreso = piezas recibidas / piezas del mapa
		refs.loadStatus.Text = "Recibiendo el escenario..."
		local t0 = os.clock()
		local model: Model? = nil
		while os.clock() - t0 < GameConfig.MapLoadTimeout do
			local am = workspace:FindFirstChild("ActiveMap")
			model = am and am:FindFirstChild(m.mapId or "") :: Model?
			if model then
				local total = (model:GetAttribute("PartCount") :: number?) or 1
				local have = #model:GetDescendants()
				refs.setLoad(0.8 * math.clamp(have / total, 0, 1))
				if have >= total then
					break
				end
			end
			task.wait(0.1)
		end
		-- 2) comprobar puntos de aparición y preparar efectos/sonidos
		refs.loadStatus.Text = "Preparando sonidos y efectos..."
		refs.setLoad(0.9)
		if info then
			Audio.PreloadList()
		end
		task.wait(0.2)
		refs.setLoad(1)
		refs.loadStatus.Text = "Esperando al resto de jugadores..."
		State.Request("Ready")
	end)
end

function Lobby.RunIntro()
	local m = State.Match
	local info = MapConfig.ById[m.mapId or ""]
	local ls = refs.loading
	ls.Enabled = true
	UI.Tween(refs.loadBg, 0.6, { BackgroundTransparency = 1 })
	for _, d in refs.loadBg:GetDescendants() do
		if d:IsA("TextLabel") then
			UI.Tween(d, 0.4, { TextTransparency = 1 })
		elseif d:IsA("Frame") then
			UI.Tween(d, 0.4, { BackgroundTransparency = 1 })
		elseif d:IsA("ViewportFrame") then
			UI.Tween(d, 0.4, { ImageTransparency = 1 })
		end
	end
	refs.introMap.Text = if info then (info.Name .. "  ·  " .. info.Subtitle) else ""
	local sc = refs.introTitle:FindFirstChildOfClass("UIScale") or UI.New("UIScale", { Parent = refs.introTitle })
	sc.Scale = 2.2
	refs.introTitle.TextTransparency = 1
	Audio.Play("Intro")
	task.delay(0.6, function()
		UI.Tween(refs.introTitle, 0.35, { TextTransparency = 0, TextStrokeTransparency = 0.5 })
		UI.Tween(sc, 0.45, { Scale = 1 }, Enum.EasingStyle.Back)
	end)
	task.delay(1.1, function()
		UI.Tween(refs.introSub, 0.4, { TextTransparency = 0 })
		UI.Tween(refs.introMap, 0.4, { TextTransparency = 0 })
	end)
	task.delay(GameConfig.IntroFlyover - 0.6, function()
		for _, t in { refs.introTitle, refs.introSub, refs.introMap } do
			UI.Tween(t, 0.5, { TextTransparency = 1, TextStrokeTransparency = 1 })
		end
	end)
	-- cuenta 3-2-1-INICIAR: ya estamos en el mapa, en primera persona y congelados
	goShowing = true
	task.spawn(function()
		local last = -1
		local function pop(text: string, color: Color3, sub: string)
			refs.goNum.Text = text
			refs.goNum.TextColor3 = color
			refs.goNum.TextTransparency = 0
			refs.goNum.TextStrokeTransparency = 0.35
			refs.goScale.Scale = 1.8
			UI.Tween(refs.goScale, 0.45, { Scale = 1 }, Enum.EasingStyle.Back)
			refs.goSub.Text = sub
			refs.goSub.TextTransparency = 0
			task.delay(0.7, function()
				if refs.goNum.Text == text then
					UI.Tween(refs.goNum, 0.25, { TextTransparency = 1, TextStrokeTransparency = 1 })
				end
			end)
		end
		while State.Match.phase == "Intro" do
			local left = (State.Match.phaseEndsAt or 0) - State.Now()
			local n = math.ceil(left)
			if n <= 3 and n >= 1 and n ~= last then
				last = n
				pop(tostring(n), if n == 1 then UI.Accent else Color3.new(1, 1, 1), "PREPÁRATE")
				Audio.Play("CdTick", 1 + (3 - n) * 0.06)
			end
			task.wait(0.03)
		end
		if State.Match.phase == "Playing" then
			pop("¡INICIAR!", UI.Accent, GameConfig.ModeName)
			Audio.Play("CdFinal")
			Audio.Play("MatchStart")
			task.wait(1.1)
			UI.Tween(refs.goSub, 0.3, { TextTransparency = 1 })
			task.wait(0.3)
		end
		goShowing = false
		refs.goNum.TextTransparency = 1
		refs.goSub.TextTransparency = 1
		ls.Enabled = false
		refs.loadVP:ClearAllChildren() -- libera la copia del mapa (miles de instancias)
		-- restaurar opacidades para la próxima carga
		refs.loadBg.BackgroundTransparency = 0
		for _, d in refs.loadBg:GetDescendants() do
			if d:IsA("TextLabel") then
				d.TextTransparency = 0
			elseif d:IsA("ViewportFrame") then
				d.ImageTransparency = 0
			end
		end
	end)
end

function Lobby.Show(v: boolean)
	sg.Enabled = v
	if v then
		Audio.Music("MusLobby")
		updateMatch(State.Match)
	end
end

function Lobby.HideLoading()
	if not goShowing then
		refs.loading.Enabled = false
		refs.loadVP:ClearAllChildren()
	end
end

function Lobby.Start()
	build()
	buildLoading()
	State.MatchChanged:Connect(function(m)
		if sg.Enabled then
			updateMatch(m)
		end
	end)
	State.GameEvent:Connect(function(e)
		if e.k == "Cancelled" then
			Audio.Play("UiError")
			refs.cdSub.Text = e.text
			refs.cdSub.TextTransparency = 0
			task.delay(3, function()
				UI.Tween(refs.cdSub, 0.4, { TextTransparency = 1 })
			end)
		end
	end)
	local acc = 0
	RunService.RenderStepped:Connect(function(dt)
		if not sg.Enabled then
			if countdownActive then
				countdownStep()
			end
			return
		end
		countdownStep()
		acc += dt
		refs.spinner.Rotation += dt * 180
		if acc < 0.2 then
			return
		end
		acc = 0
		local m = State.Match
		if m.phase == "Countdown" then
			refs.timer.Text = "INICIO EN: " .. Rules.FormatTime(m.phaseEndsAt - State.Now())
		elseif m.phase == "Waiting" and (m.waitEndsAt or 0) > 0 then
			refs.timer.Text = "TIEMPO DE ESPERA: " .. Rules.FormatTime(m.waitEndsAt - State.Now())
		elseif m.phase == "Playing" then
			refs.timer.Text = "TERMINA EN: " .. Rules.FormatTime((m.matchEndsAt or 0) - State.Now())
		else
			refs.timer.Text = "TIEMPO DE ESPERA: --:--"
		end
	end)
end

return Lobby
