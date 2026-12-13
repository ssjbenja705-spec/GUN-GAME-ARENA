--!strict
-- StoreService: tienda cosmética (sin ventajas de combate, sin cajas de azar).
--  * Compra con créditos ganados jugando: precio visible, validado en el servidor.
--  * Paquetes de créditos con Robux: MarketplaceService.ProcessReceipt, con registro de recibos
--    para no entregar dos veces y respuesta PurchaseGranted solo tras guardar correctamente.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("GunGame"):WaitForChild("Shared")
local Cosmetics = require(Shared.CosmeticsConfig)

local Store = {}
local ctx: any

function Store.Buy(p: Player, id: any): (boolean, string)
	if type(id) ~= "string" then
		return false, "Artículo no válido"
	end
	local item = Cosmetics.ById[id]
	local d = ctx.PlayerData.Get(p)
	if not item or not d then
		return false, "Artículo no válido"
	end
	if not ctx.PlayerData.IsLoaded(p) then
		return false, "Tus datos no están cargados; inténtalo de nuevo"
	end
	if item.Unlock.Kind ~= "Store" then
		return false, "Este artículo se desbloquea jugando"
	end
	if ctx.PlayerData.Owns(p, id) then
		return false, "Ya lo tienes"
	end
	local price = item.Unlock.Value :: number
	if d.Credits < price then
		return false, "Créditos insuficientes"
	end
	d.Credits -= price
	d.Owned[id] = true
	ctx.PlayerData.LogEconomy(p, false, price, "Shop", id)
	ctx.PlayerData.MarkDirty(p)
	ctx.Announcement.Notify(p, "Unlock", "¡DESBLOQUEADO!", item.Name .. " ya es tuyo.", 2)
	return true, "Comprado"
end

local function packFor(productId: number): any
	for _, pack in Cosmetics.CreditPacks do
		if pack.ProductId ~= 0 and pack.ProductId == productId then
			return pack
		end
	end
	return nil
end

local function processReceipt(info: any): Enum.ProductPurchaseDecision
	local p = Players:GetPlayerByUserId(info.PlayerId)
	if not p or not ctx.PlayerData.IsLoaded(p) then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local d = ctx.PlayerData.Get(p)
	local rid = tostring(info.PurchaseId)
	if d.Receipts[rid] then
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	local pack = packFor(info.ProductId)
	if not pack then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	d.Credits += pack.Credits
	d.Receipts[rid] = os.time()
	-- conservar solo los recibos recientes
	local n = 0
	for _ in d.Receipts do
		n += 1
	end
	if n > 60 then
		local oldest, ot = nil, math.huge
		for k, t in d.Receipts do
			if t < ot then
				oldest, ot = k, t
			end
		end
		if oldest then
			d.Receipts[oldest] = nil
		end
	end
	ctx.PlayerData.MarkDirty(p)
	if not ctx.PlayerData.SaveNow(p) then
		-- deshacer y reintentar más tarde: Roblox volverá a llamar a ProcessReceipt
		d.Credits -= pack.Credits
		d.Receipts[rid] = nil
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	ctx.PlayerData.LogEconomy(p, true, pack.Credits, "IAP", "CreditPack_" .. tostring(info.ProductId))
	ctx.Announcement.Notify(p, "Unlock", "COMPRA COMPLETADA", string.format("+%d créditos", pack.Credits), 2)
	ctx.PlayerData.Push(p)
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

function Store.Init(c: any)
	ctx = c
end

function Store.Start()
	MarketplaceService.ProcessReceipt = processReceipt
end

return Store
