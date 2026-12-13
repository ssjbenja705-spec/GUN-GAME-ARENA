--!strict
-- FunnelService: embudos de Analytics para ver dónde se van los jugadores.
--   · Primera vez (LogOnboardingFunnelStepEvent): entró → apareció → primer disparo → primera baja →
--     arma 5 → terminó la partida → empezó otra. Se guarda el último paso en el perfil (Onboard) para
--     que cada paso se registre una sola vez por cuenta; los veteranos (con partidas) no cuentan.
--   · Cada partida (LogFunnelStepEvent "Partida", con un GUID por partida y jugador):
--     entró en cola → apareció → primera baja → arma 10 → último nivel → terminó.
--   · Bienvenida: 3 indicaciones al aparecer por primera vez.
-- Los bots no son instancias Player: se ignoran.

local AnalyticsService = game:GetService("AnalyticsService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("GunGame"):WaitForChild("Shared")
local WeaponConfig = require(Shared.WeaponConfig)

local Funnel = {}
local ctx: any

local ONBOARD = { "Entró", "Apareció", "Primer disparo", "Primera baja", "Arma 5", "Terminó la partida", "Empezó otra partida" }
local MATCH = { "Entró en cola", "Apareció", "Primera baja", "Arma 10", "Último nivel", "Terminó" }
Funnel.OnboardSteps = ONBOARD
Funnel.MatchSteps = MATCH

local session: { [Player]: { id: string, step: number } } = {}
local warned = false

local function isPlayer(p: any): boolean
	return typeof(p) == "Instance" and p:IsA("Player")
end

local function report(ok: boolean, err: any)
	if not ok and not warned then
		warned = true
		warn("[GunGame] Analytics:", err)
	end
end

local function onboard(p: Player, step: number): boolean
	if not ctx.PlayerData.IsLoaded(p) then
		return false
	end
	local d = ctx.PlayerData.Get(p)
	if (d.Onboard or 0) + 1 ~= step then
		return false
	end
	d.Onboard = step
	ctx.PlayerData.MarkDirty(p)
	report(pcall(function()
		AnalyticsService:LogOnboardingFunnelStepEvent(p, step, ONBOARD[step])
	end))
	return true
end

local function matchStep(p: Player, step: number)
	local s = session[p]
	if step == 1 then
		s = { id = HttpService:GenerateGUID(false), step = 0 }
		session[p] = s
	end
	if not s or step <= s.step then
		return
	end
	s.step = step
	local id = s.id
	report(pcall(function()
		AnalyticsService:LogFunnelStepEvent(p, "Partida", id, step, MATCH[step])
	end))
end

local function welcome(p: Player)
	local tips = {
		{ "BIENVENIDO A " .. "JUEGO DE ARMAS", "Cada baja te sube un nivel y cambia tu arma." },
		{ "CONSEJO", "La vida se regenera: si te dan, cúbrete un momento." },
		{ "OBJETIVO", "Gana con una baja con los cuchillos del último nivel. Termina tu primera partida: +300 XP y +100 créditos." },
	}
	for i, t in tips do
		task.delay((i - 1) * 5 + 1, function()
			if p.Parent then
				ctx.Announcement.Notify(p, "Unlock", t[1], t[2], 2)
			end
		end)
	end
end

function Funnel.Join(p: Player)
	local d = ctx.PlayerData.IsLoaded(p) and ctx.PlayerData.Get(p)
	if not d then
		return
	end
	if (d.Onboard or 0) == 0 and d.Stats.Matches > 0 then
		d.Onboard = #ONBOARD -- veterano: no entra en el embudo de primera vez
		ctx.PlayerData.MarkDirty(p)
		return
	end
	onboard(p, 1)
end

function Funnel.Queued(p: any)
	if not isPlayer(p) then
		return
	end
	onboard(p, 7)
	matchStep(p, 1)
end

function Funnel.Spawned(p: any)
	if not isPlayer(p) then
		return
	end
	if onboard(p, 2) then
		welcome(p)
	end
	matchStep(p, 2)
end

function Funnel.Fired(p: any)
	if isPlayer(p) then
		onboard(p, 3)
	end
end

function Funnel.Kill(p: any)
	if not isPlayer(p) then
		return
	end
	onboard(p, 4)
	matchStep(p, 3)
end

function Funnel.Level(p: any, lvl: number)
	if not isPlayer(p) then
		return
	end
	if lvl >= 5 then
		onboard(p, 5)
	end
	if lvl >= 10 then
		matchStep(p, 4)
	end
	if lvl >= WeaponConfig.Count() then
		matchStep(p, 5)
	end
end

function Funnel.Finished(p: any)
	if not isPlayer(p) then
		return
	end
	onboard(p, 6)
	matchStep(p, 6)
	session[p] = nil
end

function Funnel.Init(c: any)
	ctx = c
	Players.PlayerRemoving:Connect(function(p)
		session[p] = nil
	end)
end

return Funnel
