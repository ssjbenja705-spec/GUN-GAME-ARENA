-- Main (ClientMain): arranca los controladores del cliente y coordina el recorrido completo:
-- presentación → menú → sala de espera → cuenta regresiva → carga → presentación → combate →
-- victoria → resultados → sala/menú. También el modo espectador, el marcador y la pausa.
-- Ubicación: StarterPlayer.StarterPlayerScripts.GunGameClient.Main (LocalScript)

local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("GunGame"):WaitForChild("Shared")
local MapConfig = require(Shared.MapConfig)

local here = script.Parent
local State = require(here.State)
local Chars = require(here.Chars)
local UI = require(here.UIKit)
local Audio = require(here.AudioController)
local Effects = require(here.EffectsController)
local Ambience = require(here.AmbienceController)
local Soundscape = require(here.SoundscapeController)
local Cam = require(here.CameraController)
local Input = require(here.InputController)
local Weapon = require(here.WeaponController)
local HUD = require(here.HUD)
local Reticle = require(here.ReticleController)
local Menu = require(here.MenuScreens)
local Lobby = require(here.LobbyScreen)
local MS = require(here.MatchScreens)
local Intro = require(here.IntroScene)

local player = Players.LocalPlayer

-- anuncios importantes también en el chat (mensaje de sistema local; sin enviar nada al servidor)
local TextChatService = game:GetService("TextChatService")
local function chatAnnounce(text: string)
	pcall(function()
		local ch = TextChatService:FindFirstChild("TextChannels")
		local general = ch and ch:FindFirstChild("RBXGeneral") :: TextChannel?
		if general then
			general:DisplaySystemMessage('<font color="#F5C542"><b>[GUN GAME]</b></font> ' .. text)
		end
	end)
end

-- interfaz nativa que no se usa en este modo
for _, t in { Enum.CoreGuiType.PlayerList, Enum.CoreGuiType.Health, Enum.CoreGuiType.Backpack, Enum.CoreGuiType.EmotesMenu } do
	pcall(function()
		StarterGui:SetCoreGuiEnabled(t, false)
	end)
end
task.spawn(function()
	for _ = 1, 10 do
		if pcall(function()
			StarterGui:SetCore("ResetButtonCallback", false)
		end) then
			break
		end
		task.wait(1)
	end
end)

State.Start()
Audio.Start()
UI.Sound = function(k)
	Audio.Play(k)
end
UI.Start()
Effects.Cam = Cam
Effects.Start()
Ambience.Start()
Soundscape.Start()
Cam.Start()
Input.Start()
Weapon.Start()
HUD.Start()
Reticle.Start()
Menu.Start()
Lobby.Start()
MS.Start()

-- líder: un único Highlight dorado reutilizado (solo contorno, no se ve a través de paredes)
local WeaponConfig = require(Shared.WeaponConfig)
local GameConfig = require(Shared.GameConfig)
local UserInputService = game:GetService("UserInputService")
local leaderHL = Instance.new("Highlight")
leaderHL.Name = "GGLeader"
leaderHL.FillTransparency = 1
leaderHL.OutlineColor = Color3.fromRGB(245, 197, 66)
leaderHL.OutlineTransparency = 0.1
leaderHL.DepthMode = Enum.HighlightDepthMode.Occluded
leaderHL.Enabled = false
leaderHL.Parent = workspace.CurrentCamera
task.spawn(function()
	while true do
		task.wait(0.5)
		local rows = State.Board or {}
		local top, second = rows[1], rows[2]
		local char = nil
		if State.Match.phase == "Playing" and top and top.Level > 1 and (not second or second.Level < top.Level) and top.UserId ~= player.UserId then
			char = Chars.ByUserId(top.UserId)
		end
		if leaderHL.Parent ~= workspace.CurrentCamera then
			leaderHL.Parent = workspace.CurrentCamera
		end
		leaderHL.Adornee = char
		leaderHL.Enabled = char ~= nil
	end
end)

-- cuchillo (último nivel): doble salto. Un salto extra en el aire; se recarga al tocar suelo.
local airJumpUsed = false
UserInputService.JumpRequest:Connect(function()
	local row = State.MyRow()
	local total = State.Match.levels or WeaponConfig.Count()
	if not row or row.Level < total or State.Match.phase ~= "Playing" then
		return
	end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hum or not hrp or hum.Health <= 0 then
		return
	end
	local st = hum:GetState()
	if st == Enum.HumanoidStateType.Freefall and not airJumpUsed then
		airJumpUsed = true
		local v = hrp.AssemblyLinearVelocity
		hrp.AssemblyLinearVelocity = Vector3.new(v.X, GameConfig.GoldenDoubleJump, v.Z)
	end
end)
task.spawn(function()
	while true do
		task.wait(0.1)
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hum and hum.FloorMaterial ~= Enum.Material.Air then
			airJumpUsed = false
		end
	end
end)

local view = "Splash" -- Splash | Menu | Lobby | Match | Spectate
local spectateIndex = 1

local function amParticipant(): boolean
	local m = State.Match
	if not m.participant then
		return false
	end
	for _, p in m.participants or {} do
		if p.id == player.UserId then
			return true
		end
	end
	return false
end

local function setView(v: string)
	view = v
	Menu.Show(v == "Menu")
	Lobby.Show(v == "Lobby")
	MS.Spectator(v == "Spectate")
	if v == "Menu" or v == "Lobby" then
		HUD.Show(false)
		Input.SetEnabled(false)
		Weapon.Activate(false)
		Cam.SetMode("Menu")
		Effects.SetSaturation(if v == "Menu" then 0.45 else 0.7, 0.6)
		Effects.SetBlur(if v == "Lobby" then 8 else 0, 0.6)
		Audio.Ambient(nil)
	elseif v == "Spectate" then
		Effects.SetBlur(0, 0.3)
		HUD.Show(false)
		Cam.SetMode("Spectate")
	elseif v == "Match" then
		Effects.SetBlur(0, 0.3)
	end
end

local function spectate(step: number)
	local list = State.Board
	if #list == 0 then
		return
	end
	spectateIndex = ((spectateIndex - 1 + step) % #list) + 1
	local row = list[spectateIndex]
	local target = Chars.Follow(row.UserId)
	Cam.SpectateTarget = target
	MS.Spectator(true, row.Name, row.Level, row.Pos)
end

Menu.OnPlay = function()
	setView("Lobby")
	if not (State.Match.inQueue or State.Match.inNext) then
		State.Request("Queue")
	end
end
Lobby.OnLeave = function()
	setView("Menu")
end
Lobby.OnSpectate = function()
	setView("Spectate")
	spectate(0)
end
MS.OnSpectateNext = spectate
MS.OnLeaveSpectate = function()
	setView("Lobby")
end
MS.OnPlayAgain = function()
	MS.HideResults()
	setView("Lobby")
end
MS.OnMenu = function()
	MS.HideResults()
	if State.Match.inQueue or State.Match.inNext then
		State.Request("LeaveQueue")
	end
	setView("Menu")
end

-- fases del servidor
State.PhaseChanged:Connect(function(phase, old)
	local mine = amParticipant()
	if phase == "Countdown" then
		if State.Match.inQueue and view ~= "Lobby" then
			setView("Lobby")
		end
	elseif phase == "Loading" then
		if mine then
			setView("Match")
			Menu.Show(false)
			Lobby.Show(false)
			Effects.SetSaturation(1, 0.3)
			Lobby.RunLoading()
		end
	elseif phase == "Intro" then
		if mine then
			Cam.SetMode("Intro")
			Lobby.RunIntro()
		end
	elseif phase == "Playing" then
		if mine then
			setView("Match")
			Lobby.HideLoading()
			Cam.SetMode("FPS")
			Input.SetEnabled(true)
			Weapon.Activate(true)
			HUD.Show(true)
			Audio.Music(nil)
			local info = MapConfig.ById[State.Match.mapId or ""]
			Audio.Ambient(if info then info.Ambient else nil)
		end
	elseif phase == "Victory" then
		Input.SetEnabled(false)
		Weapon.Activate(false)
		HUD.Show(false)
		MS.ToggleBoard(false)
		MS.TogglePause(false)
		if view == "Match" or view == "Spectate" then
			local w = State.Match.winner
			Cam.SpectateTarget = w and Chars.Follow(w.id)
			Cam.SetMode("Spectate")
			MS.Spectator(false)
		end
	elseif phase == "Waiting" and (old == "Results" or old == "Victory" or old == "Loading" or old == "Intro" or old == "Playing") then
		MS.HideResults()
		Lobby.HideLoading()
		Audio.Ambient(nil)
		if view == "Match" or view == "Spectate" or view == "Lobby" then
			setView(if State.Match.inQueue then "Lobby" else "Menu")
		end
	end
end)

State.GameEvent:Connect(function(e)
	local k = e.k
	if k == "Announce" then
		Audio.Announce(e.voice, e.text)
		if e.voice == "VoFirstBlood" then
			chatAnnounce(e.text)
		end
	elseif k == "Victory" then
		if not e.cancelled and e.name then
			chatAnnounce(if e.reason == "time" then e.name .. " gana la partida por clasificación" else e.name .. " completó todas las armas y gana la partida")
		end
		if view == "Match" or view == "Spectate" then
			if e.cancelled then
				MS.Victory(e)
			else
				-- cámara de la baja final: 2,5 s siguiendo al ganador antes de la pantalla de victoria
				MS.Notify("BAJA FINAL", e.name or "", 2, Color3.fromRGB(245, 197, 66))
				task.delay(2.5, function()
					if State.Match.phase == "Victory" and (view == "Match" or view == "Spectate") then
						MS.Victory(e)
					end
				end)
			end
		end
	elseif k == "Results" then
		if view == "Match" or view == "Spectate" or view == "Lobby" then
			MS.Results(e)
		end
	elseif k == "Died" then
		Weapon.Activate(false)
		Input.ReleaseAll()
		Cam.DeathFocus = e.byId and Chars.Follow(e.byId)
		if view == "Match" then
			Cam.SetMode("Death")
		end
	elseif k == "Spawned" then
		if view == "Match" and State.Match.phase == "Playing" then
			local char = player.Character or player.CharacterAdded:Wait()
			char:WaitForChild("HumanoidRootPart", 5)
			Cam.SetMode("FPS")
			Weapon.Activate(true)
			Input.SetEnabled(true)
		end
	elseif k == "MapChosen" then
		local info = MapConfig.ById[e.map]
		if info and view == "Lobby" then
			MS.Notify("MAPA ELEGIDO", info.Name .. " · " .. info.Subtitle, 2, info.Accent)
		end
	end
end)

Input.Action:Connect(function(name, began)
	if name == "Board" then
		if view == "Match" or view == "Spectate" then
			MS.ToggleBoard(began)
			Cam.UpdateMouse()
		end
	elseif name == "Pause" and began then
		if view == "Match" then
			MS.TogglePause()
			Input.ReleaseAll()
			Input.RefreshTouch()
			Cam.UpdateMouse()
		end
	end
end)

-- reconexión: si el servidor nos devuelve a una partida en curso, entrar directamente
State.MatchChanged:Connect(function(m)
	if view ~= "Match" and amParticipant() and (m.phase == "Playing") and player.Character then
		setView("Match")
		Cam.SetMode("FPS")
		Input.SetEnabled(true)
		Weapon.Activate(true)
		HUD.Show(true)
	end
end)

-- presentación inicial: escena cinematográfica con tu avatar mientras carga
Intro.Start()
Menu.Splash(function()
	Intro.ToMenu()
	setView("Menu")
	Audio.Music("MusMenu")
end)
