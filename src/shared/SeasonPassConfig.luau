--!strict
-- SeasonPassConfig: pase de temporada de 30 días con pista gratis y premium.
-- Solo cosméticos y créditos: nada da ventajas en combate. Sin cajas de azar ni ofertas con prisa.
-- La XP del pase es la misma XP de cuenta que se gana jugando.

export type Reward = { Credits: number?, Item: string? }

local Pass = {
	Season = "S1",
	Name = "TEMPORADA 1 · FRONTERA",
	Start = 1797120000, -- 13-12-2026 00:00 UTC
	Days = 30,
	Tiers = 30,
	TierXP = 1000,
	-- GamePass del pase premium. 0 = no está a la venta (no se crea ni se publica sin permiso del dueño).
	PremiumPassId = 0,
	Free = {} :: { [number]: Reward },
	Premium = {} :: { [number]: Reward },
}
Pass.End = Pass.Start + Pass.Days * 86400

local freeItems = { [10] = "EmbS1Brujula", [20] = "TitS1Explorador", [30] = "CardS1Frontera" }
local premItems = { [5] = "FrmS1Bronce", [15] = "EmbS1Halcon", [25] = "CamoS1Duna", [30] = "CardS1Oro" }
for t = 1, Pass.Tiers do
	if freeItems[t] then
		Pass.Free[t] = { Item = freeItems[t] }
	elseif t % 2 == 1 then
		Pass.Free[t] = { Credits = 30 }
	end
	Pass.Premium[t] = if premItems[t] then { Item = premItems[t] } else { Credits = 50 }
end

function Pass.Active(t: number): boolean
	return t >= Pass.Start and t < Pass.End
end

function Pass.TierFor(xp: number): number
	return math.clamp(math.floor(xp / Pass.TierXP), 0, Pass.Tiers)
end

return Pass
