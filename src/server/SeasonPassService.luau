--!strict
-- SeasonPassService: progreso y recompensas del pase de temporada. Todo se valida en el servidor.
-- El pase premium solo existe si SeasonPassConfig.PremiumPassId ~= 0 (hoy no está a la venta).

local MarketplaceService = game:GetService("MarketplaceService")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("GunGame"):WaitForChild("Shared")
local Config = require(Shared.SeasonPassConfig)
local Cosmetics = require(Shared.CosmeticsConfig)

local SeasonPass = {}
local ctx: any
local premiumCache: { [Player]: boolean } = {}

local function state(p: Player): any
	local d = ctx.PlayerData.Get(p)
	if not d then
		return nil
	end
	if type(d.Pass) ~= "table" or d.Pass.Season ~= Config.Season then
		d.Pass = { Season = Config.Season, XP = 0, Free = {}, Premium = {} }
		ctx.PlayerData.MarkDirty(p)
	end
	return d.Pass
end

function SeasonPass.IsPremium(p: Player): boolean
	if Config.PremiumPassId == 0 then
		return false
	end
	if premiumCache[p] == nil then
		local ok, owns = pcall(function()
			return MarketplaceService:UserOwnsGamePassAsync(p.UserId, Config.PremiumPassId)
		end)
		if not ok then
			return false -- sin cachear: se reintenta más tarde
		end
		premiumCache[p] = owns == true
	end
	return premiumCache[p] == true
end

function SeasonPass.AddXP(p: Player, amount: number)
	if not Config.Active(os.time()) or amount <= 0 then
		return
	end
	local s = state(p)
	if not s then
		return
	end
	local before = Config.TierFor(s.XP)
	s.XP += math.floor(amount)
	local after = Config.TierFor(s.XP)
	if after > before then
		ctx.Announcement.Notify(p, "Unlock", "PASE: NIVEL " .. after, "Tienes recompensas para reclamar en PASE.", 2)
	end
end

function SeasonPass.Claim(p: Player, tier: any, premium: any): (boolean, string)
	if type(tier) ~= "number" or tier ~= math.floor(tier) or tier < 1 or tier > Config.Tiers or type(premium) ~= "boolean" then
		return false, "Petición no válida"
	end
	if not ctx.PlayerData.IsLoaded(p) then
		return false, "Tus datos no están cargados"
	end
	local s = state(p)
	local d = ctx.PlayerData.Get(p)
	if Config.TierFor(s.XP) < tier then
		return false, "Aún no has llegado a ese nivel del pase"
	end
	if premium and not SeasonPass.IsPremium(p) then
		return false, "Pista premium no disponible"
	end
	local track = if premium then Config.Premium else Config.Free
	local claimed = if premium then s.Premium else s.Free
	local key = tostring(tier)
	local r = track[tier]
	if not r then
		return false, "Ese nivel no tiene recompensa"
	end
	if claimed[key] then
		return false, "Ya la reclamaste"
	end
	claimed[key] = true
	if r.Credits then
		d.Credits += r.Credits
		ctx.PlayerData.LogEconomy(p, true, r.Credits, "Gameplay", "Pass_" .. Config.Season .. "_" .. key)
	end
	if r.Item and Cosmetics.ById[r.Item] then
		d.Owned[r.Item] = true
	end
	ctx.PlayerData.MarkDirty(p)
	return true, if r.Item and Cosmetics.ById[r.Item] then "¡" .. Cosmetics.ById[r.Item].Name .. " desbloqueado!" else string.format("+%d créditos", r.Credits or 0)
end

function SeasonPass.View(p: Player): any
	local s = state(p)
	if not s then
		return nil
	end
	return {
		Season = Config.Season,
		XP = s.XP,
		Tier = Config.TierFor(s.XP),
		Free = s.Free,
		Premium = s.Premium,
		HasPremium = SeasonPass.IsPremium(p),
		PremiumForSale = Config.PremiumPassId ~= 0,
		Active = Config.Active(os.time()),
	}
end

function SeasonPass.Init(c: any)
	ctx = c
	game:GetService("Players").PlayerRemoving:Connect(function(p)
		premiumCache[p] = nil
	end)
end

return SeasonPass
