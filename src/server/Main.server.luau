--!strict
-- Main (ServerMain): arranca todos los sistemas del servidor en orden y enruta las acciones de menú.
-- Ubicación: ServerScriptService.GunGameServer.Main (Script)
-- Dependencias: todos los ModuleScripts hermanos + ReplicatedStorage.GunGame.Shared

local Players = game:GetService("Players")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("GunGame"):WaitForChild("Shared")
local Remotes = require(Shared.Remotes)
local Cosmetics = require(Shared.CosmeticsConfig)

Remotes.Init()
Players.CharacterAutoLoads = false

local here = script.Parent
local ctx = {
	AntiExploit = require(here.AntiExploitManager),
	PlayerData = require(here.PlayerDataManager),
	Map = require(here.MapService),
	Spawn = require(here.SpawnManager),
	Announcement = require(here.AnnouncementManager),
	Scoreboard = require(here.ScoreboardManager),
	Progression = require(here.ProgressionManager),
	Combat = require(here.CombatManager),
	Matchmaking = require(here.MatchmakingManager),
	Match = require(here.MatchManager),
	Challenges = require(here.ChallengeService),
	Store = require(here.StoreService),
	SeasonPass = require(here.SeasonPassService),
	Funnel = require(here.FunnelService),
	GlobalBoards = require(here.GlobalLeaderboardService),
	WeaponPack = require(here.WeaponPackLoader),
	Avatar = require(here.AvatarService),
	MenuAssets = require(here.MenuAssets),
	Bots = require(here.BotManager),
}

local order = { "WeaponPack", "Avatar", "MenuAssets", "AntiExploit", "PlayerData", "Map", "Spawn", "Announcement", "Scoreboard", "Progression", "Combat", "Bots", "Matchmaking", "Match", "Challenges", "Store", "SeasonPass", "Funnel", "GlobalBoards" }
for _, name in order do
	(ctx :: any)[name].Init(ctx)
end
for _, name in order do
	local m = (ctx :: any)[name]
	if m.Start then
		m.Start()
	end
end
ctx.Map.Unload() -- deja la iluminación del menú

-- Acciones de menú (Request)
Remotes.Event("Request").OnServerEvent:Connect(function(p: Player, action: any, arg: any, arg2: any)
	if type(action) ~= "string" or #action > 32 then
		ctx.AntiExploit.Strike(p, "request")
		return
	end
	if not ctx.AntiExploit.Allow(p, "request", 6, 12) then
		return
	end
	local ok, err = pcall(function()
		if ctx.Matchmaking.Handle(p, action, arg) then
			return
		end
		if action == "Ready" then
			ctx.Match.SetReady(p)
		elseif action == "Setting" then
			if type(arg) == "string" then
				ctx.PlayerData.SetSetting(p, arg, arg2)
			end
		elseif action == "Settings" then
			if type(arg) == "table" then
				local n = 0
				for k, v in arg do
					n += 1
					if n > 64 then
						break
					end
					if type(k) == "string" then
						ctx.PlayerData.SetSetting(p, k, v)
					end
				end
			end
		elseif (action == "Equip" or action == "Buy") and (require(Shared.GameConfig) :: any).CosmeticsEnabled ~= true then
			-- cosméticos desactivados: se ignora la petición (sin castigo, un cliente antiguo puede enviarla)
		elseif action == "Equip" then
			if type(arg) == "string" and ctx.PlayerData.Equip(p, arg) then
				ctx.PlayerData.Push(p)
				local it = Cosmetics.ById[arg]
				if it and (it.Type == "Camo" or it.Type == "Uniform") then
					ctx.Combat.RefreshCosmetics(p)
				end
			end
		elseif action == "Buy" then
			local bought, msg = ctx.Store.Buy(p, arg)
			ctx.Announcement.Event(p, { k = "Toast", text = msg, bad = not bought })
			ctx.PlayerData.Push(p)
		elseif action == "PassClaim" then
			local ok2, msg = ctx.SeasonPass.Claim(p, arg, arg2)
			ctx.Announcement.Event(p, { k = "Toast", text = msg, bad = not ok2 })
			ctx.PlayerData.Push(p)
		elseif action == "Prestige" then
			ctx.PlayerData.Prestige(p)
		elseif action == "RetryLoad" then
			ctx.PlayerData.Retry(p)
		elseif action == "Profile" then
			ctx.Challenges.Refresh(p)
			ctx.PlayerData.Push(p)
		elseif action == "Board" then
			ctx.Scoreboard.Send(p)
		else
			ctx.AntiExploit.Strike(p, "accion desconocida", 0.5)
		end
	end)
	if not ok then
		warn("[GunGame] Request", action, err)
	end
end)

-- Modo de prueba en solitario (SOLO en Studio): workspace:SetAttribute("GGSoloTest", true)
-- permite iniciar partidas con 1 jugador y esperas cortas. En el juego publicado no hace nada.
if game:GetService("RunService"):IsStudio() then
	local GameConfig = require(Shared.GameConfig)
	local function apply()
		if workspace:GetAttribute("GGSoloTest") then
			GameConfig.MinPlayers = 1
			GameConfig.QueueWait = 5
			GameConfig.IntroDuration = 4
			print("[GunGame] Modo de prueba en solitario activado")
		end
	end
	workspace:GetAttributeChangedSignal("GGSoloTest"):Connect(apply)
	apply()
end

print("[GunGame] Servidor listo")
